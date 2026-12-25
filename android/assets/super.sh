#!/system/bin/sh
export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
chain=ECOCORE_150
boot=$(cat /proc/sys/kernel/random/boot_id)
alive(){
 [ -s super.pid ] && read -r pid <super.pid && [ -r "/proc/$pid/cmdline" ] && ps -p "$pid" -o ARGS 2>/dev/null | grep -Fq '/data/adb/ecocore-apk/super.sh run'
}
identity(){
 awk '{sub(/^.*\) /,"");print $20}' "/proc/$1/stat" 2>/dev/null
}
thaw(){
 [ -s super.frozen ] || return 0
 local failed=0 uid pid stamp attempt
 : >super.remaining
 while read -r uid pid stamp;do
  if [ -n "$1" ] && [ "$uid" != "$1" ];then
   echo "$uid $pid $stamp" >>super.remaining;continue
  fi
  [ "$(identity "$pid")" = "$stamp" ] || continue
  cmd activity unfreeze "$pid" </dev/null 2>&1 |cat >/dev/null
  attempt=0
  while [ "$(identity "$pid")" = "$stamp" ] &&
        [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" != false ] &&
        [ "$attempt" -lt 8 ];do
   sleep .1
   attempt=$((attempt+1))
  done
  if [ "$(identity "$pid")" = "$stamp" ] &&
     [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" != false ];then
   echo "$uid $pid $stamp" >>super.remaining
   failed=1
  fi
 done <super.frozen
 mv super.remaining super.frozen && [ "$failed" = 0 ]
}
mediaExemptions(){
 # Fail open if the expected audio or location dump is unavailable.
 dumpsys -t 3 audio </dev/null 2>&1 |cat >super.audio
 dumpsys -t 3 location </dev/null 2>&1 |cat >super.location
 grep -q 'players:' super.audio && grep -q 'Location Providers:' super.location || return 1
 {
  awk '/AudioPlaybackConfiguration/ && /state:started/{sub(/^.*u\/pid:/,"");split($0,a,"/");print a[1]}' super.audio
  awk '/^ +[0-9]+\/.* Request\[/{split($1,a,"/");print a[1]
    if(match($0,/WorkSource\{[0-9]+/))print substr($0,RSTART+11,RLENGTH-11)}' super.location
 } >super.media
 media=" $(tr '\n' ' ' <super.media)"
}
cached(){
 case "$1" in CAC|CACC|CRE|CEM|*' (CACHED_ACTIVITY)'|*' (CACHED_ACTIVITY_CLIENT)'|*' (CACHED_RECENT)'|*' (CACHED_EMPTY)') return 0;;*) return 1;;esac
}
freezeCached(){
 local uid path pid stamp
 for uid in $1;do
  case "$candidates" in *" $uid "*) ;;*)continue;;esac
  case "$media" in *" $uid "*)continue;;esac
  cached "$(cmd activity get-uid-state "$uid" </dev/null 2>&1)" || continue
  for path in /sys/fs/cgroup/apps/uid_"$uid"/pid_*;do
   upt
   [ "$now" -lt "$end" ] && [ ! -e super.reload ] && [ ! -e disable ] || return 0
   read -r savedBoot savedScope savedPeriod savedSpan <super.cfg || return 1
   [ "$savedScope" != 0 ] || return 0
   pid=${path##*/pid_}
   [ -d "$path" ] || continue
   stamp=$(identity "$pid")
   [ -n "$stamp" ] || continue
   [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" = false ] || continue
   cached "$(cmd activity get-uid-state "$uid" </dev/null 2>&1)" || break
   if ! grep -Fxq "$uid $pid $stamp" super.frozen 2>/dev/null;then
    echo "$uid $pid $stamp" >>super.frozen || return 1
   fi
   cmd activity freeze "$pid" </dev/null 2>&1 |cat >/dev/null
  done
 done
}
freezeStatus(){
 local count=0
 if [ -s super.frozen ];then
  while read -r uid pid stamp;do
   [ "$(identity "$pid")" = "$stamp" ] || continue
   if [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" = true ];then count=$((count+1));fi
  done <super.frozen
 fi
 echo "$phase $end $count" >super.status
}
reconcileFrozen(){
 local ownedUid cachedUids
 eligible && mediaExemptions && snapshot || return 1
 if [ -s super.frozen ];then
  awk '{print $1}' super.frozen |sort -u >super.frozen-uids
  while read -r ownedUid;do
   case "$candidates" in *" $ownedUid "*) ;;*)thaw "$ownedUid" || return 1;continue;;esac
   case "$media" in *" $ownedUid "*)thaw "$ownedUid" || return 1;continue;;esac
   if ! cached "$(cmd activity get-uid-state "$ownedUid" </dev/null 2>&1)";then thaw "$ownedUid" || return 1;fi
  done <super.frozen-uids
 fi
 cachedUids=$(awk '$2~/^(CAC|CACC|CRE|CEM)$/&&!seen[$1]++{print $1}' super.states)
 freezeCached "$cachedUids" && freezeStatus
}
clearRules(){
 thaw "" || return 1
 [ -f super.owned ] || return 0
 for x in iptables ip6tables;do
  if "$x" -w 2 -S "$chain" >/dev/null 2>&1;then
   "$x" -w 2 -F "$chain" || return 1
   if "$x" -w 2 -C OUTPUT -j "$chain" 2>/dev/null;then "$x" -w 2 -D OUTPUT -j "$chain" || return 1;fi
   "$x" -w 2 -X "$chain" || return 1
  fi
 done
 rm -f super.owned
}
config(){
 method=0
 if [ -f super.method ];then read -r method <super.method;fi
 flag=0;period=5;span=30
 if [ -f super.cfg ];then
  read -r tag flag period span <super.cfg
  if [ "$tag" != "$boot" ];then flag=0;fi
 fi
}
upt(){ read -r t rest </proc/uptime;now=${t%%.*}; }
eligible(){
 cmd deviceidle whitelist </dev/null 2>&1 | cat >super.allow || return 1
 grep -q '^system,' super.allow && grep -q '^user,' super.allow || return 1
 cmd package list packages -3 -U --user 0 2>&1 | cat >super.apps || return 1
 cmd package list packages -s -U --user 0 2>&1 | cat >super.os || return 1
 [ -s super.os ] && [ -s super.apps ] || return 1
 awk -F'[, :]' 'FILENAME=="super.allow"{skip[$3]=1;next}
 FILENAME=="super.os"{skip[$4]=1;next}
 $2=="io.github.xyzhuang.ecocore"{skip[$4]=1}
 $4~/^1[0-9][0-9][0-9][0-9]$/{count[$4]++}
 END{for(i in count)if(!skip[i]&&count[i]==1)print i}' super.allow super.os super.apps >super.uids || return 1
 candidates=" $(tr '\n' ' ' <super.uids)"
}
background(){
 case "$1" in CEM|CAC|CACC|CRE|SVC|TRNB|LAST|HOME|RCVR) return 0;;*) return 1;;esac
}
render(){
 {
  echo '*filter'
  echo "-F $chain"
  for u in $blocked;do echo "-A $chain ! -o lo -m owner --uid-owner $u -j REJECT";done
  echo COMMIT
 } >super.rules
 for x in iptables-restore ip6tables-restore;do "$x" -w 2 --noflush <super.rules || return 1;done
 set -- $blocked
 echo "$phase $end $#" >super.status
}
snapshot(){
 dumpsys -t 3 activity processes </dev/null 2>&1 |
 awk '/^ *UID u0a[0-9]+:/{sub(/}$/, "", $5); if(!seen[$2]++)print 10000+substr($2,4),$5}' >super.states
 [ -s super.states ]
}
hold(){
 if [ "$method" = 1 ];then
  reconcileFrozen || return 1
  upt;reconcileAt=$((now+5))
  return 0
 fi
 eligible && mediaExemptions && snapshot || return 1
 blocked=
 while read -r uid st;do
  case "$media" in *" $uid "*)continue;;esac
  case "$candidates" in *" $uid "*) if background "$st";then blocked="$blocked $uid";fi;;esac
 done <super.states
 for x in iptables ip6tables;do
  if "$x" -w 2 -S "$chain" >/dev/null 2>&1;then return 1;fi
 done
 touch super.owned
 for x in iptables ip6tables;do "$x" -w 2 -N "$chain" || return 1;done
 render || return 1
 for x in iptables ip6tables;do "$x" -w 2 -I OUTPUT 1 -j "$chain" || return 1;done
}
finish(){
 if [ -n "$watch" ];then echo q >&5;fi
 clearRules || echo 'error 0 0' >super.status
 rm -f super.v191 super.audio super.location super.media super.frozen-uids super.pid super.events super.control super.apps super.allow super.os super.uids super.states super.rules
}
if [ "$1" = run ];then
 trap finish EXIT
 trap 'exit 0' TERM INT
 echo $$ >super.pid
 touch super.v191
 clearRules || exit 76
 rm -f super.control super.events
 "$bb" mkfifo super.control super.events || exit 76
 exec 5<>super.control 6<>super.events
 (read -r quit <&5;echo q) | cmd activity watch-uids 2>&1 | "$bb" cat >&6 &
 watch=$!
 read -t 4 -r first <&6 || exit 76
 case "$first" in *"Watching uid states"*) ;;*)exit 76;;esac
 phase=start;last=;end=0
 while [ -d /data/user/0/io.github.xyzhuang.ecocore ];do
  config
  [ "$flag" != 0 ] || break
  kill -0 "$watch" 2>/dev/null || exit 76
  upt
  if [ "$last" != "$period/$span/$method" ] || [ -e super.reload ];then
   rm -f super.reload
   clearRules || exit 76
   phase=start;last="$period/$span/$method"
  fi
  if [ "$now" -ge "${checkAt:-0}" ];then
   side=0
   case "$(cmd deviceidle get screen 2>&1)" in
    true)side=1;;
    false)side=2;;
   esac
   checkAt=$((now+3))
  fi
  if [ "$((flag & side))" = 0 ];then
   if [ "$phase" != sleep ];then clearRules || exit 76;phase=sleep;echo "sleep 0 0" >super.status;fi
  elif [ "$phase" = start ] || [ "$phase" = sleep ] || [ "$now" -ge "$end" ];then
   if [ "$phase" = hold ];then
    clearRules || exit 76
    upt
    phase=open;end=$((now+span));echo "open $end 0" >super.status
   else
    phase=hold;end=$((now+period*60-span))
    hold || exit 76
   fi
  fi
  if [ "$method" = 1 ] && [ "$phase" = hold ];then
   upt
   if [ "$now" -ge "$reconcileAt" ] && [ "$now" -lt "$end" ];then
    reconcileFrozen || exit 76
    upt;reconcileAt=$((now+5))
   fi
  fi
  if read -t 2 -r uid action st other <&6 && [ "$phase" = hold ];then
   case "$uid" in ''|*[!0-9]*)continue;;esac
   case "$candidates" in *" $uid "*) ;;*)continue;;esac
   case "$action" in procstate|gone|active) ;;*)continue;;esac
   if [ "$method" = 1 ];then
    if [ "$action" = procstate ] && cached "$st";then
     # Coalesce nearby process changes into one scan with fresh exemptions.
     upt
     if [ "$((now+1))" -lt "$reconcileAt" ];then reconcileAt=$((now+1));fi
    else
     thaw "$uid" || exit 76
     freezeStatus
    fi
    continue
   fi
   case "$media" in *" $uid "*)continue;;esac
   case "$blocked " in
    *" $uid "*)
     if [ "$action" != procstate ] || ! background "$st";then
      blocked=$(echo "$blocked " |sed "s/ $uid / /")
      render || exit 76
     fi;;
    *) if [ "$action" = procstate ] && background "$st";then blocked="$blocked $uid";render || exit 76;fi;;
   esac
  fi
 done
 exit 0
fi
if [ "$1" = supervise ];then
 sh /data/adb/ecocore-apk/super.sh run
 result=$?
 clearRules
 if [ "$result" != 0 ];then echo 'error 0 0' >super.status;fi
 exit "$result"
fi
config
if [ "$1" = stop ];then set -- set 0 "$period" "$span";fi
if [ "$1" = set ];then
 case "$2" in 0|1|2|3) ;;*)exit 72;;esac
 case "$3" in 1|2|3|5|10|15|20|30|45|60) ;;*)exit 72;;esac
 case "$4" in 10|15|20|30|45|60|90|120|180|300) ;;*)exit 72;;esac
 [ "$4" -lt "$(($3*60))" ] || exit 77
 if [ -n "$5" ];then
  case "$5" in 0|1) ;;*)exit 72;;esac
  if alive && [ ! -f super.v191 ];then
   kill -TERM "$pid" || exit 76
   n=0
   while alive && [ "$n" -lt 30 ];do sleep .15;n=$((n+1));done
   if alive;then exit 76;fi
  fi
  method=$5
  echo "$method" >super.method.new && mv super.method.new super.method || exit 76
 fi
 flag=$2;period=$3;span=$4
 echo "$boot $flag $period $span" >super.tmp && mv super.tmp super.cfg || exit 76
 if [ "$flag" != 0 ];then
  touch super.reload
  if ! alive;then
   echo 'start 0 0' >super.status
   nohup "$bb" setsid "$bb" flock -n super.lock sh /data/adb/ecocore-apk/super.sh supervise </dev/null >/dev/null 2>&1 &
  fi
 fi
 n=0
 while [ "$n" -lt 45 ];do
  if [ "$flag" = 0 ];then if ! alive;then break;fi
  elif alive && [ ! -e super.reload ] && grep -qE '^(hold|sleep|open) ' super.status;then break;fi
  sleep .15;n=$((n+1))
 done
 if [ "$flag" != 0 ] && ! alive;then exit 76;fi
 if [ "$flag" = 0 ] && alive;then exit 76;fi
fi
phase=off;end=0;count=0
if alive;then read -r phase end count <super.status
else
 clearRules || exit 76
 if [ "$flag" != 0 ];then phase=error;fi
fi
upt
echo "$flag $period $span $phase $((end-now)) $count $method"

