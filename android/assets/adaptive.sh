#!/system/bin/sh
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
  dumpsys display | awk '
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
 line=$(dumpsys display | grep -m1 -o 'mActiveSfDisplayMode=DisplayMode{[^}]*}') || return 1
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
bootfps(){
 if [ -s hz.boot ];then read -r v <hz.boot;echo "$v";return 0;fi
 local v
 v=$(cmd display get-active-display-mode-at-start 0 2>/dev/null|awk '{print $NF}')
 v=${v%%.*}
 case "$v" in ''|*[!0-9]*)v=60;;esac
 echo "$v" >hz.boot.tmp && mv hz.boot.tmp hz.boot
 echo "$v"
}
gethz(){ if [ -s hz.state ];then read -r v <hz.state;echo "$v";else sfnow;fi; }
# Legacy settings-era state: restore those keys once, then forget it.
restorehz(){
 if [ -s low.hz ];then
  local peak min last
  read -r peak min last <low.hz
  if [ -z "$last" ];then last=$min;min=null;fi
  if [ "$(settings --user 0 get system peak_refresh_rate)" = "$last" ];then
   if [ "$peak" = null ];then settings --user 0 delete system peak_refresh_rate >/dev/null
   else settings --user 0 put system peak_refresh_rate "$peak" >/dev/null;fi
  fi
  if [ "$(settings --user 0 get system min_refresh_rate)" = "$last" ];then
   if [ "$min" = null ];then settings --user 0 delete system min_refresh_rate >/dev/null
   else settings --user 0 put system min_refresh_rate "$min" >/dev/null;fi
  fi
  rm -f low.hz
 fi
 switchhz 0
}
switchhz(){
 local target=$1 want cur id
 if [ "$target" = 0 ];then want=$(bootfps);else want=$target;fi
 [ -n "$want" ] || return 1
 cur=$(sfnow) || return 1
 if [ "$cur" = "$want" ];then echo "$want" >hz.state.tmp && mv hz.state.tmp hz.state;return 0;fi
 id=$(sfid "$want") || return 1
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
 [ -s "$P/applied" ] || return 1
 read -r id oa ob og ol od x y z low < "$P/applied"
 [ "$id" = "$boot" ] && [ "$x" -gt 0 ] && [ ! -f "$P/changing" ]
}
limit(){
 local node=$1 target=$2 file=$3 base=$4 cur
 read -r cur < "$node" || return 1
 if [ "$target" -lt "$base" ];then
  if [ "$cur" -gt "$target" ] || { [ -s "$file" ] && [ "$cur" -ne "$target" ] && [ "$(cat "$file")" != "$boot $target" ]; };then
   echo "$boot $target" > "$file"
   echo "$target" > "$node" || return 1
   read -r cur < "$node"
   [ "$cur" -le "$target" ] || return 1
  fi
 elif [ -f "$file" ];then
  if [ "$(cut -d" " -f1 "$file")" = "$boot" ];then echo "$base" > "$node" || return 1;fi
  rm -f "$file"
 fi
}
caps(){
 [ ! -f "$P/changing" ] || return 0
 if ! policy;then rm -f low.a low.b low.g;return 0;fi
 if [ "$1" = 1 ];then
  limit "$A" "$cap0" low.a "$x" || return 1
  limit "$B" "$cap6" low.b "$y" || return 1
 else
  limit "$A" "$x" low.a "$x" || return 1
  limit "$B" "$y" low.b "$y" || return 1
 fi
 read -r cur < "$G"
 if [ "$2" = 1 ] && [ "$z" -gt "$idleMHz" ];then
  if [ "$cur" -lt "$slot" ] || { [ -s low.g ] && [ "$cur" != "$slot" ]; };then
   echo "$boot" >low.g
   echo "$slot" > "$G" && [ "$(cat "$G")" = "$slot" ] || return 1
  fi
 elif [ -f low.g ];then
  if [ "$z" -gt 0 ] && [ "$(cat low.g)" = "$boot" ];then
   idx=0
   for f in $(cat /sys/class/kgsl/kgsl-3d0/freq_table_mhz);do
    if [ "$z" = "$f" ];then echo "$idx" > "$G" || return 1;break;fi
    idx=$((idx+1))
   done
  fi
  rm -f low.g
 fi
}
values(){
 parseDelay "$1" || return 1
 case "$2" in 883200|998400|1113600|1228800|1324800|1440000|1555200|1670400|1785600|1900800|1996800|2112000|2227200) ;;*)return 1;;esac
 case "$3" in 1017600|1132800|1267200|1382400|1497600|1632000|1747200|1862400|1977600|2112000|2227200|2438400) ;;*)return 1;;esac
 case "$4" in 342)slot=13;;382)slot=12;;422)slot=11;;461)slot=10;;500)slot=9;;539)slot=8;;578)slot=7;;646)slot=6;;726)slot=5;;*)return 1;;esac
 delay=$1;cap0=$2;cap6=$3;idleMHz=$4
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
 if [ -s display.cfg ];then read -r t hi lo <display.cfg;display "$t" "$hi" "$lo" || :;fi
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
 native-caps) config;resilient_caps "$((cpu*$2))" "$((gpu*$2))";exit $?;;
 native-hz) case "$2" in 0|60|90|120|185) switchhz "$2";exit $?;;*)exit 72;;esac;;
esac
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
  resilient_caps "$((cpu*off))" "$((gpu*off))" || continue
  if [ "$rr" = 0 ] || [ "$off" = 1 ];then
   if [ -n "$pipe" ];then stopinput;fi
   restorehz || exit 1
   if [ "$off" = 1 ];then echo off >phase;else echo active >phase;fi
   idle=0;held=0;elapsed=0;prev=;appliedHz=
   sleep 1;continue
  fi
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
 if policy;then
  if [ "$cpu" = 1 ] && { [ "$cap0" -gt "$x" ] || [ "$cap6" -gt "$y" ]; };then exit 75;fi
  if [ "$gpu" = 1 ] && [ "$idleMHz" -ge "$z" ];then exit 75;fi
 fi
 echo "$delay $cap0 $cap6 $idleMHz" >tuning.new && mv tuning.new tuning || exit 73;;
 rr|cpu|gpu)
 if [ "$2" = 1 ];then
  [ "$(getprop ro.soc.model)" = SM8850 ] || exit 70
  if [ "$1" = rr ];then touchdev || exit 70;fi
  if [ "$1" != rr ];then policy || exit 75;fi
  if [ "$1" = cpu ] && { [ "$cap0" -gt "$x" ] || [ "$cap6" -gt "$y" ]; };then exit 75;fi
  if [ "$1" = gpu ] && [ "$z" -le "$idleMHz" ];then exit 75;fi
  if [ "$1" = rr ];then
   checkpanel || exit 74
  fi
 fi
 case "$1" in rr)rr=$2;;cpu)cpu=$2;;gpu)gpu=$2;;esac
 echo "$boot $rr $cpu $gpu" >adaptive.tmp && mv adaptive.tmp adaptive.cfg || exit 73
 if [ "$2" = 0 ];then
  n=0
  while alive && [ "$n" -lt 40 ];do
   if [ "$rr$cpu$gpu" != 000 ];then case "$1" in rr) [ -f low.hz ] || break;;cpu) [ -f low.a ] || [ -f low.b ] || break;;gpu) [ -f low.g ] || break;;esac;fi
   sleep .15;n=$((n+1))
  done
  if ! alive;then cleanup;fi
 fi;;
 input)
 now=$(cat "$I") || exit 70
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
  echo "$boot $base $value" >input.orig
 fi
 echo "$value" > "$I" && [ "$(cat "$I")" = "$value" ] || exit 73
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
  alive || exit 73
 fi
mode=stopped
if alive;then read -r mode <phase || mode=starting;fi
deep=0
if [ -e owns.sleep ] && [ "$(settings get global device_idle_constants)" = "$fast" ];then deep=1;fi
ms=$(cat "$I") || ms=NA
owned=0;inputMax=$ms
if [ -s input.orig ];then
 read -r stamp orig last <input.orig
 if [ "$stamp" = "$boot" ] && [ "$last" = "$ms" ];then owned=1;inputMax=$orig;fi
fi
echo "$rr $cpu $gpu $deep $ms $owned $mode $(gethz) $(cat "$G") $delay $cap0 $cap6 $idleMHz $high $lowHz $inputMax"

