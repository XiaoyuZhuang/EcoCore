from pathlib import Path
import tempfile,subprocess,os,shutil
B=os.environ.get('ECOCORE_BASH') or (r'C:\Program Files\Git\bin\bash.exe' if os.name=='nt' else shutil.which('bash'))
def run(arg,expected=0):
 r=subprocess.run([B,*arg.split()],cwd=d,capture_output=True,text=True,encoding='utf8')
 assert r.returncode==expected,(arg,r.returncode,r.stdout,r.stderr)
 return r.stdout.strip()
def output(name,data):
 (d/name).write_text(data,encoding='utf8',newline='\n')
def read(name):
 return (d/name).read_text('utf8').strip()
with tempfile.TemporaryDirectory(dir='.') as tmp:
 d=Path(tmp).resolve()
 for p in [*Path('assets').glob('*.sh'),*Path('assets/engine').glob('*.sh')]:
  run('-n '+p.resolve().as_posix())
 print('shell syntax PASS')
 def mock(name):
  s=Path('assets/'+name+'.sh').read_text('utf8').replace('export PATH=/system/bin:/system/xbin','export PATH=/usr/bin:/bin').replace('/data/adb/ecocore-apk','"$ROOT"').replace('/data/adb/ecocore-power-v1','"$ROOT/power"').replace('/data/adb/modules/AppOpt','"$ROOT/module"').replace('/data/adb/ksu/bin/busybox','"$ROOT/bb"').replace('$(cat /proc/sys/kernel/random/boot_id)','TESTBOOT').replace('$(id -u)','0')
  return 'ROOT=$PWD; apk=mock; pidof(){ return 1; }\n'+s
 output('bb','#!/bin/bash\nif [ "$1" = flock ];then exit 0;fi\necho placeholder\n')
 (d/'bb').chmod(0o755)
 output('connect',mock('connect').replace('[ ! -x eco-monitor ]','[ ! -f eco-monitor ]'))
 for f in ['.engine22','.native203r4','eco-monitor','.control1140','.features203','master.allow']: output(f,'')
 output('init',read('connect').replace('if [ ! -f .engine22 ]','if [ -f .engine22 ]')+'\n')
 output('master',mock('master').replace('$(cat /sys/devices/system/cpu/online)','0-3'))
 for n in ['aod','adaptive','super','doze','service','brightness','masterpower']:
  output(n+'.sh','echo '+n+' >> unexpected; exit 70\n')
 assert run('init')=='standalone'
 flags=['thread.off','caps.off','refresh.off','touch.off','idle.off','sleep.off']
 saved={k:read(k) for k in flags}
 assert saved['caps.off']=='1996800 1977600 826 1' and saved['idle.off']=='0 1 1'
 for i in range(3):
  assert run('connect')=='standalone'
  assert run('master off')=='off'
  assert run('connect')=='off'
  assert run('master off')=='off'
  assert run('master on')=='on'
  assert saved=={k:read(k) for k in flags}
 assert not (d/'unexpected').exists()
 print('first-run seed + 3 pause/retry/resume cycles PASS')
 run('master feature thread 1',70)
 run('master feature touch 1',70)
 run('master feature caps 1',70)
 assert saved=={k:read(k) for k in flags}
 assert run('master off')=='off'
 assert run('master on')=='on'
 assert read('unexpected')=='masterpower'
 print('unsupported CPU, thread, touch then shutdown PASS')
 aod=mock('aod').split('apply_period(){')[0]
 output('checkaod',aod+'''
get_val(){ cat "$1"; }
put_val(){ echo "$2" >"$1"; }
echo 0 >aod_switch;echo 1 >aod_display_mode
reconcile 3 || exit 81
[ "$(cat aod.applied)" = 1 ] && [ "$(cat aod_display_mode)" = 0 ] || exit 82
reconcile 0 || exit 83
[ "$(cat aod_switch)" = 0 ] && [ "$(cat aod_display_mode)" = 1 ] || exit 84
echo null >aod_switch
if reconcile 3;then exit 85;fi
reconcile 0 || exit 86
[ "$(cat aod_switch)" = null ] && [ "$(cat aod_display_mode)" = 1 ] || exit 87
''')
 run('checkaod')
 print('AOD original zero + partial write recovery PASS')
 # Simulated policies only. Never write to device nodes in these tests.
 for leaf in ('cpu/policy0','cpu/policy6','gpu'):
  (d/leaf).mkdir(parents=True)
 for n,cores,bins,base in [(0,'0 1 2 3 4 5','900000 1400000 1900000 2100000 3000000','3000000'),(6,'6 7','1100000 1600000 2000000 3200000','3200000')]:
  for key,val in [('related_cpus',cores),('scaling_available_frequencies',bins),('scaling_max_freq',base)]:
   output('cpu/policy%d/%s'%(n,key),val+'\n')
 def fake(s):
  return s.replace('/sys/devices/system/cpu/cpufreq','$ROOT/cpu').replace('/sys/class/kgsl/kgsl-3d0','$ROOT/gpu')
 s=fake(mock('power')).replace('guardStart(){','guardStart(){ return 0;\n').replace('sleep .','sleep 0.')
 output('policy',s)
 assert run('policy probe')=='0'
 a='cpu/policy0/scaling_max_freq'
 b='cpu/policy6/scaling_max_freq'
 assert run('policy preset 1996800 1977600 826 1').splitlines()[0].startswith('1900000 2000000 0 0 ')
 assert (read(a),read(b))==('1900000','2000000')
 run('policy reset')
 assert (read(a),read(b))==('3000000','3200000')
 run('policy apply 1900000 2000000 826 1',98)
 assert (read(a),read(b))==('3000000','3200000')
 output('cpu/policy6/related_cpus','4 5 6 7\n')
 run('policy probe',96)
 output('cpu/policy6/related_cpus','6 7\n')
 output('cpu/policy6/scaling_available_frequencies','3200000 1600000\n')
 run('policy probe',97)
 output('cpu/policy6/scaling_available_frequencies','1100000 1600000 2000000 3200000\n')
 for f,v in [('freq_table_mhz','1200 1050 967 902 826 726 646 578 539 500 461 422 382 342 282 222 191 160 '),('max_pwrlevel','0'),('min_pwrlevel','13'),('default_pwrlevel','15'),('max_clock_mhz','1200'),('min_clock_mhz','342')]:output('gpu/'+f,v+'\n')
 assert run('policy probe')=='1'
 run('policy preset 1996800 1977600 826 1')
 assert read('gpu/max_pwrlevel')=='4' and read('gpu/min_pwrlevel')=='17'
 run('policy reset')
 assert read('gpu/max_pwrlevel')=='0' and read('gpu/min_pwrlevel')=='13'
 print('unsupported layout + invalid bins + CPU-only + matching GPU restore PASS')
 output('bins',fake(mock('adaptive')).split('resilient_caps(){')[0]+'\ncap0=883200;cap6=1017600;matchBins || exit 1;echo "$cap0 $cap6"\n')
 assert run('bins')=='900000 1100000'
 print('idle CPU nearest supported bins PASS')
 # Other KGSL grids must use their own indices including in the screen-off worker.
 output('gpu/freq_table_mhz','1100 950 805 621 477 321 192\n')
 output('gpu/num_pwrlevels','7\n')
 output('gpu/min_pwrlevel','5\n')
 output('gpu/default_pwrlevel','5\n')
 assert run('policy probe')=='1'
 out=run('policy preset 1996800 1977600 826 1')
 assert out.splitlines()[0].startswith('1900000 2000000 805 1 '),out
 assert read('gpu/max_pwrlevel')=='2' and read('gpu/min_pwrlevel')=='6'
 run('policy apply 1900000 2000000 621 105')
 assert read('gpu/max_pwrlevel')=='3' and read('gpu/min_pwrlevel')=='5'
 run('policy apply 1900000 2000000 192 105',101)
 run('policy apply 1900000 2000000 826 105',72)
 assert read('gpu/max_pwrlevel')=='3' and read('gpu/min_pwrlevel')=='5'
 output('testidle',fake(mock('adaptive')).split('resilient_caps(){')[0]+'''
 idleMHz=342;policy || exit 80;idleMHz=$(idleOptions) || exit 81
 [ "$idleMHz" = 321 ] || exit 82
 caps 0 1 || exit 83
 [ "$(cat "$G")" = 5 ] || exit 84
 caps 0 0 || exit 85
 [ "$(cat "$G")" = 3 ] || exit 86
 ''')
 run('testidle')
 output('isolated',fake(mock('adaptive')).split('resilient_caps(){')[0]+"""
 idleMHz=321;cap0=1324800;cap6=1497600
 realA=$A;A=missing
 caps 1 1 && exit 44
 [ -s cpu.warning ] && [ "$(cat "$G")" = 5 ] && [ "$(cat "$B")" = 2000000 ] || exit 45
 A=$realA
 caps 0 0 || exit 46
 realG=$G;G=missing
 caps 1 1 && exit 47
 [ -s gpu.warning ] && [ "$(cat "$A")" = 1324800 ] || exit 48
 echo 1400000 >"$A";G=$realG
 caps 0 0 || exit 49
 [ "$(cat "$A")" = 1400000 ] && [ "$(cat "$B")" = 2000000 ] || exit 50
 echo 1900000 >"$A"
 """)
 run('isolated')
 print('CPU/GPU isolated failures + external change PASS')
 run('policy reset')
 assert read('gpu/max_pwrlevel')=='0' and read('gpu/min_pwrlevel')=='5'
 for grid in ('1100 950 950 621 477 321 192','192 321 477 621 805 950 1100','1100 805 477','1100 950 NA 621 477 321 192'):
  output('gpu/freq_table_mhz',grid+'\n')
  assert run('policy probe')=='0'
 (d/'gpu/freq_table_mhz').unlink()
 output('gpu/gpu_available_frequencies','1100000000 950000000 805000000 621000000 477000000 321000000 192000000\n')
 assert run('policy probe')=='1'
 (d/'gpu/default_pwrlevel').unlink()
 assert run('policy preset 1996800 1977600 826 1').splitlines()[0].startswith('1900000 2000000 805 0 ')
 run('policy reset')
 assert read('gpu/max_pwrlevel')=='0'
 print('7-bin KGSL plus Hz fallback, missing start control, malformed bins and screen-off recovery PASS')
 # Terminate between node writes and again after renaming the new applied state.
 before=read('power/applied')
 for i,needle in enumerate(['echo "$ta" > "$A" && echo "$tb" > "$B" || return 1',' echo "$boot $pmode $pmin $pwait $plearn" >pressure.tmp']):
  assert needle in s
  broken=s.replace(needle,needle+';exit 44' if i==0 else ' exit 44\n'+needle)
  output('broken',broken)
  run('broken preset 1996800 1977600 826 1',44)
  assert (d/'power/rollback203').exists() and read(a)=='1900000'
  run('policy read')
  assert (read(a),read(b),read('gpu/max_pwrlevel'))==('3000000','3200000','0')
  assert read('power/applied')==before and not (d/'power/rollback203').exists()
 run('broken preset 1996800 1977600 826 1',44)
 output(a,'1400000\n')
 run('policy read')
 assert (read(a),read(b))==('1400000','3200000')
 output('locked',s.replace('"$ROOT/bb" flock -n 0','false'))
 run('locked preset 1996800 1977600 826 1',102)
 assert (read(a),read(b))==('1400000','3200000')
 print('interrupted write + interrupted commit + external change + lock contention PASS')

 output('hztest',mock('adaptive').split('case "$1" in\n native-caps')[0]+'''
 settings(){
   case "$3" in get) cat "$5";; put) [ ! -f fail ] || return 1;echo "$6" >"$5";;esac
 }
 restorehz
 ''')
 output('low.hz','120 90 60\n')
 output('peak_refresh_rate','60')
 output('min_refresh_rate','185')
 output('fail','1')
 run('hztest',1)
 assert (d/'low.hz').exists()
 (d/'fail').unlink()
 run('hztest')
 assert read('peak_refresh_rate')=='120' and read('min_refresh_rate')=='185' and not (d/'low.hz').exists()
 print('legacy refresh retry and external override PASS')
 output('touch-recover',mock('adaptive').replace('/proc/sys/walt/input_boost/input_boost_ms','test-input'))
 for boot,current,expected in [('TESTBOOT','40','100'),('TESTBOOT','65','65'),('OLD','40','40')]:
  output('input.txn',boot+' 100 40\n')
  output('test-input',current+'\n')
  run('touch-recover recover-input')
  assert read('test-input')==expected and not (d/'input.txn').exists()
 print('touch interrupted write, external override and reboot PASS')
