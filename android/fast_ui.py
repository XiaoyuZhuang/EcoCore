from pathlib import Path

def fast_ui(h):
    def edit(a,b):
        nonlocal h
        assert a in h,a
        h=h.replace(a,b,1)
    js=Path('startup_cache.js').read_text(encoding='utf8')
    edit(h[h.index('async function load(warm=false)'):h.index('const policyModes=')],js+'\n')
    edit('if(!ready||busy)return;', "if(busy||(!ready&&edit)||document.body.classList.contains('paused'))return;")
    edit("if(!ready){await load();if(ready&&!$('power').hidden)readPane();return}", "if(!connected||(!ready&&$('power').hidden)){await load();return}")
    edit("else readPane()\n}\nfor(const tab", "else if(connected)readPane()\n}\nfor(const tab")
    edit("if(busy||!ready)return;\n if(dirty())","if(busy||document.body.classList.contains('paused'))return;\n if(dirty())")
    edit("lock(true);const dialog=", """if(!connected||!ready){
  if($('sheet').open)$('err').textContent='请等连接完成再保存';else msg('请等连接完成再保存');
  return
 }
 revision++;$('mode').textContent='';lock(true);const dialog=""")
    edit('restoring=true;lock(true)', 'if(!connected)return;invalidateLoads();restoring=true;lock(true)')
    edit("lock(true);$('master')","invalidateLoads();lock(true);$('master')")
    edit("function render(){","function render(){\n const generation=++renderEpoch;")
    edit("let index=0;\n for(const a of list){","""let index=0;
 function chunk(){
 if(generation!==renderEpoch)return;
 const stop=Math.min(index+36,list.length);
 while(index<stop){const a=list[index];""")
    edit(' const installed=new Set(apps.map', ' if(index<list.length){requestAnimationFrame(chunk);return}\n const installed=new Set(apps.map')
    edit("$('emptyGrid').hidden=!!list.length;updateBar()", "$('emptyGrid').hidden=!!list.length;updateBar()\n }\n chunk()")
    start=h.index('async function power(cmd,auto=false)')
    edit(h[start:h.index("$('stopRuoqing').onclick=",start)],"""async function power(cmd,auto=false){
 if(busy||!connected)return;
 const read=cmd==='read';
 if(read&&(limitPending||applyTimer))return;
 if(!read&&!limitVerified)return;
 const visible=()=>!$('power').hidden&&activePane==='limit';
 if(auto&&limitTime&&performance.now()-limitTime<15000){
  writableLimits(true);showLimits(limitRaw,'read');return
 }
 const token=++limitToken;
 if(read)limitPending=token;
 else{clearTimeout(applyTimer);applyTimer=0;limitPending=null;lock(true);$('freqPane').inert=true;msg('正在写入并核对…')}
 try{
  const raw=await request('power',cmd);
  if(token!==limitToken)return;
  if(visible()){
   writableLimits(true);showLimits(raw,cmd)
  }
  limitTime=performance.now();
  if(limitRaw!==raw){limitRaw=raw;request('powerCacheWrite',raw).catch(()=>{});panePut('limits',raw)}
  if(!read)Eco.tap(2)
 }catch(e){
  if(token!==limitToken)return;
  limitTime=0;writableLimits(false);$('policy').textContent='未核实';if(visible())msg(e.message)
 }finally{
  if(limitPending===token)limitPending=null;
  if(!read){$('freqPane').inert=false;lock(false);updateBar()}
 }
}
""")
    edit("function queueApply(){","function queueApply(){\n if(!limitVerified)return;limitToken++;limitPending=null;limitTime=0;")
    edit("if($('economy').disabled||busy||!ready)return;", "applyTimer=0;if($('economy').disabled||busy||!connected)return;")
    edit("if(busy||!ready)return;\n if(!confirm", "if(busy||!connected||!limitVerified)return;\n if(!confirm")
    edit("connected=mode==='standalone';setMaster(mode);","connected=mode==='standalone';gatePanels();setMaster(mode);")
    edit("loadEpoch++;loading=false;connected=false;", "loadEpoch++;loading=false;connected=false;gatePanels();")
    edit("load(true).finally(()=>{if(ready&&!$('power').hidden&&activePane==='limit')power('read',true)});","""$('policy').textContent='正在读取…';writableLimits(false);
function gatePanels(){
 for(const id of ['device','netPanel'])$(id).inert=!connected
}
gatePanels();
Promise.all([cacheLimits,paneReady]).then(([raw,c])=>{
 if(!limitVerified&&!limitTime&&loadEpoch===1&&!document.body.classList.contains('paused')){
  previewPower(raw||c.limits||'');writableLimits(false)
 }
});
load(true);""")
    return h
