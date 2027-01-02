#!/system/bin/sh
export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
chain=ECOCORE_150
boot=$(cat /proc/sys/kernel/random/boot_id)
alive(){
 [ -s super.pid ] && read -r pid <super.pid || return 1
 case "$pid" in ''|*[!0-9]*)return 1;;esac
 [ -r "/proc/$pid/cmdline" ] || return 1
 if [ "$(readlink "/proc/$pid/exe")" = "$PWD/eco-monitor" ];then
  read -r comm <"/proc/$pid/comm" && [ "$comm" = eco-freeze ]
 else
  ps -p "$pid" -o ARGS 2>/dev/null | grep -Fq '/data/adb/ecocore-apk/super.sh run'
 fi
}
identity(){
 awk '{sub(/^.*\) /,"");print $20}' "/proc/$1/stat" 2>/dev/null
}
# Android may leave a pid_* directory behind after PID reuse. Never
# operate on that directory's new occupant or on an isolated process.
sameProcess(){
 [ -n "$3" ] && [ "$(identity "$2")" = "$3" ] &&
 [ "$(awk '/^Uid:/{print $2;exit}' "/proc/$2/status" 2>/dev/null)" = "$1" ]
}
reason(){
 echo "$(date +%s) $1" >super.last-error
}
# A vendor freezer may still hold a cgroup after ActivityManager has released it.
# Only use this fallback after the normal retries. Never write cgroup.freeze directly.
amReleased(){
 local pkg
 pkg=$(tr '\000' '\n' <"/proc/$2/cmdline" | head -1)
 pkg=${pkg%%:*}
 case "$pkg" in ''|*[!A-Za-z0-9_.]*)return 1;;esac
 dumpsys -t 3 activity processes "$pkg" </dev/null 2>/dev/null | "$bb" awk -v uid="$1" -v pid="$2" '
  /\*APP\*/ {hit=($2=="UID" && $3==uid && index($0," " pid ":")>0);next}
  hit && /isFrozen=/ {if($0~/isFrozen=false([[:space:]]|$)/ && $0~/isPendingFreeze=false([[:space:]]|$)/)ok=1;hit=0}
  END{exit !ok}' && sameProcess "$1" "$2" "$3"
}
thaw(){
 [ -s super.frozen ] || return 0
 local failed=0 uid pid stamp attempt state
 : >super.remaining
 while read -r uid pid stamp;do
  if [ -n "$1" ] && [ "$uid" != "$1" ];then
   echo "$uid $pid $stamp" >>super.remaining;continue
  fi
  sameProcess "$uid" "$pid" "$stamp" || continue
  # A terminated task and a task already released by Android need no
  # further action. Never insist on keeping the process unfrozen.
  attempt=0
  while sameProcess "$uid" "$pid" "$stamp";do
   state=$(cmd activity isfrozen "$pid" </dev/null 2>&1)
   case "$state" in
    false|*"could not find process"*) break;;
   esac
   if [ "$attempt" -ge 3 ];then
    if [ "$state" = true ] && amReleased "$uid" "$pid" "$stamp";then break;fi
    echo "$uid $pid $stamp" >>super.remaining
    failed=1;reason thaw;break
   fi
   if [ "$state" = true ] && sameProcess "$uid" "$pid" "$stamp";then
    cmd activity unfreeze "$pid" </dev/null 2>&1 |cat >/dev/null || :
   fi
   sleep .1
   attempt=$((attempt+1))
  done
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
   sameProcess "$uid" "$pid" "$stamp" || continue
   read -r frozen <"$path/cgroup.freeze" 2>/dev/null || continue
   [ "$frozen" = 0 ] || continue
   [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" = false ] || continue
   cached "$(cmd activity get-uid-state "$uid" </dev/null 2>&1)" || break
   sameProcess "$uid" "$pid" "$stamp" || continue
   if ! grep -Fxq "$uid $pid $stamp" super.frozen 2>/dev/null;then
    echo "$uid $pid $stamp" >>super.frozen || return 1
   fi
   # Never use --sticky. The system can thaw a foreground process.
   cmd activity freeze "$pid" </dev/null 2>&1 |cat >/dev/null
   if [ "$(cmd activity isfrozen "$pid" </dev/null 2>&1)" = false ];then
    # Do not later thaw a process that we failed to freeze.
    grep -Fvx "$uid $pid $stamp" super.frozen >super.remaining
    mv super.remaining super.frozen || return 1
    continue
   fi
   if ! cached "$(cmd activity get-uid-state "$uid" </dev/null 2>&1)";then
    thaw "$uid" || return 1
    break
   fi
  done
 done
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
# Legacy values are minutes. Non-whole minutes use an explicit seconds suffix.
periodValue(){
 local digits=${1%s}
 case "$digits" in ''|0*|*[!0-9]*|??????*)return 1;;esac
 case "$1" in *s)cycleSeconds=$digits;;*)cycleSeconds=$((digits*60));;esac
 [ "$cycleSeconds" -ge 10 ] && [ "$cycleSeconds" -le 86400 ]
}
config(){
 method=0
 if [ -f super.method ];then read -r method <super.method;fi
 flag=0;period=5;span=30
 if [ -f super.cfg ];then
  read -r tag flag period span <super.cfg
  if [ "$tag" != "$boot" ];then flag=0;fi
 fi
 periodValue "$period" || flag=0
}
upt(){ read -r t rest </proc/uptime;now=${t%%.*}; }
eligible(){
 # Keep Binder output on a pipe, checking both the command and the reader.
 (set -o pipefail; cmd deviceidle whitelist </dev/null 2>&1 | cat >super.allow) || return 1
 # An empty user whitelist is valid. Check the command and output format.
 grep -q '^system,' super.allow || return 1
 (set -o pipefail; cmd package list packages -3 -U --user 0 </dev/null 2>&1 | cat >super.apps) || return 1
 (set -o pipefail; cmd package list packages -s -U --user 0 </dev/null 2>&1 | cat >super.os) || return 1
 grep -q '^package:.* uid:' super.os && grep -q '^package:.* uid:' super.apps || return 1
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
 eligible || { reason packages;return 1; }
 mediaExemptions || { reason media;return 1; }
 snapshot || { reason snapshot;return 1; }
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
 rm -f super.shell14 super.watcher super.v122 super.v121 super.v191 super.audio super.location super.media super.frozen-uids super.pid super.events super.control super.apps super.allow super.os super.uids super.states super.rules
}
case "$1" in
 native-index)
  eligible && snapshot || exit 76
  exit 0;;
 native-freeze)
  config
  [ "$method" = 1 ] && [ "$flag" != 0 ] && [ ! -e disable ] || exit 0
  end=$2
  candidates=" $(tr '\n' ' ' <super.uids)"
  # The native pass already checked audio, location and the live whitelist.
  media=" "
  freezeCached "$(cat super.pending)" || exit 76
  exit 0;;
 native-thaw)
  if [ "$2" = 0 ];then thaw "";else thaw "$2";fi
  exit $?;;
esac
if [ "$1" = run ];then
 trap finish EXIT
 trap 'exit 0' TERM INT
 echo $$ >super.pid
 touch super.v191 super.v121 super.v122 super.shell14
 clearRules || exit 76
 rm -f super.control super.events
 "$bb" mkfifo super.control super.events || exit 76
 exec 5<>super.control 6<>super.events
 (read -r quit <&5;echo q) | "$bb" sh -c 'echo $$ >super.watcher;exec cmd activity watch-uids' 2>&1 | "$bb" cat >&6 &
 watch=$!
 read -t 4 -r first <&6 || { reason watch-start;exit 76; }
 case "$first" in *"Watching uid states"*) ;;*)reason watch-start;exit 76;;esac
 read -r watcher <super.watcher || { reason watch-start;exit 76; }
 phase=start;last=;end=0
 config
 while [ -d /data/user/0/io.github.xyzhuang.ecocore ];do
  config
  [ "$method" != 1 ] || exit 42
  [ "$flag" != 0 ] || break
  kill -0 "$watch" "$watcher" 2>/dev/null || { reason watch;exit 76; }
  upt
  if [ "$last" != "$period/$span/$method" ] || [ -e super.reload ];then
   rm -f super.reload
   clearRules || exit 76
   phase=start;last="$period/$span/$method"
  fi
  if [ "$flag" = 3 ];then side=1;checkAt=0
  elif [ "$now" -ge "${checkAt:-0}" ];then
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
    phase=open;end=$((now+span));echo "$boot/$flag/$period/$span/$method $now $end" >super.deadline;echo "open $end 0" >super.status
   else
    phase=hold;end=$((now+cycleSeconds-span))
    echo "$boot/$flag/$period/$span/$method $end $((end+span))" >super.deadline
    hold || exit 76
   fi
  fi
  tick=2
  if [ "$phase" != sleep ] && [ "$((end-now))" -le 1 ];then tick=1;fi
  if read -t "$tick" -r uid action st other <&6 && [ "$phase" = hold ];then
   case "$uid" in ''|*[!0-9]*)continue;;esac
   case "$candidates" in *" $uid "*) ;;*)continue;;esac
   case "$action" in procstate|gone|active) ;;*)continue;;esac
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
 # The parent owns super.lock. Keep the deadline across a transient
 # failure so restarting never moves the release window further away.
 retries=0
 while :;do
  config
  [ "$flag" != 0 ] && [ ! -e disable ] || exit 0
  upt;started=$now
  if [ "$method" = 1 ];then
   clearRules || exit 76
   "$PWD/eco-monitor" freeze
  else
   sh /data/adb/ecocore-apk/super.sh run
  fi
  result=$?
  clearRules || { reason cleanup;echo 'error 0 0' >super.status;exit 76; }
  [ "$result" != 42 ] || continue
  if [ "$result" != 0 ] && [ "$method" = 1 ];then reason native-freeze;fi
  [ "$result" != 0 ] || exit 0
  config
  [ "$flag" != 0 ] && [ ! -e disable ] && [ -d /data/user/0/io.github.xyzhuang.ecocore ] || exit 0
  upt
  if [ "$((now-started))" -gt 180 ];then retries=0;fi
  retries=$((retries+1))
  if [ "$retries" -gt 3 ];then echo 'error 0 0' >super.status;exit "$result";fi
  echo 'retry 0 0' >super.status
  sleep "$((retries*2))"
 done
fi
config
if [ "$1" = stop ];then set -- set 0 "$period" "$span";fi
if [ "$1" = revive ];then
 if [ "$flag" = 0 ] && ! alive;then clearRules || exit 76;fi
 if [ "$flag" != 0 ] && [ ! -e disable ] && ! alive;then
  nohup "$bb" setsid "$bb" flock -n super.lock sh /data/adb/ecocore-apk/super.sh supervise </dev/null >/dev/null 2>&1 &
 fi
 exit 0
fi
if [ "$1" = resume ];then
 [ "$flag" != 0 ] && [ ! -e disable ] && [ "$method" = 1 ] || exit 0
 if alive;then
  if [ "$(readlink "/proc/$pid/exe")" = "$PWD/eco-monitor" ];then exit 0;fi
  kill -TERM "$pid" || exit 76
  n=0
  while alive && [ "$n" -lt 40 ];do sleep .15;n=$((n+1));done
  if alive;then exit 76;fi
  n=0
  while ! "$bb" flock -n super.lock true && [ "$n" -lt 35 ];do sleep .1;n=$((n+1));done
 fi
 "$bb" flock -n super.lock true || exit 0
 echo 'start 0 0' >super.status
 nohup "$bb" setsid "$bb" flock -n super.lock sh /data/adb/ecocore-apk/super.sh supervise </dev/null >/dev/null 2>&1 &
 exit 0
fi
if [ "$1" = set ];then
 case "$2" in 0|1|2|3) ;;*)exit 72;;esac
 periodValue "$3" || exit 72
 case "$4" in ""|0*|*[!0-9]*|??????*)exit 72;;esac
 [ "$4" -lt "$cycleSeconds" ] || exit 77
 if [ -n "$5" ];then
  case "$5" in 0|1) ;;*)exit 72;;esac
  if alive && { [ ! -f super.v122 ] || { [ "$5" = 1 ] && [ ! -f super.shell14 ] && [ "$(readlink "/proc/$pid/exe")" != "$PWD/eco-monitor" ]; }; };then
   kill -TERM "$pid" || exit 76
   n=0
   while alive && [ "$n" -lt 30 ];do sleep .15;n=$((n+1));done
   if alive;then exit 76;fi
   n=0
   while ! "$bb" flock -n super.lock true && [ "$n" -lt 30 ];do sleep .1;n=$((n+1));done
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
  if [ "$flag" = 0 ];then if ! alive && "$bb" flock -n super.lock true;then break;fi
  elif alive && [ ! -e super.reload ] && grep -qE '^(hold|sleep|open) ' super.status;then break;fi
  sleep .15;n=$((n+1))
 done
 if [ "$flag" != 0 ] && ! alive && ! grep -q "^retry " super.status;then exit 76;fi
 if [ "$flag" = 0 ] && alive;then exit 76;fi
fi
phase=off;end=0;count=0
if alive;then read -r phase end count <super.status
elif [ "$flag" != 0 ] && grep -q '^retry ' super.status && ! "$bb" flock -n super.lock true;then phase=retry
else
 if "$bb" flock -n super.lock true;then
  clearRules || exit 76
  if [ "$flag" != 0 ];then phase=error;fi
 elif [ "$flag" != 0 ];then phase=start;fi
fi
upt
detail=unknown
if [ "$phase" = error ] && [ -s super.last-error ];then read -r errtime detail <super.last-error;fi
echo "$flag $period $span $phase $((end-now)) $count $method $detail"
