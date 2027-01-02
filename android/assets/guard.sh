#!/system/bin/sh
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

# Only watch user frequency limits. No thermal, voltage, governor or boot-time changes.
cd /data/adb/ecocore-power-v1 || exit 1
umask 077
bb=/data/adb/ksu/bin/busybox
p0=/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq
p6=/sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq
gpu=/sys/class/kgsl/kgsl-3d0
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

stateChange(){
 [ "$previous" != "$1" ] || return 0
 previous=$1
 if [ "$1" = active ];then rm -f guard.pause;else echo "$1" >guard.pause;fi
 echo "$(date +%s) $$ $1" >guard.status
}
previous=
# monitorExceptionsV41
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
# EcoCore foreground exceptions. Only start the task observer with a non-empty list.
own=/data/adb/ecocore-apk
observer=
bypass=0
lastSeen=0
retry=0
stopObserver(){
 if [ -n "$observer" ];then
  kill "$observer" 2>/dev/null
 fi
 observer=
 bypass=0
}
observe(){
 if [ ! -s "$own/freq.exempt" ];then stopObserver;retry=0;return;fi
 read -r elapsed unused </proc/uptime
 now=${elapsed%%.*}
 if [ -n "$observer" ];then
  case "$event" in
   "freq:$observer:1") bypass=1;lastSeen=$now;;
   "freq:$observer:0") bypass=0;lastSeen=$now;;
   freqReload) stopObserver;retry=0;;
  esac
 fi
 if [ -n "$observer" ] && { ! kill -0 "$observer" 2>/dev/null || [ $((now-lastSeen)) -gt 14 ]; };then stopObserver;fi
 if [ -z "$observer" ] && [ "$now" -ge "$retry" ];then
  retry=$((now+10))
  read -r baseapk <"$own/health.apk" || return
  [ -r "$baseapk" ] || return
  CLASSPATH="$baseapk" app_process /system/bin io.github.xyzhuang.ecocore.DarkWorker freq "$$" </dev/null >&5 2>/dev/null 3>&- 5>&- &
  observer=$!
  lastSeen=$now
 fi
}
releaseCaps(){
 [ ! -e changing ] || return 1
 echo "$oa" >"$p0" && echo "$ob" >"$p6" || return 1
 if [ "$z" != 0 ];then echo "$og" >"$gpu/max_pwrlevel" || return 1;fi
 if [ "$low" != 0 ];then writeStart "$L" "$ol" && writeStart "$D" "$od" || return 1;fi
}
L=$gpu/min_pwrlevel
D=$gpu/default_pwrlevel
event=

rm -f "watch.$$"
pipe=watch.$$
"$bb" mkfifo "$pipe" || exit 1
exec 5<>"$pipe"
set -- "$p0:w" "$p6:w"
if [ -r "$gpu/max_pwrlevel" ] && [ -r "$gpu/min_pwrlevel" ] && [ -r "$gpu/default_pwrlevel" ];then set -- "$@" "$gpu/max_pwrlevel:w" "$gpu/min_pwrlevel:w" "$gpu/default_pwrlevel:w";fi
"$bb" inotifyd - "$@" >&5 3>&- 5>&- &
watcher=$!
trap 'stopObserver;stateChange stopped;kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null; rm -f "$pipe" guard.pid' EXIT
trap 'exit 0' TERM INT
echo "$$" > guard.pid
count=0
lastx=
fix(){
 local now
 read -r now < "$1" || return
 if [ "$now" -gt "$2" ] && [ ! -e changing ];then
  echo "$2" > "$1" && count=$((count+1))
 fi
}
while :;do
 if [ ! -f changing ];then
  read -r id oa ob og ol od x y z low < applied || exit 0
  [ "$id" = "$boot" ] && [ "$x" -gt 0 ] && [ "$y" -gt 0 ] || exit 0
  [ ! -e /data/adb/ecocore-apk/disable ] || exit 0
  if ruoqing_conflict;then
   stateChange "paused-$rqReason"
   sleep 5
   continue
  fi
  observe
  event=
  if [ "$bypass" = 1 ] && [ "$(cat /sys/class/drm/card0-DSI-1/dpms)" = On ] && [ ! -e "$own/low.a" ] && [ ! -e "$own/low.b" ] && [ ! -e "$own/low.g" ];then
   if [ "$previous" != exempt ];then
    stateChange exempt
    if ! releaseCaps;then stateChange retry;fi
   fi
   read -t 2 -r event <&5 || event=
   continue
  fi
  stateChange active
  [ -d /data/user/0/io.github.xyzhuang.ecocore ] || exit 0
  # GPU_DYNAMIC_203
  if [ "$lastx" != "$x/$y/$z/$low" ];then
   lastx="$x/$y/$z/$low"
   levels=
   if [ "$z:$low" != 0:0 ];then
    levels=$(gpuTable "$gpu") || exit 1
    [ ! -s applied.grid ] || [ "$(cat applied.grid)" = "$levels" ] || exit 1
   fi
   idx=0;level=-1
   for f in $levels;do if [ "$f" = "$z" ];then level=$idx;fi;idx=$((idx+1));done
  fi
  fix "$p0" "$x"
  fix "$p6" "$y"
  if [ "$level" -ge 0 ];then
   read -r top < "$gpu/max_pwrlevel"
   if [ "$top" -lt "$level" ] && [ ! -e changing ];then echo "$level" > "$gpu/max_pwrlevel" && count=$((count+1));fi
  fi
  if [ "$low" != 0 ];then
   startLevel=$low
   if [ "$low" = 1 ];then startLevel=$(echo "$levels"|awk '{print NF-1}')
   elif [ "$low" -ge 100 ];then startLevel=$((low-100));fi
   gpuMHz "$levels" "$startLevel" >/dev/null || exit 1
   for node in "$gpu/min_pwrlevel" "$gpu/default_pwrlevel";do
    read -r cur < "$node"
    if [ "$cur" -lt "$startLevel" ] && [ ! -e changing ];then writeStart "$node" "$startLevel" && count=$((count+1));fi
   done
  fi
  if [ "$count" -gt 0 ];then
   sleep .15
  fi
 fi
 count=0
 read -t 5 -r event <&5 || :
done
