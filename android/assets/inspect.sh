#!/system/bin/sh
# Read KGSL rows in driver order. Never sort or deduplicate index-addressed data.
gpuTable(){
 local dir src units count
 dir=$1;units=1;count=0
 if [ -r "$dir/num_pwrlevels" ];then
  read -r count <"$dir/num_pwrlevels" || return 1
  case "$count" in ''|*[!0-9]*|0)return 1;;esac
 fi
 if [ -r "$dir/freq_table_mhz" ];then src=$dir/freq_table_mhz
 elif [ -r "$dir/gpu_available_frequencies" ] && [ "$count" -gt 0 ];then src=$dir/gpu_available_frequencies;units=1000000
 else return 1;fi
 awk -v units="$units" -v expected="$count" '
 {for(i=1;i<=NF;i++){
   if($i!~/^[0-9]+$/){bad=1;exit}
   f=int($i/units+0.5)
   if(f<10||f>9999||(n&&f>=last)||n>=64){bad=1;exit}
   out=out (n?" ":"") f;last=f;n++
 }}
 END{if(bad||n<2||(expected&&expected!=n))exit 1;print out}' "$src"
}
gpuIndex(){
 local n value
 n=0
 for value in $1;do
  if [ "$value" = "$2" ];then echo "$n";return 0;fi
  n=$((n+1))
 done
 return 1
}
gpuMHz(){
 local n value
 n=0
 for value in $1;do
  if [ "$n" = "$2" ];then echo "$value";return 0;fi
  n=$((n+1))
 done
 return 1
}
gpuNode(){
 local ix
 read -r ix <"$2" || return 1
 case "$ix" in ''|*[!0-9]*)return 1;;esac
 gpuMHz "$1" "$ix" >/dev/null || return 1
 echo "$ix"
}
gpuClosest(){
 echo "$1" | awk -v t="$2" -v top="$3" -v bottom="$4" '{
  for(i=top+1;i<=NF&&i<=bottom+1;i++){
   d=$i-t;if(d<0)d=-d
   if(!v||d<=best){v=$i;best=d}
  }
 }END{if(!v)exit 1;print v}'
}

# Inspection only. Do not source worker scripts or report app / device identifiers.
export PATH=/system/bin:/system/xbin
cd /data/adb/ecocore-apk || exit 60
P=/data/adb/ecocore-power-v1
boot=$(cat /proc/sys/kernel/random/boot_id)
a=/sys/devices/system/cpu/cpufreq/policy0
b=/sys/devices/system/cpu/cpufreq/policy6
g=/sys/class/kgsl/kgsl-3d0
echo "$(getprop ro.product.model) · $(getprop ro.soc.model) · Android $(getprop ro.build.version.release)"
if [ -e disable ];then echo '总控已暂停，下列为系统当前读数';fi
if [ -r "$a/related_cpus" ] && [ -r "$b/related_cpus" ] &&
 [ "$(xargs <"$a/related_cpus")" = '0 1 2 3 4 5' ] && [ "$(xargs <"$b/related_cpus")" = '6 7' ] &&
 [ -r "$a/scaling_available_frequencies" ] && [ -r "$b/scaling_available_frequencies" ];then
 ca=$(cat "$a/scaling_max_freq" 2>/dev/null);cb=$(cat "$b/scaling_max_freq" 2>/dev/null)
 status='未接管'
 if [ -s "$P/applied" ] && read -r tag oa ob og ol od x y z low <"$P/applied" && [ "$tag" = "$boot" ] && [ "$x" -gt 0 ];then
  status='上限读数符合配置'
  if [ -e caps.off ];then status='手动限频已关'
  elif [ -e low.a ] || [ -e low.b ];then status=检测到息屏限制记录
  elif [ -e "$P/guard.pause" ];then status='当前暂停限制'
  elif [ -z "$ca" ] || [ -z "$cb" ];then status='读数不可用'
  elif [ "$ca" -gt "$x" ] || [ "$cb" -gt "$y" ];then status='读数超出目标，请复核';fi
 fi
 echo "CPU · $status ($ca / $cb kHz)"
else echo 'CPU · 缺少双簇频率接口或核心分组不匹配';fi
if grid=$(gpuTable "$g") && [ -r "$g/max_pwrlevel" ] && level=$(gpuNode "$grid" "$g/max_pwrlevel") && [ -r "$g/min_pwrlevel" ] && bottom=$(gpuNode "$grid" "$g/min_pwrlevel");then
 echo "GPU · 当前上限 $(gpuMHz "$grid" "$level") MHz，最低档 $(gpuMHz "$grid" "$bottom") MHz"
 echo "可用档位 (MHz) · $grid"
 if [ -s "$P/applied" ] && read -r stamp oa ob og ol od x y goal low <"$P/applied" && [ "$stamp" = "$boot" ] && [ "$goal" -gt 0 ];then
  if [ -e low.g ];then echo "GPU · 息屏策略有接管记录，日常目标 $goal MHz"
  elif [ "$(gpuMHz "$grid" "$level")" = "$goal" ];then echo "GPU · 与日常目标一致"
  else echo "GPU · 当前读数与日常目标 $goal MHz 不同";fi
 fi
 if [ ! -r "$g/default_pwrlevel" ];then echo "缺少起步档接口，仅调整上限";fi
else echo 'GPU · 无法确认频率与驱动编号的对应关系';fi
engine=未运行
for p in $(pidof AppOpt 2>/dev/null);do
 if [ "$(readlink /proc/$p/exe)" = "$PWD/AppOpt" ];then engine=引擎运行中;fi
done
echo "线程分配 · $engine"
ms=$(cat /proc/sys/walt/input_boost/input_boost_ms 2>/dev/null)
if [ -n "$ms" ];then
 hint=系统读数
 if [ -s input.orig ] && read -r tag orig last <input.orig && [ "$tag" = "$boot" ];then
  if [ "$ms" = "$last" ];then hint=与目标一致;else hint=已变化;fi
 fi
 echo "触摸提速 · $ms ms，$hint"
else echo '触摸提速 · 无可读接口';fi
r=0;c=0;u=0
if [ -s adaptive.cfg ];then read -r tag r c u <adaptive.cfg;if [ "$tag" != "$boot" ];then r=0;c=0;u=0;fi;fi
worker=未运行
if [ -s adaptive.pid ] && read -r pid <adaptive.pid && ps -p "$pid" -o ARGS 2>/dev/null | grep -Fq '/data/adb/ecocore-apk/adaptive.sh worker';then worker=运行中;fi
echo "屏幕监听 · $worker"
fps=$(dumpsys display 2>/dev/null | awk -F'peakRefreshRate=' '/mActiveSfDisplayMode=DisplayMode/ && NF>1{split($2,a,",");print int(a[1]+0.5);exit}')
if [ -n "$fps" ];then echo "显示模式 · $fps Hz（瞬时读数）";else echo '显示模式 · 无法读取';fi
if [ -e hz.warning ];then cat hz.warning;fi
if [ "$c$u" = 00 ];then echo '息屏限频 · 未启用'
elif [ -e low.a ] || [ -e low.b ] || [ -e low.g ];then echo '息屏限频 · 存在限制记录'
else echo '息屏限频 · 已配置，尚未确认当前生效';fi
echo "Doze · $(cmd deviceidle get deep 2>/dev/null || echo 无法读取)"
exit 0
