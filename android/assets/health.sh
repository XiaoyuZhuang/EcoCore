#!/system/bin/sh
cd /data/adb/ecocore-apk || exit 60
umask 077
export PATH=/system/bin:/system/xbin
bb=/data/adb/ksu/bin/busybox
P=/data/adb/ecocore-power-v1
boot=$(cat /proc/sys/kernel/random/boot_id)
valid(){
 [ ! -e disable ] && [ -r "$apk" ] && [ -d /data/user/0/io.github.xyzhuang.ecocore ] &&
 { [ ! -d /data/adb/modules/AppOpt ] || [ -e /data/adb/modules/AppOpt/disable ] || [ -e /data/adb/modules/AppOpt/remove ]; }
}
valid || exit 0
[ "$1" = start ] || exit 66
export apk
# Serialize extraction only. The native worker takes its own close-on-exec lock.
if [ "$2" != locked ];then
 exec "$bb" flock -n health.setup sh "$PWD/health.sh" start locked "$3"
fi
if [ -s health.pid ];then
 read -r pid <health.pid
 case "$pid" in ''|*[!0-9]*) ;; *)
  if [ "$(readlink /proc/$pid/exe)" = "$PWD/eco-health" ] && [ "$(cat health.apk)" = "$apk" ];then exit 0;fi
 esac
fi
"$bb" unzip -p "$apk" assets/eco-health >eco-health.new && [ -s eco-health.new ] && chmod 700 eco-health.new || exit 65
for f in doze.sh super.sh brightness.sh master.sh;do
 "$bb" unzip -p "$apk" assets/$f > "$f.health" && [ -s "$f.health" ] && mv "$f.health" "$f" || exit 65
done
for f in guard.sh power.sh;do
 "$bb" unzip -p "$apk" assets/$f > health.$f || exit 65
done
awk '/^#__ECO_GUARD__/{while ((getline s < "health.guard.sh")>0) print s;next}{print}' health.power.sh >health.power.next && mv health.power.next health.power || exit 65
if [ ! -e health.v29 ] && valid && [ ! -e "$P/changing" ];then
 if [ -s "$P/guard.pid" ] && ! grep -q 'stateChange active' "$P/guard.sh";then
  read -r gp <"$P/guard.pid"
  case "$gp" in ''|*[!0-9]*) ;; *)
   if [ "$(tr "\000" " " <"/proc/$gp/cmdline" 2>/dev/null)" = "/system/bin/sh $P/guard.sh " ];then
    kill -TERM "$gp"
   fi;;
  esac
 fi
 if [ -s "$P/pressure.pid" ];then
  read -r pp <"$P/pressure.pid"
  case "$pp" in ''|*[!0-9]*) ;; *)
   if [ "$(readlink /proc/$pp/exe)" = "$P/eco-pressure" ];then
    echo upgrading >"$P/guard.pause"
    kill -TERM "$pp"
    sleep 1
   fi;;
  esac
 fi
 touch health.v29
fi
if [ -s health.pid ];then
 read -r pid <health.pid
 case "$pid" in ''|*[!0-9]*) ;; *)
  if [ "$(tr "\000" " " <"/proc/$pid/cmdline" 2>/dev/null)" = "sh $PWD/health.sh watch " ] ||
     [ "$(readlink /proc/$pid/exe)" = "$PWD/eco-health" ];then
   kill -TERM "$pid" 2>/dev/null
  fi;;
 esac
fi
n=0
until "$bb" flock -n health.lock true;do
 n=$((n+1))
 if [ "$n" -eq 20 ] && [ "$3" != retry ];then
  nohup "$bb" setsid "$bb" flock health.setup sh "$PWD/health.sh" start locked retry </dev/null >/dev/null 2>&1 3>&- &
  exit 0
 fi
 [ "$n" -lt 360 ] || exit 81
 sleep .1
done
mv eco-health.new eco-health || exit 65
echo "$apk" >health.apk
nohup "$bb" setsid "$PWD/eco-health" </dev/null >/dev/null 2>&1 3>&- &
sleep .25
"$bb" flock -n health.lock true && exit 81
exit 0
