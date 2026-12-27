#!/system/bin/sh
umask 077
export PATH=/system/bin:/system/xbin
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
P=/data/adb/ecocore-power-v1
boot=$(cat /proc/sys/kernel/random/boot_id)
M=/data/adb/modules/AppOpt
fail=0
own(){
 [ "$(readlink /proc/$1/exe 2>/dev/null)" = "$PWD/AppOpt" ]
}
stopEngine(){
 touch disable || return 1
 for p in $(ps -A -o PID,ARGS | awk '/busybox inotifyd - \/data\/system yw$/{print $1}');do
  if [ "$(readlink /proc/$p/cwd)" = "$PWD" ];then kill -TERM "$p";fi
 done
 sleep .3
 for p in $(pidof AppOpt);do if own "$p";then kill -TERM "$p";fi;done
 sleep .35
 for p in $(pidof AppOpt);do if own "$p";then return 1;fi;done
 # Return threads still in the engine's own child groups to the companion CPU group.
 for file in /dev/cpuset/AppOpt/*/tasks;do
  [ -r "$file" ] || continue
  for tid in $(cat "$file");do
   [ -r "/proc/$tid/cgroup" ] || continue
   dest=;cp=
   while IFS=: read -r ix ctrl group;do
    case ",$ctrl," in *,cpuset,*)cp=$group;;*,cpu,*)dest=$group;;esac
   done <"/proc/$tid/cgroup"
   case "$cp" in /AppOpt/*) ;; *)continue;;esac
   case "$dest" in /|/foreground|/background|/key-background|/system-background|/foreground_window|/vip|/game|/graphics|/camera-daemon|/boost|/top-app|/restricted) ;;*)dest=/foreground;;esac
   [ -w "/dev/cpuset$dest/tasks" ] || dest=/foreground
   echo "$tid" >"/dev/cpuset$dest/tasks" 2>/dev/null || :
  done
 done
 # Only undo affinity values matching an EcoCore rule for this process.
 ps -A -o PID,ARGS | "$bb" awk -F'[= ]+' 'NR==FNR{a[$1]=$2;next}{p=$1;n=$2;if(!p){p=$2;n=$3}if(n in a)print p,n,a[n]}' applist.conf - >release.list
 bad=0
 while read -r pid pkg mask;do
  [ -r "/proc/$pid/cmdline" ] || continue
  [ "$(tr '\000' ' ' <"/proc/$pid/cmdline"|cut -d' ' -f1)" = "$pkg" ] || continue
  "$bb" awk -v mask="$mask" 'BEGIN{
    for(i=1;i<ARGC;i++){
     f=ARGV[i];cp="";uid=-1;allowed="";active=""
     c=f "/cpuset";r=(getline cp <c);close(c);if(r<=0)continue
     if(!(cp in masks)){g="/dev/cpuset" cp "/effective_cpus";getline active <g;close(g);masks[cp]=active}
     if(!length(masks[cp])||masks[cp]==mask)continue
     n=f "/status"
     while((getline line <n)>0){
      if(line~/^Uid:/){split(line,a);uid=a[2]%100000}
      if(line~/^Cpus_allowed_list:/){split(line,a);allowed=a[2];break}
     }
     close(n)
     if(uid>=10000&&uid<20000&&allowed==mask)print f
    }
   }' /proc/$pid/task/* >release.threads || { bad=1;continue; }
  while read -r f;do
   [ -d "$f" ] || continue
   taskset -p ff "${f##*/}" >/dev/null 2>&1 || { if [ -d "$f" ];then bad=1;fi; }
  done <release.threads
 done <release.list
 for file in /dev/cpuset/AppOpt/*/tasks;do
  if [ -r "$file" ] && [ -n "$(cat "$file")" ];then bad=1;fi
 done
 rm -f release.list release.threads
 return "$bad"
}
white(){
 while read -r pkg;do
  [ -n "$pkg" ] || continue
  case "$pkg" in *[!A-Za-z0-9_.]*)continue;;esac
  if [ "$1" = - ];then
   if ! cmd deviceidle whitelist </dev/null |grep -Fq "user,$pkg,";then continue;fi
   echo "$pkg" >>paused/allow
  fi
  cmd deviceidle whitelist "$1$pkg" </dev/null |cat >/dev/null
  if cmd deviceidle whitelist </dev/null |grep -Fq "user,$pkg,";then [ "$1" = + ] || fail=1
  else [ "$1" = - ] || fail=1;fi
 done <"$2"
}
if [ "$1" = off ];then
 if [ ! -f paused/saved ];then
  mkdir -p paused
  echo "$boot" >paused/boot
  for f in adaptive.cfg super.cfg;do if [ -s "$f" ];then cp "$f" paused/;else : >paused/$f;fi;done
  if [ -s "$P/pressure.cfg" ];then cp "$P/pressure.cfg" paused/pressure;else : >paused/pressure;fi
  if [ -s "$P/applied" ];then cp "$P/applied" paused/power;else : >paused/power;fi
  sh doze.sh read >paused/deep || exit 78
  : >paused/input
  if [ -s input.orig ];then
   read -r id orig last <input.orig
   if [ "$id" = "$boot" ] && [ "$last" = "$(cat /proc/sys/walt/input_boost/input_boost_ms)" ];then echo "$last" >paused/input;fi
  fi
  : >paused/allow
  touch paused/saved || exit 78
 fi
 touch disable
 sh brightness.sh pause >/dev/null || { fail=1;powerError=87; }
 sh aod.sh pause >/dev/null || fail=1
 sh super.sh stop >/dev/null || { fail=1;bgError=86; }
 echo "$boot 0 0 0" >adaptive.tmp && mv adaptive.tmp adaptive.cfg
 n=0
 while [ -s adaptive.pid ] && [ "$n" -lt 45 ];do sleep .15;n=$((n+1));done
 sh adaptive.sh read >/dev/null || fail=1
 if [ -f low.hz ] || [ -s adaptive.pid ] || [ -e super.owned ];then fail=1;fi
 if [ -s input.orig ] && [ -s paused/input ];then sh adaptive.sh input reset >/dev/null || fail=1;fi
 read -r dm dt rest <paused/deep;sh doze.sh set 0 "$dt" >/dev/null || fail=1
 if read -r id a b c d e x y z l <paused/power && [ "$id" = "$boot" ] && [ "$x" != 0 ];then
  sh masterpower.sh reset >/dev/null || {
   rc=$?
   case "$rc" in 71|81)powerError=$rc;;*)powerError=85;;esac
   fail=1
  }
 fi
 white - master.allow
 stopEngine || fail=1
 if [ "$fail" = 0 ];then touch paused/done;echo off;else rm -f paused/done;exit "${powerError:-${bgError:-78}}";fi
 exit 0
fi
[ "$1" = on ] && [ -f paused/saved ] || exit 78
if [ -d "$M" ] && [ ! -e "$M/disable" ] && [ ! -e "$M/remove" ];then exit 62;fi
white + paused/allow
read -r dm dt rest <paused/deep
if [ "$(cat paused/boot)" = "$boot" ];then
 if read -r id a b c d e x y z l <paused/power && [ "$id" = "$boot" ] && [ "$x" != 0 ];then
  if [ -s paused/pressure ];then cp paused/pressure "$P/pressure.cfg" || fail=1;fi
  sh masterpower.sh apply "$x" "$y" "$z" "$l" >/dev/null || fail=1
 fi
 if [ -s paused/input ];then sh adaptive.sh input "$(cat paused/input)" >/dev/null || fail=1;fi
 rm -f disable
 if [ -s paused/adaptive.cfg ];then cp paused/adaptive.cfg adaptive.cfg;sh adaptive.sh read >/dev/null || fail=1;fi
 if read -r id flag period span <paused/super.cfg && [ "$id" = "$boot" ] && [ "$flag" != 0 ];then
  sh super.sh set "$flag" "$period" "$span" >/dev/null || fail=1
 fi
fi
rm -f disable paused/done paused/saved
if [ -s paused/pressure ] && [ "$(cat paused/boot)" = "$boot" ];then sh masterpower.sh resume >/dev/null || fail=1;fi
sh aod.sh resume >/dev/null || fail=1
sh brightness.sh resume >/dev/null || fail=1
if [ "$dm" = 1 ] || { [ "$dm" = 2 ] && [ "$(cat paused/boot)" = "$boot" ]; };then sh doze.sh set "$dm" "${dt:-20}" >/dev/null || fail=1;fi
sh service.sh >/dev/null 2>&1 || fail=1
if [ "$fail" != 0 ];then echo partial;else echo on;fi
