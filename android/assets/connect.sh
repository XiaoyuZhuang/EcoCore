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
mkdir -p "$R"
cd "$R"
# Presets are data only. No policy is activated by the first connection.
if [ ! -f .engine22 ] && [ ! -e disable ] && [ ! -s adaptive.cfg ] && [ ! -s /data/adb/ecocore-power-v1/applied ];then
 fresh=1
 touch thread.off
 echo '1996800 1977600 826 1' >caps.off
 echo 40 >touch.off
 echo '1 0 0' >refresh.off
 echo '0 1 1' >idle.off
 echo '1 20 normal' >sleep.off
 echo '0.2 0 60' >display.cfg
 echo '0.2 883200 1017600 342' >tuning
 echo '23:00 09:00 3' >aod.conf
 echo '0 3 50 1 85' >curve.cfg
 echo '0 0 3 30' >super.cfg
fi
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
if [ ! -x eco-monitor ] || [ ! -e .native203r4 ];then
 for f in eco-monitor adaptive.sh super.sh aod.sh;do
  "$B" unzip -p "$apk" "assets/$f" >"$f.203" && [ -s "$f.203" ] || exit 65
 done
 chmod 700 eco-monitor.203
 [ "$(./eco-monitor.203 version)" = eco-monitor-203 ] || exit 65
 # Retire the previous AOD monitor so the new binary owns aod.native.lock.
 for old in $(ps -A -o PID,ARGS | awk '$2=="eco-monitor" && $3=="aod" {print $1}');do
  if [ "$(readlink /proc/$old/exe 2>/dev/null)" = "$R/eco-monitor" ];then kill -TERM "$old" 2>/dev/null || :;fi
 done
 # Retire the old display monitor; the worker restarts it with display.cfg below.
 for old in $(ps -A -o PID,ARGS | awk '$2 ~ /(^|\/)eco-monitor$/ && $3=="display" {print $1}');do
  if [ "$(readlink /proc/$old/exe 2>/dev/null)" = "$R/eco-monitor" ];then kill -TERM "$old" 2>/dev/null || :;fi
 done
 for f in eco-monitor adaptive.sh super.sh aod.sh;do mv "$f.203" "$f" || exit 65;done
 # Retire only the legacy AOD worker in this installation.
 for old in $(ps -A -o PID,ARGS | awk '$2=="sh" && $3=="/data/adb/ecocore-apk/aod.sh" && $4=="worker" && NF==4 {print $1}');do
  if [ "$(readlink /proc/$old/cwd)" = "$R" ] && [ "$(tr '\000' ' ' </proc/$old/cmdline)" = "sh /data/adb/ecocore-apk/aod.sh worker " ];then
   kill -TERM "$old" 2>/dev/null || :
  fi
 done
 touch .native203r4
 rm -f display.native
fi
if [ ! -e .control1140 ];then
 "$B" unzip -p "$apk" assets/super.sh >super.update && [ -s super.update ] &&
  mv super.update super.sh && touch .control1140 || exit 65
fi
if [ ! -e .features203 ];then
 for f in adaptive.sh engine/sync-apps.sh engine/service.sh;do
  dest=${f##*/}
  "$B" unzip -p "$apk" "assets/$f" >"$dest.new" && [ -s "$dest.new" ] || exit 65
  chmod 700 "$dest.new";mv "$dest.new" "$dest"
 done
 if [ ! -f .features202 ] && [ ! -e hz.owned ] && [ -s hz.state ] && [ -s adaptive.cfg ] && [ "$(cut -d' ' -f1 adaptive.cfg)" = "$(cat /proc/sys/kernel/random/boot_id)" ] && dumpsys SurfaceFlinger 2>/dev/null | grep -Eq 'debugDisplayModeSetByBackdoor=(1|true)';then
  cat /proc/sys/kernel/random/boot_id >hz.owned
  if [ "$(cut -d' ' -f2 adaptive.cfg)" = 0 ];then sh adaptive.sh native-hz 0 || echo "刷新率未释放，请重启手机" >hz.warning;fi
 fi
 touch .features203
fi
if [ -f disable ];then
 if [ -e paused/done ];then echo off;else echo incomplete;fi
 exit 0
fi
if [ ! -f thread.off ];then
if ! running "$R";then sh service.sh >/dev/null 2>&1;fi
running "$R" || { touch thread.off;echo "线程服务未启动，已保持关闭" >thread.warning; }
fi
echo standalone
if [ -f thread.warning ];then cat thread.warning;rm -f thread.warning;fi
if [ -e hz.warning ];then cat hz.warning;fi
if [ "$fresh" = 0 ] && [ -s adaptive.cfg ] && [ ! -s display.native ];then
 sh adaptive.sh migrate >/dev/null 2>&1 || echo '动态调度未恢复，请检查屏幕页'
fi
if [ "$fresh" = 0 ] && [ -s super.cfg ] && [ -f super.method ] && [ "$(cat super.method)" = 1 ];then
 if ! ( sh super.sh resume ) 2>/dev/null;then
  echo '后台策略未恢复，请在后台页重试'
 fi
fi
