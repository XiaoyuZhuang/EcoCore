#!/system/bin/sh
# Invoked under the sync lock after AppOpt exits, before it reads the new rules.
set -u
B=/data/adb/ksu/bin/busybox
old=$1
new=$2
tmp=$3
[ -s "$old" ] || exit 0
# Match process names exactly. A removed main rule must never reset :push.
"$B" awk -F= '
 FILENAME==ARGV[1]{current[$1]=1;next}
 NF==2 && !($1 in current) {
   p=$1;sub(/[{].*/,"",p)
   if(p ~ /^[A-Za-z][A-Za-z0-9_.]*(:[A-Za-z0-9_.-]+)?$/ && !(p in current)) {
     if(index(";" targets[p] ";",";" $2 ";")==0)targets[p]=targets[p] $2 ";"
   }
 }
 END{for(p in targets)print p,targets[p]}' "$new" "$old" > "$tmp.drop" || exit 1
[ -s "$tmp.drop" ] || exit 0
ps -A -o PID,ARGS | "$B" awk 'FILENAME==ARGV[1]{mask[$1]=$2;next}
 $2 in mask && $1~/^[0-9]+$/{print $1,$2,mask[$2]}' "$tmp.drop" - > "$tmp.pids" || exit 1
# This device exposes the scheduling group independently under the cpu controller.
read_groups(){
 cg=;cp=
 while IFS=: read -r index ctrl group; do
  case ",$ctrl," in
   *,cpuset,*) cp=$group;;
   *,cpu,*) cg=$group;;
  esac
 done < "$1/cgroup"
}
read_mask(){
 allowed=
 while read -r key val; do
  if [ "$key" = Cpus_allowed_list: ]; then allowed=$val;break;fi
 done < "$1/status"
}
restore_thread(){
 local f=$1 tid=$2 dest active bits
 read_groups "$f" || return 1
 case "$cp" in
  /AppOpt/*)
   case "$cg" in
    /foreground|/background|/key-background|/system-background|/foreground_window|/vip|/game|/graphics|/camera-daemon|/boost|/top-app|/restricted) dest=$cg;;
    *) return 1;;
   esac
   [ -w "/dev/cpuset$dest/tasks" ] && [ -d "$f" ] || return 1
   echo "$tid" > "/dev/cpuset$dest/tasks" || return 1
   read_groups "$f" || return 1
   case "$cp" in /AppOpt/*) return 1;; esac;;
 esac
 # A task already returned to a native group can retain an old affinity.
 # Clear only an exact match for the removed rule, within the current cpuset.
 case "$cp" in /|/AppOpt*|"") return 0;; esac
 read_mask "$f" || return 1
 case ";$prior" in *";$allowed;"*) ;; *) return 0;; esac
 read -r active < "/dev/cpuset$cp/effective_cpus" || return 1
 [ "$active" != "$allowed" ] || return 0
 bits=$("$B" awk -v s="$active" 'BEGIN{
 if(s!~/^[0-7](-[0-7])?(,[0-7](-[0-7])?)*$/)exit 1
 n=split(s,a,",");for(i=1;i<=n;i++){m=split(a[i],b,"-");for(j=b[1];j<=b[m];j++)v+=2^j}
 printf "%x",v}') || return 1
 [ -d "$f" ] && [ "$(cat "$f/cpuset")" = "$cp" ] || return 1
 /system/bin/taskset -p "$bits" "$tid" >/dev/null || return 1
 read_mask "$f" && [ "$allowed" = "$active" ]
}
bad=0
while read -r pid name prior;do
 root=/proc/$pid
 [ -r "$root/cmdline" ] || continue
 [ "$(tr '\000' ' ' < "$root/cmdline" | cut -d' ' -f1)" = "$name" ] || continue
 uid=$("$B" awk '/^Uid:/{print $2%100000;exit}' "$root/status")
 if [ -z "$uid" ] || [ "$uid" -lt 10000 ] || [ "$uid" -ge 20000 ];then bad=1;continue;fi
 for f in "$root"/task/*;do
  [ -d "$f" ] || continue
  if ! restore_thread "$f" "${f##*/}" 2>/dev/null && [ -d "$f" ];then bad=1;fi
 done
done < "$tmp.pids"
exit "$bad"

