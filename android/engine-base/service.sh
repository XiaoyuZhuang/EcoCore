#!/system/bin/sh
cd /data/adb/modules/AppOpt || exit 1
MODDIR=$PWD
umask 022
i=0
while [ "$(getprop sys.boot_completed)" != 1 ] && [ "$i" -lt 9 ]; do sleep 9; i=$((i+1)); done
touch .startup.lock || exit 1
(
/system/bin/flock -x 0 || exit 1
nohup sh "$MODDIR/watch.sh" </dev/null >/dev/null 2>&1 &
sh ./sync-apps.sh || { sleep 5; sh ./sync-apps.sh || echo "sync failed" > sync.error; }
instances() {
 for p in $(pidof AppOpt 2>/dev/null); do
  if [ "$(readlink /proc/$p/exe)" = "$MODDIR/AppOpt" ];then echo "$p";fi
 done
}
if [ -z "$(instances)" ];then
 nohup "$MODDIR/AppOpt" </dev/null >/dev/null 2>&1 &
 sleep 1
fi
set -- $(instances)
case $# in
 0) state=未运行;;
 1) state=单实例运行中;;
 *) state="异常：$# 个实例";;
esac
if [ "$1" ] && [ "$2" = "" ] && grep -q "^description=【$state】" module.prop;then exit 0;fi
if grep -v "^description=" module.prop > module.prop.tmp && echo "description=【$state】目录：$MODDIR/" >> module.prop.tmp; then
 chmod 644 module.prop.tmp && mv module.prop.tmp module.prop
fi
) <.startup.lock

