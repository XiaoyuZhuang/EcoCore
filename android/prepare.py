from pathlib import Path
from os import environ

base=Path(__file__).resolve().parent/'engine-base'
engine=Path(environ.get('ECOCORE_APPOPT_BINARY', str(base/'AppOpt')))
if not engine.is_file():
 raise SystemExit('缺少 AppOpt 引擎。请设置 ECOCORE_APPOPT_BINARY 指向合法取得的兼容引擎文件。')
if not engine.read_bytes().startswith(b'\x7fELF'):
 raise SystemExit('AppOpt 引擎必须为 ELF 可执行文件。')
Path('assets/engine').mkdir(parents=True,exist_ok=True)

gpu_profile=Path('policy/gpu_profile.sh').read_text('utf8')
for name in ('power','guard','adaptive','inspect'):
 src=Path('policy',name+'.sh').read_text('utf8')
 assert src.count('#__GPU_PROFILE__')==1
 Path('assets',name+'.sh').write_text(src.replace('#__GPU_PROFILE__',gpu_profile),'utf8',newline='\n')

for f in 'AppOpt sync-apps.sh watch.sh service.sh release-auto.sh system-policy.conf module.prop exceptions.conf'.split():
 b=(engine if f=='AppOpt' else base/f).read_bytes()
 if f=='service.sh':b=b.replace(b'MODDIR=$PWD',b'[ ! -e thread.off ] && [ ! -e disable ] || exit 0\nMODDIR=$PWD').replace(b'if [ -z "$(instances)" ];then',b'if [ ! -e thread.off ] && [ ! -e disable ] && [ -z "$(instances)" ];then')
 if f=='sync-apps.sh':b=b.replace(b'[ ! -e disable ]',b'[ ! -e thread.off ] && [ ! -e disable ]')
 if f!='AppOpt':b=b.replace(b'/data/adb/modules/AppOpt',b'/data/adb/ecocore-apk')
 Path('assets/engine',f).write_bytes(b)
h=(base/'webroot/index.html').read_text(encoding='utf8')
h=h.replace('<head>',"""<head><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-src 'none'">""")
h=h.replace('xyzhuang · v22','xyzhuang · 1.0').replace('ksu://icon/','https://eco.invalid/icons/')
h=h.replace('<div id="msg"', '<div id="mode" class="hint" style="margin:0 0 8px">等待 KernelSU 授权</div><div id="msg"')
h=h[:h.index('function run(cmd)')]+"""
const pending=new Map();
const errors={42:'配置已被修改，请刷新后重试',43:'规则已保存，但调度重载失败',60:'请在 KernelSU 超级用户中授予 EcoCore Root 权限，再点刷新。',61:'未找到 KernelSU BusyBox，暂不支持此环境',62:'检测到模块停用或引擎冲突，未启动第二套调度。',63:'现有模块版本不匹配，需要 EcoCore v22。',64:'调度程序尚未运行，请检查 Root 权限后刷新。',65:'内置引擎解包失败',66:'规则过长或格式无效'};
function ecoReply(id,code,s){const p=pending.get(id);if(!p)return;pending.delete(id);clearTimeout(p.timer);
 if(code){p.no(Error(errors[code]||(p.op==='connect'?errors[60]:'操作失败（'+code+'），请检查授权与规则后刷新。')));return}
 p.ok(s.replace(/\\r/g,''))
}
function request(op,data='',hash=''){return new Promise((ok,no)=>{
 const id=++seq;const timer=setTimeout(()=>{pending.delete(id);no(Error('等待超时，请核对授权后刷新'))},60000);
 pending.set(id,{ok,no,timer,op});Eco.request(id,op,data,hash)
})}
"""+h[h.index('function msg(s'):]
h=h.replace("const listing=await run('cd '+dir+' && sh sync-apps.sh list');","""const mode=(await request('connect')).trim();
  $('mode').textContent='Root 已连接 · APK 独立调度';
  const listing=await request('list');""")
h=h.replace("const data=await run('cd '+dir+' && sha256sum exceptions.conf && cat exceptions.conf');","const data=await request('read');")
i=h.index("let result=(await run(");j=h.index("let hash=result",i)
h=h[:i]+"let result=(await request('save',data,stamp)).trim();"+h[j:]
i=h.index("try{let a=window.ksu");j=h.index("catch{}",i)
h=h[:i]+"try{for(const [pkg,label] of Object.entries(JSON.parse(Eco.labels(JSON.stringify(part)))))meta.set(pkg,{label})}"+h[j:]
h=h.replace("lock(true);msg('正在读取调度规则…');","lock(true);$('mode').textContent='连接中 · 请允许 Root 请求';msg('正在读取调度规则…');")
h=h.replace("}catch(e){msg(e.message)}finally{lock(false);updateBar()}","}catch(e){$('mode').textContent='连接未完成';msg(e.message)}finally{lock(false);updateBar()}")
assert 'await run(' not in h and 'ksu.' not in h
from ui11 import decorate
from extras import extend
from tune import tune
from superui import integrate
from layout16 import layout
from idle17 import decorateIdle
h=decorateIdle(layout(integrate(tune(extend(decorate(h))))))
from layout18 import layout18
h=layout18(h)
from aod20 import aod20
h=aod20(h)
from pressure_ui import pressure_ui
h=pressure_ui(h)
from rounded import rounded
h=rounded(h)
from duration_ui import durations
h=durations(h)
from startup_ui import startup
h=startup(h)
from thread_ui import thread_ui
h=thread_ui(h)
from tabs import tabs
h=tabs(h)
from hz21 import hz21
h=hz21(h)
from pane22 import pane22
h=pane22(h)
from instant23 import instant23
h=instant23(h)
from aod24 import aod24
h=aod24(h)
from conflict_ui import conflict_ui
h=conflict_ui(h)
from screen_ui import screen_ui
h=screen_ui(h)
from fast_ui import fast_ui
h=fast_ui(h)
from render_ui import render_ui
h=render_ui(h)
from batch_ui import batch_ui
h=batch_ui(h)
from freq_ui import freq_ui
h=freq_ui(h)
from search_ui import search_ui
h=search_ui(h)
from subtabs import subtabs
h=subtabs(h)
from features import features
h=features(h)
Path('assets/home.html').write_text(h,encoding='utf8',newline='\n')
Path('check.js').write_text(h.split('<script>')[1].split('</script>')[0],encoding='utf8')

