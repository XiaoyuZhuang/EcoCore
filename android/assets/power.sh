set -eu
# Read KGSL rows in driver order. Never sort or deduplicate index-addressed data.
gpuTable(){
 local dir src units count
 dir=$1;units=1;count=0
 if [ -r "$dir/num_pwrlevels" ];then
  read -r count <"$dir/num_pwrlevels" || return 1
  case "$count" in ''|*[!0-9]*|0)return 1;;esac
 fi
 if [ -r "$dir/freq_table_mhz" ];then src=$dir/freq_table_mhz
 elif [ -r "$dir/gpu_available_frequencies" ] && [ "$count" -gt 0 ];then src=$dir/gpu_available_frequencies;units=1000000
 else return 1;fi
 awk -v units="$units" -v expected="$count" '
 {for(i=1;i<=NF;i++){
   if($i!~/^[0-9]+$/){bad=1;exit}
   f=int($i/units+0.5)
   if(f<10||f>9999||(n&&f>=last)||n>=64){bad=1;exit}
   out=out (n?" ":"") f;last=f;n++
 }}
 END{if(bad||n<2||(expected&&expected!=n))exit 1;print out}' "$src"
}
gpuIndex(){
 local n value
 n=0
 for value in $1;do
  if [ "$value" = "$2" ];then echo "$n";return 0;fi
  n=$((n+1))
 done
 return 1
}
gpuMHz(){
 local n value
 n=0
 for value in $1;do
  if [ "$n" = "$2" ];then echo "$value";return 0;fi
  n=$((n+1))
 done
 return 1
}
gpuNode(){
 local ix
 read -r ix <"$2" || return 1
 case "$ix" in ''|*[!0-9]*)return 1;;esac
 gpuMHz "$1" "$ix" >/dev/null || return 1
 echo "$ix"
}
gpuClosest(){
 echo "$1" | awk -v t="$2" -v top="$3" -v bottom="$4" '{
  for(i=top+1;i<=NF&&i<=bottom+1;i++){
   d=$i-t;if(d<0)d=-d
   if(!v||d<=best){v=$i;best=d}
  }
 }END{if(!v)exit 1;print v}'
}

export PATH=/system/bin:/system/xbin
[ "$(id -u)" = 0 ] || exit 60
a=/sys/devices/system/cpu/cpufreq/policy0
b=/sys/devices/system/cpu/cpufreq/policy6
g=/sys/class/kgsl/kgsl-3d0
[ -r "$a/related_cpus" ] && [ -r "$b/related_cpus" ] &&
 [ "$(cat "$a/related_cpus" | xargs)" = "0 1 2 3 4 5" ] && [ "$(cat "$b/related_cpus" | xargs)" = "6 7" ] || exit 96
A=$a/scaling_max_freq; B=$b/scaling_max_freq
G=$g/max_pwrlevel; L=$g/min_pwrlevel; D=$g/default_pwrlevel
for node in "$A" "$B" "$a/scaling_available_frequencies" "$b/scaling_available_frequencies";do
 [ -r "$node" ] || exit 97
done
# Only accept numeric, increasing CPU bins. The pressure worker consumes this order.
table(){
 awk -v minimum="$2" '{for(i=1;i<=NF;i++){if($i!~/^[0-9]+$/||$i+0<=prev||$i+0>9999999)exit 1;prev=$i+0;if(prev>=minimum)ok=1;printf "%s%d",n++?" ":"",prev}}END{if(!ok||n>64)exit 1}' "$1"
}
af=$(table "$a/scaling_available_frequencies" 1324800) || exit 97
bf=$(table "$b/scaling_available_frequencies" 1536000) || exit 97
nearest(){
 echo "$1" | awk -v target="$2" -v min="$3" '{for(i=1;i<=NF;i++)if($i>=min){d=$i-target;if(d<0)d=-d;if(!v||d<best){best=d;v=$i}}}END{if(!v)exit 1;print v}'
}
state=/data/adb/ecocore-power-v1
umask 077
if [ "$1" != probe ];then
 mkdir -p "$state" || exit 73
 # Android mksh closes user descriptors across exec. Keep the lock on stdin.
 touch "$state/control.lock" || exit 73
 exec 0<"$state/control.lock"
 /data/adb/ksu/bin/busybox flock -n 0 || exit 102
fi
gpuOK=0;gf=0;startOK=0;lastSlot=0
if grid=$(gpuTable "$g") && [ -r "$G" ] && [ -r "$L" ] &&
   curG=$(gpuNode "$grid" "$G") && curL=$(gpuNode "$grid" "$L") && [ "$curG" -le "$curL" ];then
 gf=$grid;gpuOK=1
 lastSlot=$(echo "$gf" | awk '{print NF-1}')
 if [ -r "$D" ] && curD=$(gpuNode "$gf" "$D");then startOK=1;else curD=$curL;fi
fi
if [ "$1" = probe ];then echo "$gpuOK";exit 0;fi
cd "$state"
boot=$(cat /proc/sys/kernel/random/boot_id)
# Shared by power.sh and guard.sh. The app mount namespace hides other apps' data.
ruoqing_conflict(){
 local p exe master statepid stamp mode big prime key value state
 rqReason=2
 for p in $(pidof elite-freq 2>/dev/null || :);do
  exe=$(readlink "/proc/$p/exe" 2>/dev/null || :)
  [ "$exe" = /data/user_de/0/com.ruoqing.freqcap/files/root/elite-freq ] || return 0
  state=/proc/1/root/data/user_de/0/com.ruoqing.freqcap/files/runtime/state
  [ -r "$state" ] || state=/data/user_de/0/com.ruoqing.freqcap/files/runtime/state
  master=;statepid=;stamp=;mode=;big=;prime=
  while IFS='=' read -r key value;do
   case "$key" in
    master)master=$value;;pid)statepid=$value;;ts)stamp=$value;;
    effective_mode)mode=$value;;bigset)big=$value;;primeset)prime=$value;;
   esac
  done 2>/dev/null <"$state" || return 0
  case "$stamp" in ''|*[!0-9]*)return 0;;esac
  [ "$statepid" = "$p" ] && [ "$stamp" -gt 0 ] || return 0
  if [ "$master" = 1 ];then rqReason=1;return 0;fi
  [ "$master" = 0 ] || return 0
  # v12.1 leaves pending=1 and a static timestamp even after relinquishing both policies.
  if [ "$mode:$big:$prime" != system:0:0 ];then rqReason=3;return 0;fi
 done
 rqReason=0
 return 1
}

running=0
if ruoqing_conflict;then running=1;fi
 # KGSL may expose these two writable attributes with a read-only mode.
 writeStart() (
  case "$1" in "$L"|"$D") ;; *)exit 1;;esac
  [ "$(cat "$1")" != "$2" ] || exit 0
  mode=$(stat -c %a "$1") || exit 1
  if [ "$mode" = 444 ];then
   [ "$(stat -c %u "$1")" = 0 ] || exit 1
   node=$1
   trap 'chmod 444 "$node" || exit 1' EXIT
   trap 'exit 1' HUP INT TERM
   chmod 644 "$node" || exit 1
  fi
  echo "$2" > "$1" || exit 1
  [ "$(cat "$1")" = "$2" ] || exit 1
 )
# Crash recovery is conditional on boot, driver table and current node values.
restoreNode(){
 local current
 current=$(cat "$1") || return 1
 [ "$current" = "$3" ] && [ "$current" != "$2" ] || return 0
 case "$1" in "$L"|"$D")writeStart "$1" "$2";;
 *)echo "$2" >"$1" && [ "$(cat "$1")" = "$2" ];;esac
}
savePolicy(){
 local f
 for f in applied pressure.cfg applied.grid;do
  if [ -e "$f" ];then cp "$f" "$f.before" || return 1;else rm -f "$f.before" || return 1;fi
 done
 echo "$boot $prevA $prevB $prevG $prevL $prevD $ta $tb $tg $tl $td $changedG $changedL $gf" >rollback.next && mv rollback.next rollback203
}
restorePolicy(){
 local f epoch pa pb pg pl pd na nb ng nl nd cg cl bins
 read -r epoch pa pb pg pl pd na nb ng nl nd cg cl bins <rollback203 || return 1
 if [ "$epoch" = "$boot" ];then
  [ "$running" = 0 ] || return 1
  if [ "$cg:$cl" != 0:0 ];then
   [ "$gpuOK" = 1 ] && [ "$bins" = "$gf" ] || return 1
   if [ "$cl" = 1 ] && [ "$pg" -gt "$nl" ];then restoreNode "$L" "$pl" "$nl" || return 1;fi
   if [ "$cg" = 1 ];then restoreNode "$G" "$pg" "$ng" || return 1;fi
   if [ "$cl" = 1 ];then
    restoreNode "$L" "$pl" "$nl" && restoreNode "$D" "$pd" "$nd" || return 1
   fi
   curG=$(cat "$G");curL=$(cat "$L")
   if [ "$startOK" = 1 ];then curD=$(cat "$D");fi
  fi
  restoreNode "$A" "$pa" "$na" && restoreNode "$B" "$pb" "$nb" || return 1
  for f in applied pressure.cfg applied.grid;do
   if [ -f "$f.before" ];then cp "$f.before" "$f.recover" && mv "$f.recover" "$f" || return 1
   else rm -f "$f" || return 1;fi
  done
 fi
 rm -f rollback203
}
if [ -f rollback203 ];then restorePolicy || exit 78;fi
rm -f changing
oldA=$(cat "$A");oldB=$(cat "$B")
case "$oldA:$oldB" in *[!0-9:]*|:*|*:)exit 97;;esac
oldG=0;oldL=0;oldD=0
if [ "$gpuOK" = 1 ];then oldG=$curG;oldL=$curL;oldD=$curD;fi
x=0;y=0;z=0;low=0
if [ -s applied ];then
 read -r id oa ob og ol od ca cb cz cl < applied
 if [ "$id" = "$boot" ] && [ "$ca" != 0 ];then
  oldA=$oa;oldB=$ob;oldG=$og;oldL=$ol;oldD=$od;x=$ca;y=$cb;z=$cz;low=$cl
 fi
fi
if [ "$gpuOK" = 0 ] && [ "$z:$low" != 0:0 ];then exit 98;fi
if [ "$low" != 0 ] && [ "$startOK" = 0 ];then exit 98;fi
if [ "$z:$low" != 0:0 ] && [ -s applied.grid ] && [ "$(cat applied.grid)" != "$gf" ];then exit 98;fi
startSlot(){
 case "$1" in
  1)echo "$lastSlot";;
  15|16)echo "$1";;
  1[0-5][0-9]|16[0-3])echo "$(($1-100))";;
  *)return 1;;
 esac
}
level(){
 local n=0 f
 for f in $gf;do if [ "$f" = "$1" ];then echo "$n";return 0;fi;n=$((n+1));done
 return 1
}
within(){ case " $1 " in *" $2 "*)return 0;; *)return 1;; esac; }
guardAlive(){
 [ -s guard.pid ] || return 1
 read -r pid <guard.pid || return 1
 case "$pid" in ""|*[!0-9]*) return 1;;esac
 [ -r "/proc/$pid/cmdline" ] && ps -p "$pid" -o ARGS 2>/dev/null | grep -Fq '/data/adb/ecocore-power-v1/guard.sh'
}
wake(){
 if guardAlive && [ -p "watch.$pid" ];then
  (exec 6<>"watch.$pid";echo wake >&6)
 fi
}
guardStart(){
 if ! guardAlive;then
  cat >guard.tmp <<'ECO_GUARD_END'
#__ECO_GUARD__
ECO_GUARD_END
  chmod 700 guard.tmp && mv guard.tmp guard.sh || return 1
  nohup /data/adb/ksu/bin/busybox setsid /data/adb/ksu/bin/busybox flock -n guard.lock /system/bin/sh "$state/guard.sh" </dev/null >/dev/null 2>&1 &
  sleep .45
 fi
 wake
}
pmode=0;pmin=883200;pwait=500;plearn=1
if [ -s pressure.cfg ];then
 read -r stamp m f d h <pressure.cfg
 if [ "$stamp" = "$boot" ];then pmode=$m;pmin=$f;pwait=$d;plearn=$h;fi
fi
pressureAlive(){
 [ -s pressure.pid ] && read -r pp <pressure.pid || return 1
 case "$pp" in ''|*[!0-9]*)return 1;;esac
 [ "$(readlink /proc/$pp/exe 2>/dev/null)" = "$state/eco-pressure" ]
}
pressureStop(){
 if pressureAlive;then
  kill -TERM "$pp" || return 1
  local tries=0
  while pressureAlive;do
   tries=$((tries+1));[ "$tries" -lt 30 ] || return 1;sleep .1
  done
 fi
}
pressureStart(){
 [ "$pmode" != 0 ] || return 0
 [ "$x" -gt 0 ] && [ "$running" = 0 ] && [ ! -e /data/adb/ecocore-apk/disable ] || return 1
 pressureAlive && return 0
 /data/adb/ksu/bin/busybox unzip -p "$apk" assets/eco-pressure >pressure.new || return 1
 chmod 700 pressure.new && mv pressure.new eco-pressure || return 1
 nohup /data/adb/ksu/bin/busybox setsid "$state/eco-pressure" "$x" "$pmode" "$pmin" "$pwait" "$plearn" </dev/null >/dev/null 2>&1 &
 sleep .4
 pressureAlive
}
if [ "$1" = recover ];then
 [ "$x" -gt 0 ] && [ "$y" -gt 0 ] && [ ! -e changing ] && [ ! -e /data/adb/ecocore-apk/disable ] || exit 0
 guardAlive || guardStart
 guardAlive || exit 81
 if [ "$running" = 0 ] && [ ! -e guard.pause ];then pressureStart || exit 81;fi
 exit 0
fi
if [ "$1" = resume ];then
 pressureStart || exit 81
 exit 0
fi
if [ "$1" = read ] && [ "$running" = 1 ];then
 pressureStop || exit 81
fi
if [ "$1" = read ] && [ "$x" -gt 0 ] && [ "$running" = 0 ] && [ ! -e /data/adb/ecocore-apk/disable ];then
 if ! guardAlive;then guardStart || :;fi
 if ! pressureAlive;then pressureStart || :;fi
fi

if [ "$1" = preset ];then
 px=$(nearest "$af" "$2" 1324800) || exit 97
 py=$(nearest "$bf" "$3" 1536000) || exit 97
 if [ "$gpuOK" = 0 ];then set -- apply "$px" "$py" 0 0
 else
  pz=$4;pl=$5
  if [ "$startOK" = 0 ];then pl=0;fi
  bottom=$oldL
  if [ "$pl" != 0 ];then bottom=$(startSlot "$pl") || exit 72;fi
  if [ "$pz" != 0 ];then pz=$(gpuClosest "$gf" "$pz" "$oldG" "$bottom") || exit 98;fi
  set -- apply "$px" "$py" "$pz" "$pl"
 fi
fi
if [ "$1" != read ];then
 [ "$running" = 0 ] || exit 71
 if [ "$1" = reset ];then
  nx=0;ny=0;nz=0;nl=0;pmode=0
 else
  [ "$1" = apply ] && { [ "$#" = 5 ] || [ "$#" = 9 ]; } || exit 72
  if [ "$#" = 9 ];then
   pmode=$6;pmin=$7;pwait=$8;plearn=$9
   case "$pmode" in 0|1|2|3) ;;*)exit 72;;esac
   case "$pwait" in ''|0*|*[!0-9]*)exit 72;;esac
   [ "$pwait" -ge 200 ] && [ "$pwait" -le 60000 ] || exit 72
   case "$plearn" in 0|1) ;;*)exit 72;;esac
   within "$af" "$pmin" && [ "$pmin" -ge 883200 ] && [ "$pmin" -le "$2" ] || exit 72
  fi
  nx=$2;ny=$3;nz=$4;nl=$5
  if [ "$#" = 9 ] && [ -s /data/adb/ecocore-apk/caps.off ];then nx=$oldA;ny=$oldB;nz=0;nl=0;fi
  if [ "$gpuOK" = 0 ] && [ "$nz:$nl" != 0:0 ];then exit 98;fi
  if [ "$pmode" != 0 ];then
   [ -r /sys/class/drm/card0-DSI-1/dpms ] || exit 99
   within "$af" "$pmin" && within "$af" "$nx" && [ "$pmin" -le "$nx" ] || exit 72
  fi
  if [ "$nx:$ny:$nz:$nl" != "$oldA:$oldB:0:0" ];then
   within "$af" "$nx" && within "$bf" "$ny" || exit 72
  fi
  if [ "$nx:$ny" != "$oldA:$oldB" ];then [ "$nx" -ge 1324800 ] && [ "$ny" -ge 1536000 ] || exit 72;fi
  if [ "$nl" != 0 ] && [ "$startOK" = 0 ];then exit 98;fi
  if [ "$nz" != 0 ];then within "$gf" "$nz" || exit 72;fi
 fi
 # Only change the user ceilings. Keep thermal and vendor QoS constraints intact.
 ta=$nx;tb=$ny;tg=$oldG;tl=$oldL;td=$oldD
 if [ "$nx" = 0 ];then ta=$oldA;tb=$oldB;fi
 if [ "$nz" != 0 ];then tg=$(level "$nz") || exit 72; [ "$tg" -ge "$oldG" ] || exit 72;fi
 if [ "$nl" != 0 ];then
  tl=$(startSlot "$nl") || exit 72
  [ "$tl" -ge "$oldL" ] && [ "$tl" -le "$lastSlot" ] || exit 101
  td=$tl
 fi
 [ "$tg" -le "$tl" ] || exit 101
 changedG=0;changedL=0
 if [ "$nz" != 0 ] || [ "$z" != 0 ];then changedG=1;fi
 if [ "$low" != 0 ] || [ "$nl" != 0 ];then changedL=1;fi
 prevA=$x;prevB=$y
 if [ "$x" = 0 ];then prevA=$oldA;prevB=$oldB;fi
 prevG=0;prevL=0;prevD=0
 if [ "$gpuOK" = 1 ];then prevG=$curG;prevL=$curL;prevD=$curD;fi
 change(){
  echo "$ta" > "$A" && echo "$tb" > "$B" || return 1
  if [ "$changedL" = 1 ] && [ "$tg" -gt "$prevL" ];then writeStart "$L" "$tl" || return 1;fi
  if [ "$changedG" = 1 ];then echo "$tg" > "$G" && [ "$(cat "$G")" = "$tg" ] || return 1;fi
  if [ "$changedL" = 1 ];then
   writeStart "$L" "$tl" && writeStart "$D" "$td" && [ "$(cat "$D")" = "$td" ] && [ "$(cat "$L")" = "$tl" ] || return 1
  fi
  sleep .25
  [ "$(cat "$A")" -le "$ta" ] && [ "$(cat "$B")" -le "$tb" ] || return 1
 }
 if [ "$x" != 0 ] || [ "$nx" != 0 ];then
  trap '[ -e rollback203 ] || rm -f changing' EXIT
  touch changing; pressureStop || exit 81; sleep .18
  if guardAlive && ! grep -q 'GPU_DYNAMIC_203' guard.sh;then
   kill -TERM "$pid" || exit 73
   n=0
   while guardAlive && [ "$n" -lt 65 ];do sleep .1;n=$((n+1));done
   if guardAlive;then exit 73;fi
   sleep .2
  fi
  prevA=$(cat "$A");prevB=$(cat "$B")
  savePolicy || exit 73
  if [ "$nz:$nl" != 0:0 ];then
   [ "$(gpuTable "$g")" = "$gf" ] || exit 98
   echo "$gf" >grid.tmp && mv grid.tmp applied.grid || exit 73
  fi
  if ! change;then restorePolicy || exit 78;exit 73;fi
  if ! echo "$boot $oldA $oldB $oldG $oldL $oldD $nx $ny $nz $nl" > next || ! mv next applied;then restorePolicy || exit 78;exit 73;fi
 fi
 echo "$boot $pmode $pmin $pwait $plearn" >pressure.tmp && mv pressure.tmp pressure.cfg || {
  if [ -f rollback203 ];then restorePolicy || exit 78;fi
  exit 73
 }
 rm -f rollback203 || exit 78
 x=$nx;y=$ny;z=$nz;low=$nl
 rm -f changing
 trap - EXIT
 if [ "$x" = 0 ];then
  wake
  sleep .3
  paused=/data/adb/ecocore-apk/paused
  if [ "$1" = reset ] && [ "$prevA" = "$oldA" ] && [ -e /data/adb/ecocore-apk/disable ] && [ ! -e "$paused/done" ] && [ -s "$paused/power" ];then
   if read -r savedBoot oa ob og ol od ca cb cz cl <"$paused/power" && [ "$savedBoot" = "$boot" ] && [ "$oa:$ob" = "$oldA:$oldB" ];then
    prevA=$ca;prevB=$cb
   fi
  fi
  # A guard already inside its update loop may have put back our exact caps.
  if [ "$1" = reset ] && [ "$prevA" != "$oldA" ] && [ "$(cat "$A")" = "$prevA" ] && ! ruoqing_conflict;then echo "$oldA" >"$A" || exit 73;fi
  if [ "$1" = reset ] && [ "$prevB" != "$oldB" ] && [ "$(cat "$B")" = "$prevB" ] && ! ruoqing_conflict;then echo "$oldB" >"$B" || exit 73;fi
 else
  guardStart
  if [ ! -e /data/adb/ecocore-apk/disable ];then pressureStart || exit 81;fi
 fi
fi
active=0
if guardAlive;then active=1;fi
echo "$x $y $z $low $running $active $rqReason $gpuOK $oldG $oldL $startOK"
if [ "$gpuOK" = 1 ];then
topNow=$(gpuNode "$gf" "$G") || exit 98
bottomNow=$(gpuNode "$gf" "$L") || exit 98
defaultNow=$bottomNow
if [ "$startOK" = 1 ];then defaultNow=$(gpuNode "$gf" "$D") || exit 98;fi
echo "$(cat "$A") $(cat "$B") $(gpuMHz "$gf" "$topNow") $(gpuMHz "$gf" "$bottomNow") $defaultNow $topNow"
else echo "$(cat "$A") $(cat "$B") 0 0 0 0";fi
echo "$af"
echo "$bf"
echo "$gf"
live=0;usage=-1;extra=0
if pressureAlive;then
 live=1
 if IFS=: read -r label u e <"/proc/$pp/comm" && [ "$label" = eco ] && [ "$u" != off ] && [ -n "$e" ];then usage=$u;extra=$e;fi
fi
echo "$pmode $pmin $pwait $plearn $live $usage $extra"
