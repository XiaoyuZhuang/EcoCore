set -eu
export PATH=/system/bin:/system/xbin
[ "$(id -u)" = 0 ] || exit 60
M=/data/adb/modules/AppOpt
R=/data/adb/ecocore-apk
B=/data/adb/ksu/bin/busybox
[ -x "$B" ] || exit 61
running(){
 for p in $(pidof AppOpt 2>/dev/null); do
  if [ "$(readlink /proc/$p/exe 2>/dev/null)" = "$1/AppOpt" ]; then return 0;fi
 done
 return 1
}
if [ -d "$M" ] && [ ! -e "$M/disable" ] && [ ! -e "$M/remove" ];then exit 62;fi
if running "$M";then exit 62;fi
if [ -n "$(pidof AppOpt 2>/dev/null)" ] && ! running "$R"; then exit 62;fi
umask 077
mkdir -p "$R"
cd "$R"
if [ ! -e .engine22 ];then
 if [ ! -e exceptions.conf ] && [ -s "$M/exceptions.conf" ] && grep -qx 'version=v22-local' "$M/module.prop";then
  cp "$M/exceptions.conf" exceptions.conf
 fi
 for f in AppOpt sync-apps.sh watch.sh service.sh release-auto.sh system-policy.conf module.prop exceptions.conf; do
  if [ "$f" = exceptions.conf ] && [ -s "$f" ];then continue;fi
  "$B" unzip -p "$apk" "assets/engine/$f" > "$f.part"
  [ -s "$f.part" ] || exit 65
  chmod 700 "$f.part"
  mv "$f.part" "$f"
 done
 touch .engine22
fi
if [ -f disable ];then
 if [ -e paused/done ];then echo off;else echo incomplete;fi
 exit 0
fi
if ! running "$R";then sh service.sh >/dev/null 2>&1;fi
running "$R" || exit 64
echo standalone

