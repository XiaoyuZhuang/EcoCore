#!/system/bin/sh
export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
key=aod_display_mode

get_value(){
 settings --user 0 get secure "$key" </dev/null
}
set_value(){
 settings --user 0 put secure "$key" "$1" </dev/null || return 1
 [ "$(get_value)" = "$1" ]
}
period(){
 case "$(date +%H)" in
  23|0[0-8]) echo night;;
  09|1[0-9]|2[0-2]) echo day;;
  *) return 1;;
 esac
}
apply_period(){
 [ -f aod.enabled ] && [ ! -e disable ] || return 0
 current=$(period) || return 1
 last=
 if [ -f aod.period ];then read -r last <aod.period;fi
 [ "$current" != "$last" ] || return 0
 if [ "$current" = night ];then value=0;else value=1;fi
 if [ "$(get_value)" != "$value" ];then set_value "$value" || return 1;fi
 echo "$current" >aod.period
}
start(){
 [ -f aod.enabled ] && [ ! -e disable ] || return 0
 nohup "$bb" setsid "$bb" flock -n aod.worker.lock sh /data/adb/ecocore-apk/aod.sh worker </dev/null >/dev/null 2>&1 &
}
if [ "$1" = worker ];then
 while [ -f aod.enabled ] && [ ! -e disable ] && [ -d /data/user/0/io.github.xyzhuang.ecocore ];do
  "$bb" flock -x aod.lock sh /data/adb/ecocore-apk/aod.sh tick
  sleep 20
 done
 exit 0
fi
if [ "$1" != tick ] && [ "${2:-}" != locked ];then
 "$bb" flock -x aod.lock sh /data/adb/ecocore-apk/aod.sh "$1" locked || exit $?
 case "$1" in read|resume|on|restore)start;;esac
 exit 0
fi
case "$1" in
 tick) apply_period || exit 73;exit 0;;
 read|resume)
  if [ -f aod.enabled ] && [ ! -e disable ];then
   apply_period || exit 73
  fi;;
 on)
  [ ! -e disable ] || exit 62
  rm -f aod.period
  touch aod.enabled || exit 73
  if ! apply_period;then rm -f aod.enabled;exit 73;fi
  ;;
 off)
  set_value 1 || exit 73
  rm -f aod.enabled aod.period || exit 73;;
 pause)
  if [ -f aod.enabled ];then
   set_value 1 || exit 73
   rm -f aod.period || exit 73
  fi;;
 restore)
  current=$(period) || exit 73
  set_value 1 || exit 73
  if [ -f aod.enabled ];then
   echo "$current" >aod.period || exit 73
  fi;;
 *) exit 66;;
esac
enabled=0
[ ! -f aod.enabled ] || enabled=1
echo "$enabled $(get_value) $(period)"

