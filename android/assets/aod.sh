#!/system/bin/sh
export PATH=/system/bin:/system/xbin
umask 077
cd /data/adb/ecocore-apk || exit 60
bb=/data/adb/ksu/bin/busybox

tmin(){
 h=${1%%:*}; m=${1##*:}; h=${h#0}; m=${m#0}
 echo $(( ${h:-0} * 60 + ${m:-0} ))
}
valid_time(){
 case "$1" in [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) return 0;; esac
 return 1
}
# aod.conf: "START END MASK"; mask bit0 = aod_display_mode, bit1 = aod_switch.
# Missing or invalid file uses the built-in default 23:00-09:00 with display mode only.
load_conf(){
 start=23:00; end=09:00; mask=1
 if [ -f aod.conf ];then
  read -r a b c <aod.conf 2>/dev/null
  if valid_time "${a:-}" && valid_time "${b:-}" && [ "$a" != "$b" ];then
   case "${c:-}" in 1|2|3) start=$a; end=$b; mask=$c;; esac
  fi
 fi
}
period(){
 n=$(tmin "$(date +%H:%M)"); s=$(tmin "$start"); e=$(tmin "$end")
 if [ "$s" -lt "$e" ];then
  if [ "$n" -ge "$s" ] && [ "$n" -lt "$e" ];then echo night;else echo day;fi
 else
  if [ "$n" -ge "$s" ] || [ "$n" -lt "$e" ];then echo night;else echo day;fi
 fi
}
get_val(){ settings --user 0 get secure "$1" </dev/null; }
put_val(){
 settings --user 0 put secure "$1" "$2" </dev/null || return 1
 [ "$(get_val "$1")" = "$2" ]
}
read_applied(){
 applied=0
 [ -f aod.applied ] && read -r applied <aod.applied 2>/dev/null
 case "$applied" in 0|1|2|3) ;; *) applied=0;; esac
}
# A pre-AOD2 install has no aod.applied. Its night state only ever zeroed
# aod_display_mode, so treat "night in progress without a config file" as bit0.
migrate(){
 [ -f aod.applied ] && return 0
 applied=0
 if [ ! -f aod.conf ] && [ -f aod.period ] && [ "$(cat aod.period 2>/dev/null)" = night ];then
  applied=1
 fi
 echo "$applied" >aod.applied || return 1
}
# Move the two settings from their current zeroed set to the target set.
# Journal each actual 1 -> 0 change. An already-off key belongs to the user.
reconcile(){
 migrate || return 1
 read_applied;want=$1
 for bit in 1 2;do
  key=aod_display_mode
  if [ "$bit" = 2 ];then key=aod_switch;fi
  if [ $((applied & bit)) -ne 0 ] && [ $((want & bit)) -eq 0 ];then
   current=$(get_val "$key") || return 1
   case "$current" in 0)put_val "$key" 1 || return 1;;1) :;;*)return 1;;esac
   applied=$((applied - bit))
   echo "$applied" >aod.next && mv aod.next aod.applied || return 1
  elif [ $((applied & bit)) -eq 0 ] && [ $((want & bit)) -ne 0 ];then
   current=$(get_val "$key") || return 1
   case "$current" in 0)continue;;1) :;;*)return 1;;esac
   applied=$((applied | bit))
   echo "$applied" >aod.next && mv aod.next aod.applied || return 1
   put_val "$key" 0 || return 1
  fi
 done
 return 0
}
apply_period(){
 [ -f aod.enabled ] && [ ! -e disable ] || return 0
 load_conf
 cur=$(period) || return 1
 last=
 [ -f aod.period ] && read -r last <aod.period 2>/dev/null
 [ "$cur" != "$last" ] || return 0
 if [ "$cur" = night ];then target=$mask;else target=0;fi
 reconcile "$target" || return 1
 echo "$cur" >aod.period
}
restore_all(){
 migrate || return 1
 read_applied; bits=$((applied | mask))
 if [ $((bits & 2)) -ne 0 ];then put_val aod_switch 1 || return 1;fi
 if [ $((bits & 1)) -ne 0 ];then put_val aod_display_mode 1 || return 1;fi
 echo 0 >aod.applied
}
start(){
 [ -f aod.enabled ] && [ ! -e disable ] || return 0
 nohup "$bb" setsid "$bb" flock -n aod.native.lock "$PWD/eco-monitor" aod </dev/null >/dev/null 2>&1 &
}
if [ "${1:-}" != "--locked" ] && [ "$1" != tick ];then
 "$bb" flock -x aod.lock sh /data/adb/ecocore-apk/aod.sh --locked "$@" || exit $?
 case "$1" in read|resume|on|restore|preset)start;;esac
 exit 0
fi
[ "$1" = "--locked" ] && shift
case "$1" in
 tick|native-tick) apply_period || exit 73;exit 0;;
 read|resume)
  if [ -f aod.enabled ] && [ ! -e disable ];then
   apply_period || exit 73
  elif [ ! -f aod.enabled ] && grep -qs "^[123]$" aod.applied;then
   reconcile 0 || exit 73
  fi;;
 on)
  [ ! -e disable ] || exit 62
  load_conf
  if [ ! -f aod.conf ];then printf '%s %s %s\n' "$start" "$end" "$mask" >aod.conf || exit 73;fi
  rm -f aod.period
  touch aod.enabled || exit 73
  if ! apply_period;then rm -f aod.enabled;reconcile 0 || exit 78;exit 73;fi
  ;;
 preset)
  [ ! -e disable ] || exit 62
  rm -f aod.conf aod.period
  load_conf
  printf '%s %s %s\n' "$start" "$end" "$mask" >aod.conf || exit 73
  touch aod.enabled || exit 73
  if ! apply_period;then rm -f aod.enabled;reconcile 0 || exit 78;exit 73;fi
  ;;
 off)
  load_conf
  rm -f aod.enabled || exit 73
  reconcile 0 || exit 73
  rm -f aod.enabled aod.period aod.applied || exit 73;;
 pause)
  if [ -f aod.enabled ] || grep -qs "^[123]" aod.applied;then
   load_conf
   reconcile 0 || exit 73
   rm -f aod.period || exit 73
  fi;;
 restore)
  load_conf
  restore_all || exit 73
  cur=$(period) || exit 73
  echo "$cur" >aod.period || exit 73;;
 save)
  nstart=${2:-}; nend=${3:-}; nmask=${4:-}
  valid_time "$nstart" || exit 66
  valid_time "$nend" || exit 66
  [ "$nstart" != "$nend" ] || exit 66
  case "$nmask" in 1|2|3) ;; *) exit 66;; esac
  printf '%s %s %s\n' "$nstart" "$nend" "$nmask" >aod.conf.tmp && mv aod.conf.tmp aod.conf || exit 73
  rm -f aod.period
  if [ -f aod.enabled ] && [ ! -e disable ];then apply_period || exit 73;fi
  ;;
 *) exit 66;;
esac
enabled=0
[ ! -f aod.enabled ] || enabled=1
load_conf
curp=$(period 2>/dev/null) || curp=day
echo "$enabled $curp $start $end $mask $(get_val aod_display_mode) $(get_val aod_switch)"
