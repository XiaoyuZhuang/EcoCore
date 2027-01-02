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

export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
P=/data/adb/ecocore-power-v1
A=/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq
B=/sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq
G=/sys/class/kgsl/kgsl-3d0/max_pwrlevel
I=/proc/sys/walt/input_boost/input_boost_ms
bb=/data/adb/ksu/bin/busybox
boot=$(cat /proc/sys/kernel/random/boot_id)
fast=inactive_to=20000,idle_after_inactive_to=20000
# Settings keys (peak/min_refresh_rate, user_refresh_rate ...) only change the
# DisplayModeDirector's *desired* specs on HONOR/HyperOS-like builds; the panel
# is driven by the active SurfaceFlinger display mode. Switch that mode directly
# through "service call SurfaceFlinger 1035 i32 <sf-mode-id>". Memory-only: no
# system settings are written, so reboot/uninstall leaves nothing behind.
HZ=/system/bin/service
sfmodes(){
 [ -s hz.modes ] || {
  dumpsys display 2>/dev/null | awk '
   /^    mSfDisplayModes=/{on=1;next}
   on && /^      DisplayMode\{id=/{
    match($0,/id=[0-9]+/);id=substr($0,RSTART+3,RLENGTH-3)
    match($0,/peakRefreshRate=[0-9.]+/);f=substr($0,RSTART+16,RLENGTH-16)
    split(f,a,".");if(id!=""&&a[1]!="")print a[1],id
   }
   on && !/^      DisplayMode\{id=/{exit}
  ' >hz.modes.tmp && mv hz.modes.tmp hz.modes || return 1
 }
 [ -s hz.modes ]
}
sfid(){
 local want=$1 id
 sfmodes || return 1
 id=$(awk -v w="$want" '$1==w{print $2;exit}' hz.modes)
 [ -n "$id" ] || { rm -f hz.modes;return 1; }
 echo "$id"
}
sfnow(){
 local line f
 line=$(dumpsys display 2>/dev/null | grep -m1 -o 'mActiveSfDisplayMode=DisplayMode{[^}]*}') || return 1
 [ -n "$line" ] || return 1
 f=$(echo "$line"|awk -F'peakRefreshRate=' '{split($2,a,",");print a[1]}')
 [ -n "$f" ] || return 1
 echo "${f%%.*}"
}
sfcall(){
 local out
 out=$("$HZ" call SurfaceFlinger 1035 i32 "$1" 2>&1) || return 1
 case "$out" in *'Parcel(NULL)'*) ;; *)return 1;;esac
}
# Only release a mode we requested. An invalid mode clears the SF debug flag
# on supported builds. Verify that flag, since the invalid mode itself may return an error.
releasehz(){
 [ -s hz.owned ] || return 0
 if [ "$(cat hz.owned)" = "$boot" ];then
  "$HZ" call SurfaceFlinger 1035 i32 -1 >/dev/null 2>&1 || :
  dumpsys SurfaceFlinger 2>/dev/null | grep -Eq 'debugDisplayModeSetByBackdoor=(0|false)' || { echo hz-error >phase;return 1; }
 fi
 rm -f hz.owned hz.state hz.boot hz.warning
}
gethz(){ sfnow || echo null; }
restoreKey(){
 local key=$1 orig=$2 last=$3 cur
 cur=$(settings --user 0 get system "$key") || return 1
 [ -n "$cur" ] || return 1
 [ "$cur" = "$last" ] || return 0
 if [ "$orig" = null ];then settings --user 0 delete system "$key" >/dev/null || return 1
 else settings --user 0 put system "$key" "$orig" >/dev/null || return 1;fi
 cur=$(settings --user 0 get system "$key") && [ "$cur" = "$orig" ]
}
restorehz(){
 releasehz || return 1
 [ -s low.hz ] || return 0
 local peak min last
 read -r peak min last <low.hz || return 1
 [ -n "$peak" ] && [ -n "$min" ] || return 1
 if [ -z "$last" ];then last=$min;min=;fi
 restoreKey peak_refresh_rate "$peak" "$last" || return 1
 if [ -n "$min" ];then restoreKey min_refresh_rate "$min" "$last" || return 1;fi
 rm -f low.hz
}
switchhz(){
 local target=$1 want cur id
 if [ "$target" = 0 ];then releasehz;return $?;fi
 want=$target
 [ -n "$want" ] || return 1
 cur=$(sfnow) || return 1
 if [ "$cur" = "$want" ] && [ -s hz.owned ];then echo "$want" >hz.state.tmp && mv hz.state.tmp hz.state;return 0;fi
 id=$(sfid "$want") || return 1
 echo "$boot" >hz.owned.tmp && mv hz.owned.tmp hz.owned || return 1
 sfcall "$id" || return 1
 sleep .4
 [ "$(sfnow)" = "$want" ] || return 1
 echo "$want" >hz.state.tmp && mv hz.state.tmp hz.state
}
# Split a decimal number of seconds without external commands in the worker.
parseDelay(){
 local whole=${1%%.*} frac=
 case "$1" in *.*)frac=${1#*.};;esac
 case "$whole" in ''|*[!0-9]*|????*)return 1;;esac
 case "$frac" in *[!0-9]*|????*)return 1;;esac
 frac=${frac}000
 delayMs=$((10#$whole*1000+10#${frac:0:3}))
 [ "$delayMs" -ge 50 ] && [ "$delayMs" -le 300000 ]
}
display(){
 parseDelay "$1" || return 1
 case "$2" in 0|60|90|120|185) ;;*)return 1;;esac
 case "$3" in 60|90|120|185) ;;*)return 1;;esac
 delay=$1;high=$2;lowHz=$3
}
checkpanel(){
 sfmodes || return 1
 awk -v a="$lowHz" -v b="$high" 'BEGIN{x=0;y=0}{if($1==a)x=1;if(b!=0&&$1==b)y=1}END{exit !(x&&(b==0||y))}' hz.modes
}
policy(){
 x=0;y=0;z=0
 [ ! -f "$P/changing" ] || return 1
 if [ -s "$P/applied" ] && read -r id oa ob og ol od x y z low < "$P/applied" && [ "$id" = "$boot" ] && [ "$x" -gt 0 ];then :
 else
  [ -s idle.base ] && read -r id x y og <idle.base && [ "$id" = "$boot" ] || return 1
  z=0
 fi
 if [ "$z" = 0 ] && gpuLayout;then z=$(gpuMHz "$gpuBins" "$og") || z=0;fi
 return 0
}
limit(){
 local node=$1 target=$2 file=$3 base=$4 cur
 read -r cur < "$node" || return 1
 if [ "$target" -lt "$base" ];then
  if [ "$cur" -gt "$target" ] || { [ -s "$file" ] && [ "$cur" -ne "$target" ] && [ "$(cat "$file")" != "$boot $target" ]; };then
   echo "$boot $target" > "$file.next" && mv "$file.next" "$file" || return 1
   echo "$target" > "$node" || return 1
   read -r cur < "$node"
   [ "$cur" -le "$target" ] || return 1
  fi
 elif [ -f "$file" ];then
  local owner last
  read -r owner last < "$file" || return 1
  if [ "$owner" = "$boot" ] && [ "$last" = "$cur" ];then
   echo "$base" > "$node" && read -r cur < "$node" && [ "$cur" = "$base" ] || return 1
  fi
  rm -f "$file"
 fi
}
cpuCaps(){
 local rc=0
 if [ "$1" = 1 ];then
  limit "$A" "$cap0" low.a "$x" || rc=1
  limit "$B" "$cap6" low.b "$y" || rc=1
 else
  limit "$A" "$x" low.a "$x" || rc=1
  limit "$B" "$y" low.b "$y" || rc=1
 fi
 return "$rc"
}
caps(){
 local rc=0
 [ ! -f "$P/changing" ] || return 1
 if ! policy;then
  if [ "$1$2" = 00 ] && [ ! -e low.a ] && [ ! -e low.b ] && [ ! -e low.g ];then return 0;fi
  echo '限频基准不可用，已跳过写入' >cap.warning
  return 1
 fi
 rm -f cap.warning
 if { [ "$1" = 1 ] || [ -e low.a ] || [ -e low.b ]; } && ! cpuCaps "$1";then
  rc=1
  if [ "$1" = 1 ] && cpuCaps 0;then echo 'CPU 限频未通过校验，已撤回' >cpu.warning
  else echo 'CPU 恢复未确认，将重试' >cpu.warning;fi
 else rm -f cpu.warning;fi
 if ! gpuCaps "$1" "$2";then
  rc=1
  if [ "$2" = 1 ] && gpuCaps 0 0;then echo 'GPU 限频未通过校验，已撤回' >gpu.warning
  else echo 'GPU 恢复未确认，将重试' >gpu.warning;fi
 else rm -f gpu.warning;fi
 return "$rc"
}
gpuCaps(){
 [ "$2" = 1 ] || [ -e low.g ] || return 0
 gpuLayout || return 1
 read -r cur < "$G" || return 1
 if [ "$2" = 1 ] && [ "$z" -gt "$idleMHz" ];then
  slot=$(gpuIndex "$gpuBins" "$idleMHz") || return 1
  [ "$slot" -le "$gpuBottom" ] || return 1
  if [ "$cur" -lt "$slot" ] || { [ -s low.g ] && [ "$cur" != "$slot" ]; };then
   echo "$boot $slot" >low.g.tmp && mv low.g.tmp low.g || return 1
   echo "$slot" > "$G" && [ "$(cat "$G")" = "$slot" ] || return 1
  fi
 elif [ -f low.g ];then
  read -r owner lastSlot <low.g || return 1
  if [ "$owner" = "$boot" ] && { [ -z "$lastSlot" ] || [ "$lastSlot" = "$cur" ]; };then
   idx=$(gpuIndex "$gpuBins" "$z") || return 1
   echo "$idx" >"$G" && [ "$(cat "$G")" = "$idx" ] || return 1
  fi
  rm -f low.g
 fi
}
values(){
 parseDelay "$1" || return 1
 case "$2:$3" in *[!0-9:]*|:*|*:)return 1;;esac
 [ "$2" -ge 883200 ] && [ "$2" -le 2227200 ] && [ "$3" -ge 1017600 ] && [ "$3" -le 2438400 ] || return 1
 case "$4" in ''|0*|*[!0-9]*|?????*)return 1;;esac
 delay=$1;cap0=$2;cap6=$3;idleMHz=$4
}
idleBin(){
 awk -v want="$2" -v lo="$3" -v hi="$4" '{for(i=1;i<=NF;i++)if($i~/^[0-9]+$/&&$i>=lo&&$i<=hi){d=$i-want;if(d<0)d=-d;if(!v||d<best){best=d;v=$i}}}END{if(!v)exit 1;print v}' "$1/scaling_available_frequencies" 2>/dev/null
}
matchBins(){
 cap0=$(idleBin "${A%/*}" "$cap0" 883200 2227200) && cap6=$(idleBin "${B%/*}" "$cap6" 1017600 2438400)
}
gpuLayout(){
 local dir=/sys/class/kgsl/kgsl-3d0
 [ -r "$G" ] && [ -w "$G" ] && [ -r "$dir/min_pwrlevel" ] || return 1
 gpuBins=$(gpuTable "$dir") && gpuTop=$(gpuNode "$gpuBins" "$G") && gpuBottom=$(gpuNode "$gpuBins" "$dir/min_pwrlevel") && [ "$gpuTop" -le "$gpuBottom" ]
}
idleOptions(){
 gpuLayout || return 1
 local top
 top=$(gpuIndex "$gpuBins" "$z") || return 1
 top=$((top+1))
 [ "$top" -le "$gpuBottom" ] || return 1
 gpuClosest "$gpuBins" "$idleMHz" "$top" "$gpuBottom"
}
resilient_caps(){
 local attempt=0
 while ! caps "$1" "$2";do
  attempt=$((attempt+1))
  if [ "$attempt" -ge 3 ];then
   echo cap-error >phase
   sleep 3
   return 1
  fi
  sleep .2
 done
 return 0
}
config(){
 values 3 1324800 1497600 500
 if [ -s tuning ];then read -r t a b g <tuning;values "$t" "$a" "$b" "$g" || :;fi
 display 0.2 0 60
 validDisplay=0
 if [ -s display.cfg ] && read -r t hi lo <display.cfg && display "$t" "$hi" "$lo";then validDisplay=1;fi
 rr=0;cpu=0;gpu=0
 if [ -s adaptive.cfg ];then
  read -r tag rr cpu gpu <adaptive.cfg
  if [ "$tag" != "$boot" ];then rr=0;cpu=0;gpu=0;fi
 fi
}
touchdev(){
 for f in /sys/class/input/event*/device/name;do
  read -r name < "$f"
  if [ "$name" = input_mt_wrapper ];then event=$(echo "$f"|cut -d/ -f5);return 0;fi
 done
 return 1
}
stopinput(){
 if [ -n "$reader" ];then
  kill "$reader" 2>/dev/null;wait "$reader" 2>/dev/null
  reader=
 fi
 if [ -n "$filter" ];then
  kill "$filter" 2>/dev/null;wait "$filter" 2>/dev/null
  filter=
 fi
 if [ -n "$pipe" ];then rm -f "$pipe.raw" "$pipe.touch";exec 7>&-;pipe=;fi
}
startinput(){
 pipe=monitor.$$
 "$bb" mkfifo "$pipe.raw" "$pipe.touch" || return 1
 exec 7<>"$pipe.touch"
 "$bb" awk '$1=="0001" && $2=="014a"{print ($3=="00000000"?"up":"down");fflush()}' <"$pipe.raw" >&7 &
 filter=$!
 getevent -q "/dev/input/$event" >"$pipe.raw" 2>/dev/null &
 reader=$!
}
cleanup(){
 stopinput
 restorehz
 caps 0 0
 rm -f adaptive.pid worker18 worker122
}
case "$1" in
 native-caps) config;caps "$((cpu*$2))" "$((gpu*$2))";exit $?;;
 native-hz) case "$2" in 0) restorehz;exit $?;;60|90|120|185) switchhz "$2";exit $?;;*)exit 72;;esac;;
esac
if [ "$1" = input ] || [ "$1" = recover-input ];then
 touch input.lock || exit 73
 exec 0<input.lock
 "$bb" flock -n 0 || exit 102
 if [ -s input.txn ];then
  read -r epoch prior requested <input.txn || exit 73
  if [ "$epoch" = "$boot" ];then
   current=$(cat "$I") || exit 73
   if [ "$current" = "$requested" ];then
    echo "$prior" >"$I" && [ "$(cat "$I")" = "$prior" ] || exit 73
   fi
  fi
  rm -f input.txn || exit 73
 fi
 if [ "$1" = recover-input ];then exit 0;fi
fi
if [ "$1" = worker ];then
 echo $$ >adaptive.pid
echo $$ >worker18
echo $$ >worker122
 trap cleanup EXIT
 trap 'exit 0' TERM INT
 if [ -x ./eco-monitor ];then
  "$PWD/eco-monitor" display &
  monitor=$!
  trap 'kill -TERM "$monitor" 2>/dev/null;wait "$monitor";exit 0' TERM INT
  wait "$monitor";rc=$?
  trap 'exit 0' TERM INT
  rm -f display.native
  [ "$rc" != 0 ] || exit 0
  echo display >monitor.fallback
  restorehz || exit 73
 fi
 idle=0;held=0;elapsed=0;appliedHz=
 touchdev || event=
 while [ -d /data/user/0/io.github.xyzhuang.ecocore ];do
  config
  [ "$rr$cpu$gpu" != 000 ] || break
  read -r up rest </proc/uptime
  now=${up%%.*}
  if [ "$now" -ge "${nextCheck:-0}" ];then
   screen=$(cmd deviceidle get screen 2>&1)
   nextCheck=$((now+2))
  fi
  off=0
  if [ "$screen" = false ];then off=1;fi
  if [ "$validDisplay" != 1 ] || [ "$rr" != 1 ];then rr=0;fi
  if [ "$rr" = 0 ] || [ "$off" = 1 ];then
   if [ -n "$pipe" ];then stopinput;fi
   restorehz || exit 1
   resilient_caps "$((cpu*off))" "$((gpu*off))" || continue
   if [ "$off" = 1 ];then echo off >phase;else echo active >phase;fi
   idle=0;held=0;elapsed=0;prev=;appliedHz=
   sleep 1;continue
  fi
  caps 0 0 || echo cap-error >phase
  [ -n "$event" ] || exit 1
  if [ -z "$reader" ];then startinput || exit 1;fi
  kill -0 "$reader" 2>/dev/null && kill -0 "$filter" 2>/dev/null || exit 1
  if [ "$lastDelay" != "$delay" ];then lastDelay=$delay;elapsed=0;idle=0;fi
  target=$high;state=active
  if [ "$idle" = 1 ];then target=$lowHz;state=idle;fi
  if [ "$appliedHz" != "$target" ];then
   switchhz "$target" || { echo hz-error >phase;exit 1; }
   appliedHz=$target
  fi
  if [ "$prev" != "$state" ] || [ "$prevHz" != "$target" ];then echo "$state" >phase;fi
  prev=$state;prevHz=$target
  waitsec=2
  if [ "$idle$held" = 00 ];then
   waitMs=$((delayMs-elapsed))
   if [ "$waitMs" -ge 2000 ];then waitMs=2000
   else
    frac=00$((waitMs%1000))
    waitsec="$((waitMs/1000)).${frac: -3}"
   fi
  fi
  if read -t "$waitsec" -r action <&7;then
   idle=0;elapsed=0
   if [ "$action" = down ];then held=1;else held=0;fi
  elif [ "$held" = 1 ];then
   held=0
  elif [ "$idle" = 0 ];then
   elapsed=$((elapsed+waitMs))
   if [ "$elapsed" -ge "$delayMs" ];then idle=1;fi
  fi
 done
 exit 0
fi
if [ "$1" = locks ];then
 dumpsys power | awk '/PARTIAL_WAKE_LOCK/ {sub(/^.*PARTIAL_WAKE_LOCK +/,""); sub(/ isFrozen=.*/,""); print substr($0,1,125); if(++n==25)exit}'
 exit 0
fi
alive(){
 [ -s adaptive.pid ] && read -r pid <adaptive.pid && [ -r "/proc/$pid/cmdline" ] && ps -p "$pid" -o ARGS 2>/dev/null |grep -Fq '/data/adb/ecocore-apk/adaptive.sh worker'
}
config
if alive && { { [ "$1" = migrate ] && [ ! -s display.native ]; } || [ ! -s worker18 ] || { [ "$1" = display ] && [ ! -s worker122 ]; }; };then
 kill -TERM "$pid" || exit 73
 n=0
 while alive && [ "$n" -lt 55 ];do sleep .15;n=$((n+1));done
 if alive;then exit 73;fi
 sleep .2
fi
case "$1" in
 migrate) :;;
 display)
 display "$2" "$3" "$4" || exit 79
 checkpanel || exit 74
 echo "$delay $high $lowHz" >display.next && mv display.next display.cfg || exit 73;;
 tune)
 values "$delay" "$2" "$3" "$4" || exit 72
 matchBins || exit 97
 if policy;then
  if [ "$cpu" = 1 ] && { [ "$cap0" -gt "$x" ] || [ "$cap6" -gt "$y" ]; };then exit 75;fi
  if [ "$gpu" = 1 ];then
   selected=$(idleOptions) || exit 75
   [ "$selected" = "$idleMHz" ] || exit 75
  fi
 fi
 echo "$delay $cap0 $cap6 $idleMHz" >tuning.new && mv tuning.new tuning || exit 73;;
 rr|cpu|gpu)
 if [ "$2" = 1 ];then
  if [ "$1" = gpu ];then gpuLayout || exit 98;fi
  if [ "$1" = cpu ];then
   [ "$(xargs <"${A%/*}/related_cpus")" = "0 1 2 3 4 5" ] && [ "$(xargs <"${B%/*}/related_cpus")" = "6 7" ] || exit 96
   matchBins || exit 97
   echo "$delay $cap0 $cap6 $idleMHz" >tuning.new && mv tuning.new tuning || exit 73
  fi
  if [ "$1" = rr ];then
   touchdev && [ -r "/dev/input/$event" ] && sfnow >/dev/null || exit 100
   dumpsys SurfaceFlinger 2>/dev/null | grep -q debugDisplayModeSetByBackdoor || exit 100
   rm -f hz.modes
  fi
  if [ "$1" != rr ];then
   if ! policy;then
    [ ! -e "$P/changing" ] && [ -w "$A" ] && [ -w "$B" ] || exit 70
    a=$(cat "$A") && b=$(cat "$B") || exit 70
    g=$(cat "$G" 2>/dev/null) || g=0
    case "$a$b$g" in *[!0-9]*)exit 70;;esac
    echo "$boot $a $b $g" >idle.nextbase && mv idle.nextbase idle.base || exit 73
    policy || exit 75
   fi
  fi
  if [ "$1" = cpu ] && { [ "$cap0" -gt "$x" ] || [ "$cap6" -gt "$y" ]; };then exit 75;fi
  if [ "$1" = gpu ];then
   idleMHz=$(idleOptions) || exit 75
   echo "$delay $cap0 $cap6 $idleMHz" >tuning.new && mv tuning.new tuning || exit 73
  fi
  if [ "$1" = rr ];then
   checkpanel || exit 74
  fi
 fi
 case "$1" in rr)rr=$2;;cpu)cpu=$2;;gpu)gpu=$2;;esac
 echo "$boot $rr $cpu $gpu" >adaptive.tmp && mv adaptive.tmp adaptive.cfg || exit 73
 if [ "$2" = 0 ];then
  n=0
  while alive && [ "$n" -lt 40 ];do
   if [ "$rr$cpu$gpu" != 000 ];then case "$1" in rr) [ -f hz.owned ] || [ -f low.hz ] || break;;cpu) [ -f low.a ] || [ -f low.b ] || break;;gpu) [ -f low.g ] || break;;esac;fi
   sleep .15;n=$((n+1))
  done
  if ! alive;then cleanup;fi
 if [ "$rr" = 0 ] && { [ -s hz.owned ] || [ -s low.hz ]; };then restorehz || { echo "刷新率恢复失败，请重试" >hz.warning;exit 73; };fi
 fi;;
 input)
 now=$(cat "$I" 2>/dev/null) || exit 70
 if [ "$2" = reset ];then
  read -r stamp base last <input.orig || exit 74
  [ "$stamp" = "$boot" ] && [ "$last" = "$now" ] || exit 74
  value=$base
 else
  value=$2;base=$now
  if [ -s input.orig ];then
   read -r stamp orig last <input.orig
   if [ "$stamp" = "$boot" ] && [ "$last" = "$now" ];then base=$orig;fi
  fi
  [ "$value" -le "$base" ] || exit 74
 fi
 echo "$boot $now $value" >input.tmp && mv input.tmp input.txn || exit 73
 echo "$value" > "$I" && [ "$(cat "$I")" = "$value" ] || exit 73
 if [ "$2" != reset ];then
  echo "$boot $base $value" >input.next && mv input.next input.orig || exit 73
 fi
 rm -f input.txn || exit 73
 if [ "$2" = reset ];then rm -f input.orig;fi;;
 sleep)
 old=$(settings get global device_idle_constants)
 if [ "$2" = 1 ];then
  [ "$old" = null ] || exit 74
  touch owns.sleep
  settings put global device_idle_constants "$fast"
  sleep .5
  if [ "$(dumpsys deviceidle |grep -Ec '^ +(inactive_to|idle_after_inactive_to)=\+20s0ms')" != 2 ];then
   if [ "$(settings get global device_idle_constants)" = "$fast" ];then settings delete global device_idle_constants >/dev/null;fi
   exit 73
  fi
 else
  [ -e owns.sleep ] && [ "$old" = "$fast" ] || exit 74
  settings delete global device_idle_constants >/dev/null
  [ "$(settings get global device_idle_constants)" = null ] || exit 73
  rm -f owns.sleep
 fi;;
 read)
 if ! alive;then cleanup;fi
 if [ "$rr" = 0 ] && { [ -s hz.owned ] || [ -s low.hz ]; };then restorehz || { echo "刷新率恢复失败，请重试" >hz.warning;exit 73; };fi
 for k in peak_refresh_rate screen_off_timeout device_idle_constants;do
  if [ -s "state.$k" ];then
   ns=system
   if [ "$k" = device_idle_constants ];then ns=global;fi
   read -r before after <"state.$k"
   if [ "$(settings --user 0 get "$ns" "$k")" = "$after" ];then
    if [ "$before" = null ];then settings --user 0 delete "$ns" "$k" >/dev/null
    else settings --user 0 put "$ns" "$k" "$before";fi
    [ "$(settings --user 0 get "$ns" "$k")" = "$before" ] || exit 73
   fi
   rm -f "state.$k"
  fi
 done;;
 *)exit 66;;
esac
 if [ "$rr$cpu$gpu" != 000 ] && ! alive;then
  nohup "$bb" setsid "$bb" flock -n adaptive.lock /system/bin/sh /data/adb/ecocore-apk/adaptive.sh worker </dev/null >/dev/null 2>&1 &
  sleep .35
  if ! alive;then
   if [ "$2" = 1 ];then
    case "$1" in rr)rr=0;;cpu)cpu=0;;gpu)gpu=0;;esac
    echo "$boot $rr $cpu $gpu" >adaptive.tmp && mv adaptive.tmp adaptive.cfg
   fi
   exit 73
  fi
 fi
mode=stopped
if alive;then read -r mode <phase || mode=starting;fi
deep=0
if [ -e owns.sleep ] && [ "$(settings get global device_idle_constants)" = "$fast" ];then deep=1;fi
ms=$(cat "$I" 2>/dev/null) || ms=NA
gpuLevel=$(cat "$G" 2>/dev/null) || gpuLevel=NA
owned=0;inputMax=$ms
if [ -s input.orig ];then
 read -r stamp orig last <input.orig
 if [ "$stamp" = "$boot" ] && [ "$last" = "$ms" ];then owned=1;inputMax=$orig;fi
fi
listA=$(awk '{for(i=1;i<=NF;i++)if($i>=883200&&$i<=2227200)printf "%s%s",n++?",":"",$i}' "${A%/*}/scaling_available_frequencies" 2>/dev/null)
listB=$(awk '{for(i=1;i<=NF;i++)if($i>=1017600&&$i<=2438400)printf "%s%s",n++?",":"",$i}' "${B%/*}/scaling_available_frequencies" 2>/dev/null)
listG=-;floorG=-1;ceilG=-1
if gpuLayout;then
 listG=$(echo "$gpuBins"|tr ' ' ',')
 floorG=$gpuBottom;ceilG=$gpuTop
 if policy;then ceilG=$(gpuIndex "$gpuBins" "$z") || ceilG=$gpuTop;fi
fi
echo "$rr $cpu $gpu $deep $ms $owned $mode $(gethz) $gpuLevel $delay $cap0 $cap6 $idleMHz $high $lowHz $inputMax ${listA:--} ${listB:--} $listG $ceilG $floorG"

