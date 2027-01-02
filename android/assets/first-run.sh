#!/system/bin/sh
# Explicit, confirmed preset restore only.
set -eu
cd /data/adb/ecocore-apk
[ ! -e disable ] && [ ! -e remove ] || exit 62
if [ "${1:-}" = restore ];then
 actual=$(sha256sum exceptions.conf)
 [ "${actual%% *}" = "$2" ] || exit 42
else
 exit 66
fi
[ "$(getprop ro.product.model)" = AAP-AN00 ] && [ "$(getprop ro.soc.model)" = SM8850 ] || exit 70
bb=/data/adb/ksu/bin/busybox
for f in brightness.sh power.sh guard.sh adaptive.sh super.sh aod.sh doze.sh;do
 "$bb" unzip -p "$apk" "assets/$f" >"$f.part" && [ -s "$f.part" ] && mv "$f.part" "$f" || exit 1
done
awk '/^#__ECO_GUARD__/{while ((getline s < "guard.sh")>0) print s;next}{print}' power.sh >masterpower.sh
# Each call uses the same validation, state capture and restore path as the UI.
failed=
trySetting(){
 name=$1;shift
 if sh "$@" >/dev/null 2>&1;then
  case "$name" in 触摸提速)rm -f touch.off;;深度待机)rm -f sleep.off;;息屏CPU|息屏GPU)rm -f idle.off;;esac
 else failed="$failed $name";fi
}
if sh masterpower.sh apply 1996800 1977600 826 1 3 883200 500 1 >/dev/null 2>&1;then
 if [ "${1:-}" = restore ];then
  rm -f caps.off
  preset=".preset.$$"
  trap 'rm -f "$preset"' EXIT
  if "$bb" unzip -p "$apk" assets/engine/exceptions.conf >"$preset" && [ -s "$preset" ];then
   if ! cmp -s "$preset" exceptions.conf;then
    if result=$(sh sync-apps.sh save "$2" <"$preset");then
     case "$result" in *ECO_RELEASE_PARTIAL*)failed="$failed 线程交还";;esac
    else failed="$failed 线程例外";fi
   fi
  else failed="$failed 线程预设";fi
 fi
 echo ECO_SCREEN_PRESET
 trySetting RGB同步调光 brightness.sh set 1 3 50 1 85
 trySetting 刷新率档位 adaptive.sh display 0.2 0 60
 trySetting 动态刷新率 adaptive.sh rr 0
 echo "1 0 0" >refresh.off
 trySetting 息屏档位 adaptive.sh tune 883200 1017600 342
 if [ -s tuning ];then
  trySetting 息屏CPU adaptive.sh cpu 1
  trySetting 息屏GPU adaptive.sh gpu 1
 fi
 trySetting 触摸提速 adaptive.sh input 40
 trySetting 息屏显示 aod.sh preset
 trySetting 深度待机 doze.sh set 2 20
 trySetting 后台冻结 super.sh set 3 3 30 1
else
 failed="限频或设备适配，已跳过后续设置"
fi
if [ -n "$failed" ];then echo "预设未完全生效，请核对 $failed";fi
