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
 [ "$1" = thread ] || touch disable || return 1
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
if [ "$1" = recover-thread ] || { [ "$1" = feature ] && [ "$2" = thread ]; };then
 touch thread.lock || exit 73
 exec 0<thread.lock
 "$bb" flock -n 0 || exit 102
 if [ "$1" = recover-thread ];then
  [ -e thread.off ] && [ -e thread.pending ] || exit 0
  stopEngine thread || exit 78
  rm -f thread.pending;exit 0
 fi
fi
if [ "$1" = feature ];then
 [ ! -f disable ] || exit 78
 case "$2:$3" in
 thread:0) touch thread.off thread.pending && stopEngine thread || exit 78
  rm -f thread.pending;;
 thread:1)
  [ "$(cat /sys/devices/system/cpu/online)" = 0-7 ] || exit 70
  rm -f thread.off thread.pending
  sh service.sh >/dev/null 2>&1
  for pid in $(pidof AppOpt);do if own "$pid";then exit 0;fi;done
  touch thread.off;exit 64;;
 caps:0)
  if [ -s "$P/applied" ] && read -r tag a b g l d x y z low <"$P/applied" && [ "$tag" = "$boot" ] && [ "$x" -gt 0 ];then
   echo "$x $y $z $low" >caps.next || exit 73
   sh masterpower.sh apply "$a" "$b" 0 0 >/dev/null || exit $?
  else echo "1996800 1977600 826 1" >caps.next;fi
  mv caps.next caps.off || exit 73;;
 caps:1)
  read -r x y z low <caps.off || exit 73
  sh masterpower.sh preset "$x" "$y" "$z" "$low" >caps.report || exit $?
  if [ "$(awk 'NR==1{print $8}' caps.report)" = 0 ];then echo CPU_ONLY;fi
  rm -f caps.off;;
 touch:0)
  echo none >touch.next
  if [ -s input.orig ] && read -r tag base last <input.orig && [ "$tag" = "$boot" ] && [ "$last" = "$(cat /proc/sys/walt/input_boost/input_boost_ms)" ];then
   echo "$last" >touch.next
   sh adaptive.sh input reset >/dev/null || exit $?
  fi
  mv touch.next touch.off;;
 touch:1)
  read -r v <touch.off || exit 73
  if [ "$v" != none ];then
   [ -r /proc/sys/walt/input_boost/input_boost_ms ] && [ -w /proc/sys/walt/input_boost/input_boost_ms ] || exit 70
   sh adaptive.sh input "$v" >/dev/null || exit $?;fi
  rm -f touch.off;;
 sleep:0)
  sh doze.sh read >sleep.next || exit 73
  read -r dm dt rest <sleep.next || exit 73
  sh doze.sh set 0 "$dt" >/dev/null || exit $?
  mv sleep.next sleep.off;;
 sleep:1)
  read -r dm dt rest <sleep.off || exit 73
  sh doze.sh set "$dm" "$dt" >/dev/null || exit $?
  rm -f sleep.off;;
 idle:0|refresh:0)
  if [ -s adaptive.cfg ] && read -r tag r c g <adaptive.cfg && [ "$tag" = "$boot" ];then echo "$r $c $g" >state.next
  else echo "0 0 0" >state.next;fi
  read -r r c g rest <state.next || exit 73
  echo "$r $c $g" >"$2.next"
  if [ "$2" = idle ];then c=0;g=0;else r=0;fi
  echo "$boot $r $c $g" >adaptive.tmp && mv adaptive.tmp adaptive.cfg || exit 73
  mv "$2.next" "$2.off"
  sh adaptive.sh read >/dev/null || exit $?
  if [ "$2" = refresh ] && [ -e hz.owned ];then exit 93;fi
  if [ "$2" = idle ];then
   n=0
   while [ -e low.a ] || [ -e low.b ] || [ -e low.g ];do
    n=$((n+1));[ "$n" -lt 35 ] || exit 78;sleep .15
   done
   rm -f idle.base
  fi;;
 idle:1|refresh:1)
  if [ "$2" = idle ];then
   gpuOK=$(sh masterpower.sh probe) || exit $?
   rm -f idle.base
  fi
  read -r r c g <"$2.off" || exit 73
  if [ "$2" = idle ];then
   if [ "$gpuOK" != 1 ];then
    [ "$c" = 1 ] || exit 98
    g=0
   fi
   sh adaptive.sh cpu "$c" >/dev/null || exit $?
   sh adaptive.sh gpu "$g" >/dev/null || { rc=$?;sh adaptive.sh cpu 0 >/dev/null;exit "$rc"; }
   if [ "$gpuOK" = 0 ];then echo CPU_ONLY;fi
  else sh adaptive.sh rr "$r" >/dev/null || exit $?;fi
  rm -f "$2.off";;
 *)exit 66;;
 esac
 exit 0
fi
if [ "$1" = off ];then
 if [ -s input.txn ];then sh adaptive.sh recover-input || fail=1;fi
 if [ ! -f paused/saved ];then
  mkdir -p paused
  echo "$boot" >paused/boot
  for f in adaptive.cfg super.cfg;do if [ -s "$f" ];then cp "$f" paused/ || exit 78;else : >paused/$f || exit 78;fi;done
  if [ -s "$P/pressure.cfg" ];then cp "$P/pressure.cfg" paused/pressure || exit 78;else : >paused/pressure || exit 78;fi
  if [ -s "$P/applied" ];then cp "$P/applied" paused/power || exit 78;else : >paused/power || exit 78;fi
  if [ -s doze.cfg ] || [ -e owns.sleep ] || [ -e doze.own ] || [ -s doze.pid ];then
   sh doze.sh read >paused/deep || exit 78
  else echo "0 20 normal" >paused/deep;fi
  : >paused/input
  if [ -s input.orig ];then
   read -r id orig last <input.orig
   if [ "$id" = "$boot" ] && [ "$last" = "$(cat /proc/sys/walt/input_boost/input_boost_ms)" ];then echo "$last" >paused/input;fi
  fi
  : >paused/allow
  touch paused/saved || exit 78
 fi
 touch disable || exit 78
 if [ -e curve.owned ] || [ -e rgb.owned ] || [ -s curve.pid ] || grep -qs '^1 ' curve.cfg;then
 sh brightness.sh pause >/dev/null || { fail=1;powerError=87; }
 fi
 if [ -f aod.enabled ] || grep -qs '^[123]' aod.applied;then sh aod.sh pause >/dev/null || fail=1;fi
 if [ -f super.owned ] || [ -s super.frozen ] || [ -s super.pid ] || grep -qs '^[^ ]* [123] ' super.cfg;then
 sh super.sh stop >/dev/null || { fail=1;bgError=86; }
 fi
 if [ -s adaptive.pid ] || [ -f hz.owned ] || [ -e low.hz ] || [ -e low.a ] || [ -e low.b ] || [ -e low.g ] || grep -qs ' 1' adaptive.cfg;then
 echo "$boot 0 0 0" >adaptive.tmp && mv adaptive.tmp adaptive.cfg || exit 78
 n=0
 while [ -s adaptive.pid ] && [ "$n" -lt 45 ];do sleep .15;n=$((n+1));done
 sh adaptive.sh read >/dev/null || fail=1
 fi
 for pending in hz.owned low.hz low.a low.b low.g super.owned;do [ ! -e "$pending" ] || fail=1;done
 if [ -s adaptive.pid ] || [ -s super.frozen ];then fail=1;fi
 if [ -s input.orig ] && [ -s paused/input ];then sh adaptive.sh input reset >/dev/null || fail=1;fi
 read -r dm dt rest <paused/deep
 if [ "$dm" != 0 ] || [ -e doze.own ] || [ -s doze.pid ];then sh doze.sh set 0 "$dt" >/dev/null || fail=1;fi
 if [ -e "$P/rollback203" ] || { read -r id a b c d e x y z l <paused/power && [ "$id" = "$boot" ] && [ "$x" != 0 ]; };then
  sh masterpower.sh reset >/dev/null || {
   rc=$?
   case "$rc" in 71|81)powerError=$rc;;*)powerError=85;;esac
   fail=1
  }
 fi
 white - master.allow
 if [ ! -e thread.off ] || [ -e thread.pending ];then stopEngine || fail=1;fi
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
 if grep -qs " 1" paused/adaptive.cfg;then cp paused/adaptive.cfg adaptive.cfg;sh adaptive.sh read >/dev/null || fail=1;fi
 if read -r id flag period span <paused/super.cfg && [ "$id" = "$boot" ] && [ "$flag" != 0 ];then
  sh super.sh set "$flag" "$period" "$span" >/dev/null || fail=1
 fi
fi
rm -f disable paused/done paused/saved
if [ -s paused/pressure ] && [ "$(cat paused/boot)" = "$boot" ];then sh masterpower.sh resume >/dev/null || fail=1;fi
[ ! -f aod.enabled ] || sh aod.sh resume >/dev/null || fail=1
if grep -qs "^1 " curve.cfg;then sh brightness.sh resume >/dev/null || fail=1;fi
if [ "$dm" = 1 ] || { [ "$dm" = 2 ] && [ "$(cat paused/boot)" = "$boot" ]; };then sh doze.sh set "$dm" "${dt:-20}" >/dev/null || fail=1;fi
[ -e thread.off ] || sh service.sh >/dev/null 2>&1 || fail=1
if [ "$fail" != 0 ];then echo partial;else echo on;fi
