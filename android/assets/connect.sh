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
fresh=0
if [ ! -e "$R" ] && [ ! -e /data/adb/ecocore-power-v1/applied ] && [ ! -e "$M/exceptions.conf" ] && [ "$(getprop ro.product.model)" = AAP-AN00 ] && [ "$(getprop ro.soc.model)" = SM8850 ];then
 if mkdir "$R";then fresh=1;fi
fi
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
if [ ! -x eco-monitor ] || [ ! -e .native1153 ];then
 for f in eco-monitor adaptive.sh super.sh aod.sh;do
  "$B" unzip -p "$apk" "assets/$f" >"$f.1153" && [ -s "$f.1153" ] || exit 65
 done
 chmod 700 eco-monitor.1153
 [ "$(./eco-monitor.1153 version)" = eco-monitor-1153 ] || exit 65
 # Retire the previous AOD monitor so the new binary owns aod.native.lock.
 for old in $(ps -A -o PID,ARGS | awk '$2=="eco-monitor" && $3=="aod" {print $1}');do
  if [ "$(readlink /proc/$old/exe 2>/dev/null)" = "$R/eco-monitor" ];then kill -TERM "$old" 2>/dev/null || :;fi
 done
 # Retire the old display monitor; the worker restarts it with display.cfg below.
 for old in $(ps -A -o PID,ARGS | awk '$2 ~ /(^|\/)eco-monitor$/ && $3=="display" {print $1}');do
  if [ "$(readlink /proc/$old/exe 2>/dev/null)" = "$R/eco-monitor" ];then kill -TERM "$old" 2>/dev/null || :;fi
 done
 for f in eco-monitor adaptive.sh super.sh aod.sh;do mv "$f.1153" "$f";done
 # Retire only the legacy AOD worker in this installation.
 for old in $(ps -A -o PID,ARGS | awk '$2=="sh" && $3=="/data/adb/ecocore-apk/aod.sh" && $4=="worker" && NF==4 {print $1}');do
  if [ "$(readlink /proc/$old/cwd)" = "$R" ] && [ "$(tr '\000' ' ' </proc/$old/cmdline)" = "sh /data/adb/ecocore-apk/aod.sh worker " ];then
   kill -TERM "$old" 2>/dev/null || :
  fi
 done
 touch .native1153
 rm -f display.native
fi
if [ ! -e .control1140 ];then
 "$B" unzip -p "$apk" assets/super.sh >super.update && [ -s super.update ] &&
  mv super.update super.sh && touch .control1140 || exit 65
fi
if [ -f disable ];then
 if [ -e paused/done ];then echo off;else echo incomplete;fi
 exit 0
fi
if ! running "$R";then sh service.sh >/dev/null 2>&1;fi
running "$R" || exit 64
echo standalone
if [ "$fresh" = 0 ] && [ -s adaptive.cfg ] && [ ! -s display.native ];then
 sh adaptive.sh migrate >/dev/null 2>&1 || echo '动态调度未恢复，请检查动态页'
fi
if [ "$fresh" = 0 ] && [ -s super.cfg ] && [ -f super.method ] && [ "$(cat super.method)" = 1 ];then
 if ! ( sh super.sh resume ) 2>/dev/null;then
  echo '后台策略未恢复，请在后台页重试'
 fi
fi
if [ "$fresh" = 1 ];then
 export apk
 if ! ( "$B" unzip -p "$apk" assets/first-run.sh >first-run.sh && [ -s first-run.sh ] && sh first-run.sh ) 2>/dev/null;then
  echo '首次设置中断，请核对各页参数'
 fi
fi
