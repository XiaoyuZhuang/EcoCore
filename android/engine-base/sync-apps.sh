#!/system/bin/sh
set -eu
set -o pipefail
cd "$(dirname "$0")" || exit 1
umask 077
B=/data/adb/ksu/bin/busybox
if [ "${AO_LOCK:-}" != yes ]; then export AO_LOCK=yes; exec /data/adb/ksu/bin/busybox flock .sync.lock sh ./sync-apps.sh "$@"; fi
t=.build.$$
trap 'rm -f "$t".*' EXIT
if [ "${1:-}" = save ]; then cat > "$t".input; else cp exceptions.conf "$t".input; fi
if [ "${1:-}" = save ] && [ -n "${2:-}" ]; then
 current=$(sha256sum exceptions.conf)
 [ "${current%% *}" = "$2" ] || exit 42
fi
pm list packages -3 </dev/null 2>&1 | cat > "$t".pm
grep -q '^package:' "$t".pm || exit 2
pm list packages -s -U --user 0 </dev/null 2>&1 | cat > "$t".sys
grep -q "^package:" "$t".sys || exit 2
cmd package query-activities --components --user 0 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER </dev/null 2>&1 | cat > "$t".launch
grep -q / "$t".launch || exit 2
sed -n 's/^package://p' "$t".pm > "$t".all
# Only application UIDs. Match exact packages, never a shared UID or a prefix rule.
"$B" awk '
FILENAME==ARGV[1] {policy[$1]=$2;next}
FILENAME==ARGV[2] {split($0,a,"/"); launcher[a[1]]=1;next}
{
 p=$1;sub(/^package:/,"",p);uid=$2;sub(/^uid:/,"",uid)
 if(uid+0<10000 || uid+0>=20000)next
 if(p in policy){if(policy[p]=="limit")print p;next}
 if(p ~ /[.](launcher|systemui|phone|telecom|telecomui|incallui|emergency|cellbroadcastreceiver|keyguard|permissioncontroller|packageinstaller|gms|settings|controlcenter|devicefinder|devicemanager|findmydevice|secime|deskclock|clock|ouc|roaming|parentcontrol|phoneservice|stk|bluetooth|nfc|networkstack|providers|securitycenter|systemmanager)([.]|$)|inputmethod|input_|screenreader/)next
 if(p in launcher || p ~ /^com[.]hihonor[.](assistant|suggestion|brain|hnmagicportal|intelligentmessage|sceneservice|scenariomanager|collect|collectcenter|aimage[.]agent|quickengine|quickgame|smartiot|hnvideoplayer|geekcenter|koBackup|hncardcenter|hncloud|hnmusicplayer|wallpapereditor|contactscamcard|lens|screenrecorder|videoeditor|gameassistant|smartshot|hnoffice|magazine|hiboard|printassistant|pcassistant|search|mediamaterial|magicavatar|HnMultiScreenShot|android[.]instantshare)$/ || p ~ /^com[.]honor[.](reader|yoyoappsug|yoyocards|aimm)$/ || p ~ /^com[.]android[.](photopicker|contactspicker|wallpapercropper|wallpaper[.]livepicker|htmlviewer|dreams[.](phototable|basic))$/ || p=="com.microsoft.appmanager" || p=="com.baidu.swan")print p
}' system-policy.conf "$t".launch "$t".sys >> "$t".all
sort -u "$t".all > "$t".pkg
if [ "${1:-}" = list ]; then
 cut -d' ' -f1 "$t".sys
 echo @@ECO@@
 cat "$t".pm
 echo @@ECO@@
 cat "$t".pkg
 exit 0
fi
"$B" awk '
function fail(){print "Bad rule at line " FNR > "/dev/stderr"; exit 3}
FILENAME==ARGV[1] {
 sub(/\r$/,""); gsub(/^[ \t]+|[ \t]+$/,"")
 if(!length($0) || /^#/)next
 if(split($0,a,"=")!=2)fail()
 k=a[1]; v=a[2]; sub(/[ \t]+$/,"",k); sub(/^[ \t]+/,"",v)
 if(k !~ /^[A-Za-z][A-Za-z0-9_.]*(:[A-Za-z0-9_.-]+)?([{][^{}]+[}])?$/ || seen[k]++)fail()
 if(v=="auto" && k ~ /^[A-Za-z][A-Za-z0-9_.]*$/) next
 if(v !~ /^[0-7](-[0-7])?(,[0-7](-[0-7])?)*$/)fail()
 n=split(v,c,",");for(i=1;i<=n;i++)if(split(c[i],r,"-")==2 && r[1]>r[2])fail()
 if(k=="com.hihonor.assistant") assistant=v
 print k "=" v
 next
}
$0 ~ /^[A-Za-z][A-Za-z0-9_.]*$/ && !($0 in seen){print $0 "=0-5"; if($0=="com.hihonor.assistant") assistant="0-5"}
END {
 if(assistant!=""){
  split("com.hihonor.assistant:cardmgr com.hihonor.assistant:service",child," ")
  for(i=1;i<=2;i++)if(!(child[i] in seen))print child[i] "=" assistant
 }
}
' "$t".input "$t".pkg > "$t".out
test -s "$t".out
if [ "${1:-}" = save ]; then
 cp exceptions.conf "$t".prev
 mv "$t".prev exceptions.previous
fi
changed=0
if ! cmp -s "$t".out applist.conf; then
 changed=1
 if [ -f applist.conf ]; then cp applist.conf "$t".old; fi 
 cat "$t".out > applist.conf || { cat "$t".old > applist.conf; exit 4; }
fi
if [ "${1:-}" = save ]; then
 if ! chmod 644 "$t".input || ! mv "$t".input exceptions.conf; then
  if [ "$changed" = 1 ] && [ -f "$t".old ]; then cat "$t".old > applist.conf; fi
  exit 4
 fi
fi
# Reload only the installed module. Never signal an app or a test instance.
instances() {
 for p in $(pidof AppOpt 2>/dev/null); do
  [ "$(readlink /proc/$p/exe 2>/dev/null)" = "$PWD/AppOpt" ] || continue
  [ "$(readlink /proc/$p/cwd 2>/dev/null)" = "$PWD" ] || continue
  echo "$p"
 done
}
release_status=0
reload_engine() {
 local ids i p
 ids=$(instances)
 if [ "$changed" = 1 ]; then
  for p in $ids;do
   [ "$(readlink /proc/$p/exe 2>/dev/null)" = "$PWD/AppOpt" ] && kill -TERM "$p" 2>/dev/null || :
  done
  i=0
  while [ -n "$(instances)" ]; do
   i=$((i+1)); [ "$i" -lt 20 ] || return 1
   sleep .1
  done
  if [ -s "$t".old ];then
   /system/bin/sh ./release-auto.sh "$t".old "$t".out "$t" || release_status=1
  fi
 fi
 if [ -z "$(instances)" ];then
  (exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-; exec nohup "$PWD/AppOpt") </dev/null >/dev/null 2>&1 &
  sleep 1
 fi
 ids=$(instances)
 case "$ids" in ""|*[!0-9]*) return 1;; esac
 return 0
}
if [ "$PWD" = /data/adb/modules/AppOpt ] && [ ! -e disable ] && [ ! -e remove ];then
 if [ "${1:-}" = save ] || [ "$changed" = 1 ]; then
  if ! reload_engine;then
   echo "reload failed" > sync.error
   echo "Configuration saved but reload failed" >&2
   exit 43
  fi
 fi
fi
if [ "${1:-}" = save ]; then
 sha256sum exceptions.conf
 if [ "$release_status" != 0 ];then echo ECO_RELEASE_PARTIAL;fi
fi

