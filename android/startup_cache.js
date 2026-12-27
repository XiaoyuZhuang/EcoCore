let connected=false,loadEpoch=0,loading=false,revision=0,renderEpoch=0;
let limitPending=null,limitVerified=false;
const cacheLimits=request('powerCacheRead').catch(()=>'');
const cacheThreads=request('cacheRead').catch(()=>'');
function canReplaceThreads(){
 return !busy&&!multi&&!dirty()&&!$('sheet').open&&!textMode;
}
function previewPower(raw){
 if(!raw||limitVerified||!$('policy'))return;
 try{showLimits(raw,'preview');limitRaw=raw;$('policy').textContent='上次读数 · 核对中'}
 catch{limitRaw='';$('policy').textContent='正在读取…'}
}
function writableLimits(enabled){
 limitVerified=enabled;
 for(const el of $('freqPane').querySelectorAll('input,select,button')){
  if(!enabled){
   if(!el.disabled){el.dataset.waitLimit='1';el.disabled=true}
  }else if(el.dataset.waitLimit){delete el.dataset.waitLimit;el.disabled=false}
 }
}
async function load(warm=false){
 if(busy||loading)return;
 if(dirty())return msg('请先保存或撤销纯文本修改');
 loading=true;
 const epoch=++loadEpoch,version=revision;
 const valid=()=>epoch===loadEpoch&&version===revision;
 $('mode').textContent=ready?'正在核对…':'正在读取…';
 try{
  const connection=!connected||!warm?request('connect'):Promise.resolve('standalone');
  connection.catch(()=>{});
  if(warm&&!cached&&!ready){
   try{
    const c=JSON.parse(await cacheThreads);
    if(c?.key&&valid()&&!ready){
     displayList(c.listing,c.labels,c.data);cached=c;
     $('mode').textContent='上次记录 · 核对中';
    }
   }catch{cached=null}
  }
  const [mode,notice]=(await connection).trim().split('\n');
  if(epoch!==loadEpoch)return;
  connected=mode==='standalone';setMaster(mode);
  if(!connected){ready=false;cached=null;request('cacheWrite','').catch(()=>{});return}
  if(!$('power').hidden){
   if(activePane==='limit')power('read',true);
   else if(!ready||!warm||epoch===1)readPane();
  }
  const state=await request('listState'),cut=state.indexOf('\n'),key=state.slice(0,cut),data=state.slice(cut+1);
  if(!valid())return;
  if(warm&&cached?.key&&key===cached.key&&cached.data===data&&ready){
   $('mode').textContent='';return
  }
  const reuse=warm&&cached?.key&&key===cached.key;
  const listing=reuse?cached.listing:await request('list');
  const {all,meta}=decode(listing);
  if(reuse){
   for(const [k,v] of cached.labels)meta.set(k,v)
  }else{
   if(!apps.length)$('mode').textContent='正在整理应用…';
   for(let i=0;i<all.length;i+=48){
    if(!valid())return;
    const part=all.slice(i,i+48);
    const response=await request('threadLabels',JSON.stringify(part));
    for(const [pkg,label] of Object.entries(JSON.parse(response)))meta.set(pkg,{label})
   }
  }
  const current=/^[a-f0-9]{64}/.test(data)?data:await request('read');
  if(!valid())return;
  if(ready&&!canReplaceThreads()){$('mode').textContent='编辑中 · 暂缓刷新';return}
  displayList(listing,[...meta],current);
  cached={listing,labels:[...meta],data:current,key};remember();$('mode').textContent='';
  if(notice)msg(notice)
 }catch(e){
  if(!valid())return;
  if(!connected)$('policy').textContent='未核实';
  $('mode').textContent=ready?'上次记录 · 未核实':'连接未完成';
  msg(e.message)
 }finally{
  if(epoch===loadEpoch){loading=false;updateBar()}
 }
}
document.addEventListener('visibilitychange',()=>{
 if(!document.hidden&&!busy&&!dirty()&&!multi&&!textMode&&!document.querySelector('dialog[open]')){
  if($('power').hidden)load(true);
  else if(activePane==='limit'&&connected)power('read',true)
 }
});

function invalidateLoads(){
 loadEpoch++;loading=false;connected=false;limitToken++;limitTime=0;limitPending=null;
 clearTimeout(applyTimer);applyTimer=0;writableLimits(false)
}
