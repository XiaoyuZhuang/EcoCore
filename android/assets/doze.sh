#!/system/bin/sh
export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
boot=$(cat /proc/sys/kernel/random/boot_id)
mild=inactive_to=20000,idle_after_inactive_to=20000
alive(){
 [ -s doze.pid ] && read -r pid <doze.pid && [ -r "/proc/$pid/cmdline" ] && ps -p "$pid" -o ARGS 2>/dev/null |grep -Fq '/data/adb/ecocore-apk/doze.sh worker'
}
unlock(){
 [ -f doze.own ] || return 0
 if [ "$(cat doze.own)" = "$boot" ];then
  cmd deviceidle unforce 2>&1 |cat >/dev/null
  [ "$(cmd deviceidle get force 2>&1)" = false ] || return 1
 fi
 rm -f doze.own
}
prefs(){
 mode=0;delay=20
 if [ -s doze.cfg ];then
  read -r tag choice waitsec <doze.cfg
  delay=$waitsec
  if [ "$tag" = "$boot" ] && [ "$choice" = 2 ];then mode=2;fi
 fi
 if [ -e owns.sleep ] && [ "$(settings get global device_idle_constants)" = "$mild" ];then mode=1;fi
}
eligible(){
 [ "$(cmd deviceidle get screen 2>&1)" = false ] && [ "$(cmd deviceidle get charging 2>&1)" = false ]
}
upt(){ read -r ts rest </proc/uptime;now=${ts%%.*}; }
if [ "$1" = worker ];then
 trap 'unlock;rm -f doze.pid' EXIT
 trap 'exit 0' INT TERM HUP
 echo $$ >doze.pid
 start=0;doneOnce=0;last=
 while [ ! -e disable ] && [ -d /data/user/0/io.github.xyzhuang.ecocore ];do
  prefs
  [ "$mode" = 2 ] || exit 0
  unlock || { echo error >doze.phase;sleep 1;continue; }
  if [ "$last" != "$delay" ];then last=$delay;start=0;doneOnce=0;fi
  if ! eligible;then
   if [ "$start" != 0 ] && [ "$doneOnce" = 0 ];then echo waiting >doze.phase;fi
   start=0;doneOnce=0
   sleep 3;continue
  fi
  if [ "$doneOnce" = 1 ];then sleep 4;continue;fi
  upt
  if [ "$start" = 0 ];then start=$now;echo countdown >doze.phase;fi
  if [ "$((now-start))" -lt "$delay" ];then sleep 1;continue;fi
  doneOnce=1
  case "$(cmd deviceidle get deep 2>&1)" in
   IDLE|IDLE_MAINTENANCE) echo system >doze.phase;continue;;
   INACTIVE|IDLE_PENDING|SENSING|LOCATING|QUICK_DOZE_DELAY|ACTIVE) ;;
   *) echo denied >doze.phase;continue;;
  esac
  if [ "$(cmd deviceidle get force 2>&1)" != false ] || ! eligible;then echo denied >doze.phase;continue;fi
  prefs
  [ "$mode" = 2 ] && [ ! -f disable ] || exit 0
  echo "$boot" >doze.tmp && mv doze.tmp doze.own || exit 1
  # Always release forced mode immediately. Keep screen and charging exits under Android control.
  timeout 4 cmd deviceidle force-idle deep 2>&1 |cat >/dev/null
  unlock || continue
  if [ "$(cmd deviceidle get deep 2>&1)" = IDLE ];then echo entered >doze.phase
  else echo denied >doze.phase;fi
  upt
  echo "$start $now $((now-start)) $(cat doze.phase)" >doze.last
 done
 exit 0
fi
prefs
if [ "$1" = revive ];then
 if ! alive;then unlock || exit 73;fi
 if [ "$mode" = 2 ] && [ ! -e disable ] && ! alive;then
  nohup "$bb" setsid "$bb" flock -n doze.lock sh /data/adb/ecocore-apk/doze.sh worker </dev/null >/dev/null 2>&1 &
 fi
 exit 0
fi
if [ "$1" = set ];then
 case "$2" in 0|1|2) ;;*)exit 72;;esac
 case "$3" in ''|*[!0-9]*)exit 72;;esac
 [ "$3" -ge 10 ] && [ "$3" -le 1800 ] || exit 72
 if [ "$2" = 1 ] && [ "$mode" != 1 ] && [ "$(settings get global device_idle_constants)" != null ];then exit 74;fi
 if [ "$2" != 2 ];then
  echo "$boot 0 $3" >doze.next && mv doze.next doze.cfg || exit 73
  n=0
  while alive && [ "$n" -lt 65 ];do sleep .15;n=$((n+1));done
  if alive;then exit 73;fi
  unlock || exit 73
 fi
 if [ "$mode" = 1 ] && [ "$2" != 1 ];then
  settings delete global device_idle_constants >/dev/null
  [ "$(settings get global device_idle_constants)" = null ] || exit 73
  rm -f owns.sleep
 fi
 if [ "$2" = 1 ] && [ "$mode" != 1 ];then
  touch owns.sleep || exit 73
  settings put global device_idle_constants "$mild"
  sleep .5
  if [ "$(dumpsys deviceidle |grep -Ec '^ +(inactive_to|idle_after_inactive_to)=\+20s0ms')" != 2 ];then
   if [ "$(settings get global device_idle_constants)" = "$mild" ];then settings delete global device_idle_constants >/dev/null;fi
   [ "$(settings get global device_idle_constants)" != "$mild" ] && rm -f owns.sleep
   exit 73
  fi
 fi
 echo "$boot $2 $3" >doze.next && mv doze.next doze.cfg || exit 73
 prefs
 if [ "$mode" = 2 ] && ! alive;then
  [ ! -f disable ] || exit 73
  rm -f doze.last
  echo waiting >doze.phase
  nohup "$bb" setsid "$bb" flock -n doze.lock sh /data/adb/ecocore-apk/doze.sh worker </dev/null >/dev/null 2>&1 &
  sleep .45
  alive || { echo "$boot 0 $3" >doze.cfg;exit 73; }
 fi
fi
phase=normal
if ! alive;then unlock || exit 73;fi
if [ "$mode" = 2 ];then
 if alive;then read -r phase <doze.phase;else phase=error;fi
fi
echo "$mode $delay $phase"
