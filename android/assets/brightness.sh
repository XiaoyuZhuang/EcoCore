#!/system/bin/sh
# Settings are inert until the optional worker holds the lock. No settings writes.
umask 077
export PATH=/system/bin:/system/xbin
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox
running(){ ! "$bb" flock -n brightness.lock true; }
valid(){
 [ "$#" = 5 ] || return 1
 case "$1$2$4" in [01][012][01]) ;; *)return 1;;esac
 case "$3" in [1-9]|[1-5][0-9]|60) ;; *)return 1;;esac
 case "$5" in [1-9][0-9]|100) ;; *)return 1;;esac
}
write_config(){
 echo "$1 $2 $3 $4 $5" >curve.next && mv curve.next curve.cfg || exit 73
}
restore(){
 [ -e curve.owned ] || return 0
 [ -r "$apk" ] || return 1
 CLASSPATH="$apk" /system/bin/app_process /system/bin io.github.xyzhuang.ecocore.BrightnessWorker restore >/dev/null 2>&1
 [ ! -e curve.owned ]
}
if [ "$1" = curves ];then
 if [ ! -s curve.original.csv ];then
  CLASSPATH="$apk" /system/bin/app_process /system/bin io.github.xyzhuang.ecocore.BrightnessWorker export >/dev/null 2>&1 || exit 89
 fi
 cat curve.original.csv || exit 89
 echo CUSTOM
 if [ -s curve.user.csv ];then cat curve.user.csv || exit 89;fi
 exit 0
fi
if [ "$1" = worker ];then
 /system/bin/app_process /system/bin --nice-name=eco-brightness io.github.xyzhuang.ecocore.BrightnessWorker
 restore
 exit $?
fi
wait_stop(){
 n=0
 while running;do
  [ "$n" -lt 75 ] || exit 87
  sleep .1;n=$((n+1))
 done
 restore || exit 88
}
start(){
 [ ! -e disable ] && [ -r "$apk" ] || return 1
 if ! running;then
  rm -f curve.status
  export CLASSPATH="$apk"
  nohup "$bb" setsid "$bb" flock brightness.lock /system/bin/sh /data/adb/ecocore-apk/brightness.sh worker </dev/null >/dev/null 2>&1 &
  sleep .18
 fi
 n=0
 while [ "$n" -lt 85 ];do
  if running && [ -s curve.status ];then
   read -r a b c d e state <curve.status
   if [ "$a $b $c $d $e" = "$cfg" ] && [ "$state" != waiting ];then return 0;fi
  elif [ "$n" -ge 10 ] && ! running;then return 1
  fi
  sleep .08;n=$((n+1))
 done
 return 1
}
if [ "$1" = pause ];then
 [ -e disable ] || exit 87
 wait_stop
 exit 0
fi
en=0;mode=0;amount=20;release=1;threshold=85
# Never inherit an enabled switch from the obsolete local-only multiplier.
if [ ! -e curve.cfg ] && [ -s brightness.cfg ];then
 read -r a b c d e <brightness.cfg
 if valid 0 "$b" "$c" "$d" "$e";then write_config 0 "$b" "$c" "$d" "$e";fi
fi
if [ -s curve.cfg ];then
 read -r a b c d e <curve.cfg
 if valid "$a" "$b" "$c" "$d" "$e";then en=$a;mode=$b;amount=$c;release=$d;threshold=$e;fi
fi
case "$1" in
 set)
  shift
  [ ! -e disable ] || exit 62
  valid "$@" || exit 72
  en=$1;mode=$2;amount=$3;release=$4;threshold=$5
  write_config "$@"
  action=set;;
 revive)
  if [ "$en" = 1 ] && [ ! -e disable ] && ! running;then
   export CLASSPATH="$apk"
   nohup "$bb" setsid "$bb" flock -n brightness.lock /system/bin/sh /data/adb/ecocore-apk/brightness.sh worker </dev/null >/dev/null 2>&1 &
  fi
  exit 0;;
 read|resume) action=$1;;
 *)exit 66;;
esac
cfg="$en $mode $amount $release $threshold"
state=off
if [ "$en" = 0 ];then
 if [ "$action" != read ];then wait_stop;fi
 if [ -e curve.owned ];then state=pending;fi
elif [ "$action" = read ];then
 state=stopped
 if running && [ -s curve.status ];then
  read -r a b c d e state <curve.status
  if [ "$a $b $c $d $e" != "$cfg" ];then state=waiting;fi
 fi
elif ! start && ! { [ ! -e curve.owned ] && ! running && sleep .25 && start; };then
 write_config 0 "$mode" "$amount" "$release" "$threshold"
 wait_stop
 exit 87
fi
echo "$cfg $state"
