def startup(h):
    def sub(a,b):
        nonlocal h
        assert h.count(a)==1,a
        h=h.replace(a,b)
    sub('正在读取应用和调度规则…','')
    sub('反馈强度跟随手机的触感设置。</p>', '''反馈强度跟随手机的触感设置。</p>
 <button id="checkUpdates" style="width:100%;margin-top:12px">检查更新</button>
 <button id="restorePreset" style="width:100%;margin-top:14px">一键恢复预设</button>
 <div id="confirmPreset" hidden>
 <p class="hint">恢复荣耀 WIN 省电预设？将覆盖线程例外、CPU / GPU 限频、触摸提速、动态刷新率、待机、夜间 AOD 和后台设置。会开启激进待机与后台冻结，消息可能延迟。保留白名单、主题和触感反馈。</p>
 <div class="row"><button id="cancelPreset">取消</button><button class="primary" id="applyPreset">确认恢复</button></div></div>
 <p id="presetStatus" role="status" class="hint"></p>''')
    sub("$('settings').onclick=()=>$('prefs').showModal();",r"""
let restoring=false;
$('checkUpdates').onclick=()=>Eco.checkUpdates();
$('settings').onclick=()=>{
 $('confirmPreset').hidden=true;$('restorePreset').hidden=false;
 $('presetStatus').textContent='';$('prefs').showModal()
};
$('restorePreset').onclick=()=>{
 if(busy||dirty()||!ready){
  $('presetStatus').textContent=busy?'请稍后重试':dirty()?'请先保存或撤销纯文本修改':'请先开启总开关并连接调度';return
 }
 $('confirmPreset').hidden=false;$('restorePreset').hidden=true
};
$('cancelPreset').onclick=()=>{$('confirmPreset').hidden=true;$('restorePreset').hidden=false};
$('prefs').oncancel=e=>{if(restoring)e.preventDefault()};
$('applyPreset').onclick=async()=>{
 if(busy||dirty()||!ready||restoring)return;
 restoring=true;lock(true);$('prefs').inert=true;$('confirmPreset').hidden=true;
 const status=$('presetStatus');status.textContent='正在恢复预设…';
 try{
  const result=(await request('restorePreset','',stamp)).trim();
  status.textContent=result||'已恢复荣耀 WIN 省电预设';Eco.tap(2)
 }catch(e){status.textContent='恢复未完成，请核对各页。'+e.message}
 finally{
  lock(false);await load();if(ready)page(false);
  $('prefs').inert=false;$('restorePreset').hidden=false;restoring=false
 }
};
""")
    start=h.index('async function load(){')
    end=h.index('function visible()',start)
    old=h[start:end]
    parser=old[old.index('  const [sys'):old.index('  for(let i=0;i<all')]
    labels=old[old.index('  for(let i=0;i<all'):old.index("  const data=await")]
    render=old[old.index('  const hash='):old.index("msg(notice||'');")]
    h=h[:start]+r"""
let cached=null;
function decode(listing){
"""+parser+r"""
 return {pkgs,system,all,defaults,meta}
}
function displayList(listing,labels,data){
 const {pkgs,system,all,defaults}=decode(listing),meta=new Map(labels);
"""+render+r"""
}
function remember(){
 if(cached)request('cacheWrite',JSON.stringify(cached)).catch(()=>{})
}
async function load(warm=false){
 if(busy)return;if(dirty())return msg('请先保存或撤销纯文本修改');
 lock(true);$('mode').textContent='';msg('');
 try{
  if(warm&&!cached){
   try{
    const c=JSON.parse(await request('cacheRead'));
    if(c&&c.key){displayList(c.listing,c.labels,c.data);cached=c;ready=false}
   }catch{}
  }
  const [mode,notice]=(await request('connect')).trim().split('\n');
  setMaster(mode);if(mode!=='standalone'){ready=false;cached=null;request('cacheWrite','').catch(()=>{});return}
  const state=await request('listState'),cut=state.indexOf('\n'),key=state.slice(0,cut),data=state.slice(cut+1);
  if(warm&&key&&cached?.key===key){
   if(cached.data!==data){
    displayList(cached.listing,cached.labels,data);cached.data=data;remember()
   }
   ready=true;msg(notice||'');return
  }
  if(!apps.length)msg('正在建立应用列表…');
  const listing=await request('list');
  const {all,meta}=decode(listing);
"""+labels+r"""
  const current=await request('read');
  displayList(listing,[...meta],current);
  cached={listing,labels:[...meta],data:current,key};remember();msg(notice||'')
 }catch(e){ready=false;$('mode').textContent='连接未完成';msg(e.message)}
 finally{lock(false);updateBar()}
}
document.addEventListener('visibilitychange',()=>{
 if(!document.hidden&&ready&&!busy&&!dirty()&&!multi&&!textMode&&$('power').hidden&&!document.querySelector('dialog[open]'))load(true)
});
"""+h[end:]
    sub('Eco.tap(2);stamp=hash;',r"""if(cached){cached.data=hash+'  exceptions.conf\n'+data;remember()}
  Eco.tap(2);stamp=hash;""")
    sub("setMaster('off');ready=false;", "setMaster('off');cached=null;request('cacheWrite','').catch(()=>{});ready=false;")
    sub("msg('');window.scrollTo(0,0);readPane()", "msg('');window.scrollTo(0,0);if(tab==='limit')power('read',true);else readPane()")
    sub("function setMaster(mode){","function setMaster(mode){if(mode!=='standalone'){limitTime=0;limitToken++;limitRaw='';request('powerCacheWrite','').catch(()=>{})}")
    start=h.index('async function power(cmd){')
    end=h.index("$('normal').onclick",start)
    chunk=h[h.index(' const data=(await request',start):h.index(" if(cmd!=='read')Eco.tap",start)]
    chunk=chunk.replace("(await request('power',cmd))","raw")
    chunk=chunk.replace(" if(other)msg(", " if(cmd==='preview')return;\n if(other)msg(")
    h=h[:start]+r"""
let limitRaw='',limitTime=0,limitToken=0;
function showLimits(raw,cmd){
"""+chunk+r"""
}
async function power(cmd,auto=false){
 if(busy||!ready)return;
 const read=cmd==='read', token=++limitToken;
 const current=()=>token===limitToken&&!$('power').hidden&&activePane==='limit'&&ready;
 const pane=$('freqPane');
 if(!read){lock(true);msg('正在写入并核对…')}
 pane.inert=true;
 try{
  if(auto&&limitRaw&&limitTime&&performance.now()-limitTime<15000){
   showLimits(limitRaw,'read');return
  }
  if(read){
   msg('');
   if(!limitRaw)limitRaw=await request('powerCacheRead').catch(()=>'');
   if(!current())return;
   if(limitRaw){
    try{showLimits(limitRaw,'preview');$('policy').textContent='上次读数'}
    catch{limitRaw=''}
   }
   if(!limitRaw)$('policy').textContent='—'
  }
  const raw=await request('power',cmd);
  if(!current())return;
  showLimits(raw,cmd);
  limitTime=performance.now();
  if(limitRaw!==raw){limitRaw=raw;request('powerCacheWrite',raw).catch(()=>{})}
  if(!read)Eco.tap(2)
 }catch(e){
  if(!current())return;
  limitTime=0;$('policy').textContent='未核实';msg(e.message);
  $('economy').disabled=true;$('normal').disabled=true
 }finally{
  if(token===limitToken)pane.inert=false;
  if(!read){lock(false);updateBar()}
 }
}
"""+h[end:]
    assert h.count("a.n.localeCompare(b.n,'zh-CN')")==1
    h=h.replace("a.n.localeCompare(b.n,'zh-CN')","compareName(a.n,b.n)")
    assert h.count('let cached=null;')==1
    h=h.replace('let cached=null;',"const compareName=new Intl.Collator('zh-CN').compare;\nlet cached=null;")
    assert h.count("const current=await request('read');")==1
    h=h.replace("const current=await request('read');","const current=/^[a-f0-9]{64}/.test(data)?data:await request('read');")
    pos=h.rindex('load();')
    return h[:pos]+'load(true);'+h[pos+7:]
