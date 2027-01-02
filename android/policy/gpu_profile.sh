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
