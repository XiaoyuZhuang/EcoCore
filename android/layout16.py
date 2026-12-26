def layout(h):
 def sub(a,b):
  nonlocal h
  assert a in h,a
  h=h.replace(a,b)
 sub('</style>','''header>.row{flex-wrap:nowrap;align-items:center;gap:7px!important;min-height:46px}
 header h1{font-size:20px;white-space:nowrap;margin:0 auto 0 0}
 header h1 svg{width:23px;height:23px}
 header #settings,header #reload,header #master{
  width:42px;height:44px;flex:none;margin:0;padding:0;display:grid;place-items:center;
 }
 header #settings svg,header #reload svg{display:block;width:22px;height:22px}
 #master{position:relative;border:0;background:transparent}
 #master::before{content:"";width:40px;height:26px;border-radius:16px;background:var(--line)}
 #master::after{content:"";position:absolute;border-radius:50%;width:20px;height:20px;left:4px;top:50%;transform:translateY(-50%);background:var(--fg)}
 #master[aria-checked=true]::before{background:var(--accent)}
 #master[aria-checked=true]::after{left:18px;background:var(--bg)}
 header nav{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:3px;padding:4px 0 8px}
 header nav button{padding:10px 0;min-width:0;white-space:nowrap;font-size:14px}
 #by{display:block!important;font-size:13px;margin:12px 0}#msg{top:102px}
 .paused nav,.paused #apps,.paused #editor,.paused #power,.paused #edit,.paused #bar{display:none!important}
 #pauseInfo{padding:22px;line-height:1.7}#pauseInfo button{margin-top:12px}
 #power [hidden]{display:none!important}#powerFoot{position:static}
 #power h2{font-size:19px}#power .panel h3{font-size:16px}#mode{font-size:12px}
 </style>''')
 sub('<small id="by">xyzhuang · 1.8</small><button class="plain" id="reload">↻ 刷新</button>', '''<button id="master" role="switch" aria-label="功能总开关" aria-checked="false" disabled></button><button class="plain" id="reload" aria-label="刷新" title="刷新"><svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 10a8 8 0 1 0-1 7M20 4v6h-6"/></svg></button>''')
 from xml.etree import ElementTree
 from html import escape
 version = ElementTree.parse('AndroidManifest.xml').getroot().attrib['{http://schemas.android.com/apk/res/android}versionName']
 sub('<label>显示主题',f'<small id="by">EcoCore {escape(version)} · xyzhuang</small><label>显示主题')
 sub('<nav><button id="home" class="on">应用</button><button id="limit">省电</button></nav></header>', '''<nav><button id="home" class="on">线程</button><button id="limit">限频</button><button id="dynamic">动态</button><button id="network">超省</button><button id="standby">待机</button></nav></header>
 <div id="pauseInfo" class="panel" hidden><h2 id="pauseTitle">已关闭全部策略</h2><p id="pauseText"></p><button id="resume" class="primary">重新开启</button><button id="retry" hidden>重试关闭</button></div>''')
 sub('<section id="power" hidden>','<section id="power" hidden><div id="freqPane">')
 sub('<div class="panel" id="netPanel">','</div><div class="panel" id="netPanel">')
 sub('<h3>超级省电</h3>','<h3>超级省电 · 后台联网</h3>')
 sub('<input id="superOn" type="checkbox"></label>', '''<input id="superOn" type="checkbox"></label>
 <label class="adjust"><span>息屏间歇联网<small>息屏时也按周期限制，休眠期间不主动唤醒。实际窗口以系统唤醒为准。</small></span><input id="superSleep" type="checkbox"></label>''')
 sub('息屏后交回系统，不主动唤醒。','两个开关共用下方周期和 Doze 白名单。')
 sub('<div class="panel"><h3>动态省电</h3>', '<div class="panel" id="dynamicPane"><h3>动态省电</h3>')
 sub('<div class="panel"><h3>待机与响应</h3>', '''<div id="standbyPane"><div class="panel"><div class="row"><h3>Doze 待机</h3><button id="dozeRead">更新状态</button></div><p class="hint" id="dozeState"></p><p class="hint">系统决定何时进入待机，收到消息不能单独证明尚未休眠。快速待机可独立开启。</p>''')
 sub('<label class="adjust"><span>触摸提速持续时间','</div><div class="panel"><h3>触摸响应</h3><label class="adjust"><span>触摸提速持续时间')
 sub('<div class="panel"><div class="row"><h3>唤醒锁','<div class="panel"><div class="row"><h3>唤醒锁')
 sub('id="lockList"></div></div></div></section>','id="lockList"></div></div></div></div></section>')
 sub('id="restore">恢复原值','id="restoreInput">恢复原值')
 sub("$('restore').disabled=owned", "$('restoreInput').disabled=owned")
 sub('const errors={',"const errors={78:'部分设置未能撤销，请重试关闭并核对。',")
 sub("if(busy)return;if(dirty())return msg", "if(busy)return;if(dirty())return msg")
 sub("const mode=(await request('connect')).trim();","""const mode=(await request('connect')).trim();
  setMaster(mode);if(mode!=='standalone'){ready=false;msg('');return}""")
 sub("$('limit').classList.remove('on');", "document.querySelectorAll('nav button').forEach(b=>b.classList.remove('on'));")
 sub("$('limit').onclick=()=>{","""let activePane='limit';
 async function dozeRead(){
  try{const [d,l,c]=(await request('doze')).trim().split(/\\s+/);
   const labels={ACTIVE:'活动',IDLE:'已进入',IDLE_MAINTENANCE:'维护窗口',INACTIVE:'等待',IDLE_PENDING:'准备进入',SENSING:'检测静止',LOCATING:'定位',WAITING_FOR_NETWORK:'等待联网'};
   $('dozeState').textContent='深度 · '+(labels[d]||d)+'　轻度 · '+(labels[l]||l)+'　'+(c==='true'?'充电中':'未充电')
  }catch(e){$('dozeState').textContent=e.message}
 }
 $('dozeRead').onclick=dozeRead;
 function readPane(){
  if(activePane==='network')return network('read');
  if(activePane==='standby'){dozeRead();return device('read')}
  if(activePane==='dynamic')return device('read');
  return power('read')
 }
 for(const tab of ['limit','dynamic','network','standby'])$(tab).onclick=()=>{""")
 sub("e.id==='limit');\n window.scrollTo(0,0);power('read')","""e.id===tab);
 activePane=tab;
 $('freqPane').hidden=tab!=='limit';$('netPanel').hidden=tab!=='network';
 $('device').hidden=tab!=='dynamic'&&tab!=='standby';$('dynamicPane').hidden=tab!=='dynamic';$('standbyPane').hidden=tab!=='standby';
 msg('');window.scrollTo(0,0);readPane()""")
 sub("!$('power').hidden?power('read'):load()", "!$('power').hidden?readPane():load()")
 sub("finally{await device('read');await network('read');","finally{")
 sub("$('superOn').checked=on==='1';","$('superOn').checked=!!(Number(on)&1);$('superSleep').checked=!!(Number(on)&2);")
 sub("sleep:'息屏 · 系统管理'","sleep:'当前屏幕状态由系统管理'")
 sub("+' 个后台应用',start", "+' 个后台应用',start")
 sub("$('netSave').onclick=()=>network('set '+(Number($('superOn').checked))", """function scope(){return Number($('superOn').checked)+2*Number($('superSleep').checked)}
 $('netSave').onclick=()=>network('set '+scope()""")
 sub("$('superOn').onchange=()=>network($('superOn').checked?'set 1 '+","$('superOn').onchange=$('superSleep').onchange=()=>network(scope()?'set '+scope()+' '+")
 sub("for(const [id,name] of Object.entries(names)){","""for(const [id,name] of Object.entries(names)){""")
 sub('\nload();',r'''
for(const id of ['prefs','sheet']){
 const dlg=$(id);
 dlg.addEventListener('click',e=>{
  if(e.target!==dlg||busy)return;
  const r=dlg.getBoundingClientRect();
  if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)dlg.close()
 })
}
document.addEventListener('click',e=>{
 if(multi&&!busy&&!selected.size&&!$('apps').hidden&&!e.target.closest('button,label,input,dialog,.tile,header,select,textarea,#bar'))$('multi').click()
},true);
function setMaster(mode){
 const paused=mode!=='standalone',partial=mode==='incomplete';
 document.body.classList.toggle('paused',paused);
 $('master').setAttribute('aria-checked',String(!paused));$('master').disabled=false;
 $('pauseInfo').hidden=!paused;$('retry').hidden=!partial;
 $('pauseTitle').textContent=partial?'部分设置尚未恢复':'已关闭全部策略';
 $('pauseText').textContent=partial?'请重试关闭或重新启用，核对系统状态。':'调度已交回系统，规则与本次开机配置已保留。';
 if(paused){$('apps').hidden=$('editor').hidden=$('power').hidden=true;$('mode').textContent=partial?'需要核对':'EcoCore 已暂停'}
}
async function master(cmd){
 if(busy)return;
 if(dirty())return msg('请先保存或撤销纯文本修改');
 lock(true);$('master').disabled=$('resume').disabled=$('retry').disabled=true;
 msg(cmd==='off'?'正在撤销策略并交还线程…':'正在恢复已保存的配置…');
 try{
  const result=(await request('master',cmd)).trim();
  if(cmd==='off'){setMaster('off');ready=false;msg('');return}
  lock(false);await load();if(ready)page(false);
  if(result.endsWith('partial'))msg('部分策略未能重新启用，请核对各项状态。')
 }catch(e){lock(false);await load();msg(e.message)}
 finally{lock(false);$('master').disabled=$('resume').disabled=$('retry').disabled=false}
}
$('master').onclick=()=>master(document.body.classList.contains('paused')?'on':'off');
$('retry').onclick=()=>master('off');$('resume').onclick=()=>master('on');
load();''')
 return h
