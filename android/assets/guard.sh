#!/system/bin/sh
# Only watch user frequency limits. No thermal, voltage, governor or boot-time changes.
cd /data/adb/ecocore-power-v1 || exit 1
umask 077
bb=/data/adb/ksu/bin/busybox
p0=/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq
p6=/sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq
gpu=/sys/class/kgsl/kgsl-3d0
boot=$(cat /proc/sys/kernel/random/boot_id)
pipe=watch.$$
"$bb" mkfifo "$pipe" || exit 1
exec 5<>"$pipe"
"$bb" inotifyd - "$p0:w" "$p6:w" "$gpu/max_pwrlevel:w" "$gpu/min_pwrlevel:w" "$gpu/default_pwrlevel:w" >&5 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null; rm -f "$pipe" guard.pid' EXIT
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
  [ ! -e /data/user_de/0/com.ruoqing.freqcap/files/root/enabled ] || exit 0
  [ -d /data/user/0/io.github.xyzhuang.ecocore ] || exit 0
  if [ "$lastx" != "$x/$y/$z/$low" ];then
   lastx="$x/$y/$z/$low"
   levels=$(cat "$gpu/freq_table_mhz")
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
   if [ "$low" = 1 ];then startLevel=17;fi
   for node in "$gpu/min_pwrlevel" "$gpu/default_pwrlevel";do
    read -r cur < "$node"
    if [ "$cur" -lt "$startLevel" ] && [ ! -e changing ];then echo "$startLevel" > "$node" && count=$((count+1));fi
   done
  fi
  if [ "$count" -gt 0 ];then
   sleep .15
  fi
 fi
 count=0
 read -t 5 -r event <&5 || :
done

