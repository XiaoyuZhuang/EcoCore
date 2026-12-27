set -eu
export PATH=/system/bin:/system/xbin
[ "$(id -u)" = 0 ] || exit 60
[ "$(getprop ro.soc.model)" = SM8850 ] || exit 70
a=/sys/devices/system/cpu/cpufreq/policy0
b=/sys/devices/system/cpu/cpufreq/policy6
g=/sys/class/kgsl/kgsl-3d0
[ "$(cat "$a/related_cpus" | xargs)" = "0 1 2 3 4 5" ] && [ "$(cat "$b/related_cpus" | xargs)" = "6 7" ] || exit 70
A=$a/scaling_max_freq; B=$b/scaling_max_freq
G=$g/max_pwrlevel; L=$g/min_pwrlevel; D=$g/default_pwrlevel
af=$(cat "$a/scaling_available_frequencies")
bf=$(cat "$b/scaling_available_frequencies")
gf=$(cat "$g/freq_table_mhz")
case "$gf" in '1200 1050 967 902 826 726 646 578 539 500 461 422 382 342 282 222 191 160'*) ;; *)exit 70;; esac
state=/data/adb/ecocore-power-v1
umask 077
mkdir -p "$state"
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
oldA=$(cat "$a/cpuinfo_max_freq");oldB=$(cat "$b/cpuinfo_max_freq")
oldG=$(cat "$G");oldL=$(cat "$L");oldD=$(cat "$D")
x=0;y=0;z=0;low=0
if [ -s applied ];then
 read -r id oa ob og ol od ca cb cz cl < applied
 if [ "$id" = "$boot" ];then
  oldA=$oa;oldB=$ob;oldG=$og;oldL=$ol;oldD=$od;x=$ca;y=$cb;z=$cz;low=$cl
 fi
fi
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
  within "$af" "$nx" && within "$bf" "$ny" || exit 72
  [ "$nx" -ge 1324800 ] && [ "$ny" -ge 1536000 ] || exit 72
  case "$nl" in 0|1|15|16) ;;*)exit 72;;esac
  if [ "$nz" != 0 ];then within "$gf" "$nz" && [ "$nz" -ge 500 ] || exit 72;fi
 fi
 # Only change the user ceilings. Keep thermal and vendor QoS constraints intact.
 ta=$nx;tb=$ny;tg=$oldG;tl=$oldL;td=$oldD
 if [ "$nx" = 0 ];then ta=$oldA;tb=$oldB;fi
 if [ "$nz" != 0 ];then tg=$(level "$nz") || exit 72; [ "$tg" -ge "$oldG" ] || exit 72;fi
 if [ "$nl" = 1 ];then tl=17;td=17;elif [ "$nl" != 0 ];then tl=$nl;td=$nl;fi
 [ "$tg" -le "$tl" ] || exit 72
 changedG=0;changedL=0
 if [ "$nz" != 0 ] || [ "$z" != 0 ];then changedG=1;fi
 if [ "$low" != 0 ] || [ "$nl" != 0 ];then changedL=1;fi
 prevA=$x;prevB=$y
 if [ "$x" = 0 ];then prevA=$oldA;prevB=$oldB;fi
 prevG=$(cat "$G");prevL=$(cat "$L");prevD=$(cat "$D")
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
 rollback(){
  if [ "$changedL" = 1 ];then writeStart "$L" "$prevL" && writeStart "$D" "$prevD";fi
  if [ "$changedG" = 1 ];then echo "$prevG" > "$G";fi
  echo "$prevA" > "$A";echo "$prevB" > "$B"
 }
 change(){
  echo "$ta" > "$A" && echo "$tb" > "$B" || return 1
  if [ "$changedG" = 1 ];then echo "$tg" > "$G" && [ "$(cat "$G")" = "$tg" ] || return 1;fi
  if [ "$changedL" = 1 ];then
   writeStart "$L" "$tl" && writeStart "$D" "$td" && [ "$(cat "$D")" = "$td" ] && [ "$(cat "$L")" = "$tl" ] || return 1
  fi
  sleep .25
  [ "$(cat "$A")" -le "$ta" ] && [ "$(cat "$B")" -le "$tb" ] || return 1
 }
 if [ "$x" != 0 ] || [ "$nx" != 0 ];then
  trap 'rm -f changing' EXIT
  touch changing; pressureStop || exit 81; sleep .18
  if guardAlive && ! grep -q 'startLevel=' guard.sh;then
   kill -TERM "$pid" || exit 73
   n=0
   while guardAlive && [ "$n" -lt 65 ];do sleep .1;n=$((n+1));done
   if guardAlive;then exit 73;fi
   sleep .2
  fi
  if ! change;then rollback || :; if [ "$x" != 0 ];then guardStart;fi;exit 73;fi
  if ! echo "$boot $oldA $oldB $oldG $oldL $oldD $nx $ny $nz $nl" > next || ! mv next applied;then rollback || :;exit 73;fi
 fi
 echo "$boot $pmode $pmin $pwait $plearn" >pressure.tmp && mv pressure.tmp pressure.cfg || exit 73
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
echo "$x $y $z $low $running $active $rqReason"
echo "$(cat "$A") $(cat "$B") $(cat "$g/max_clock_mhz") $(cat "$g/min_clock_mhz") $(cat "$D") $(cat "$G")"
echo "$af"
echo "$bf"
echo "$gf"
live=0;usage=-1;extra=0
if pressureAlive;then
 live=1
 if IFS=: read -r label u e <"/proc/$pp/comm" && [ "$label" = eco ] && [ "$u" != off ] && [ -n "$e" ];then usage=$u;extra=$e;fi
fi
echo "$pmode $pmin $pwait $plearn $live $usage $extra"
