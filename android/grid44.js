function exceptionTile(app,detail,action,remove){
 const tile=document.createElement('div'),image=document.createElement('img'),label=document.createElement('span');
 tile.className='exceptionTile';tile.title=app.name+' · '+app.pkg;
 image.src='https://eco.invalid/icons/'+app.pkg;image.alt='';image.loading='lazy';
 image.onerror=()=>{const badge=document.createElement('b');badge.textContent=Array.from(app.name)[0];image.replaceWith(badge)};
 label.textContent=app.name;tile.append(image,label);
 if(detail){const sub=document.createElement('small');sub.textContent=detail;tile.append(sub)}
 const x=document.createElement('button');x.type='button';x.setAttribute('aria-label',action+' · '+app.name);x.title=action;x.textContent='×';x.onclick=remove;tile.append(x);
 return tile
}
let exceptionToken=0;
async function refreshExceptions(level){
 const token=++exceptionToken,grid=$('scaleExceptions'),info=$('scaleHint'),count=$('scaleCount');
 grid.inert=true;
 try{
  const all=JSON.parse(await request('scaleCatalog'));
  if(token!==exceptionToken||lastDefault!==level)return;
  const rows=all.filter(a=>a.pkg!=='io.github.xyzhuang.ecocore');
  const unknown=rows.filter(a=>!Number.isFinite(parseInt(a.status))).length;
  const list=rows.filter(a=>Number.isFinite(parseInt(a.status))&&parseInt(a.status)!==level)
    .sort((a,b)=>parseInt(b.status)-parseInt(a.status)||compareName(a.name,b.name));
  const full=list.filter(a=>parseInt(a.status)===100).length;
  count.textContent=list.length+' 个';
  info.textContent=(list.length?('点 × 恢复默认 '+level+'%。'+(full?'其中 '+full+' 个保持原分辨率。':'')):'暂无与默认 '+level+'% 不同的应用。')+(unknown?' 另有 '+unknown+' 个待核对。':'');
  const fragment=document.createDocumentFragment();
  for(const a of list)fragment.append(exceptionTile(a,parseInt(a.status)+'%','恢复默认 '+level+'%',async()=>{
   if(bulkBusy||token!==exceptionToken||level!==lastDefault)return;
   const card=$('renderCard');card.inert=true;
   try{
    const r=JSON.parse(await request('renderScale',JSON.stringify({action:'save',id:a.pkg,n:level})));
    if(+r.n!==level)throw Error();
    if($('scalePkg').value===a.pkg){
     $('scaleRatio').value=String(scaleCurrent=level);$('scaleNow').textContent='当前规则 '+level+'%';$('scaleSave').disabled=true
    }
    $('scaleMsg').textContent=a.name+' 已恢复 '+level+'%，下次冷启动生效。';
    await refreshExceptions(level)
   }catch{info.textContent='恢复失败，请刷新后核对。'}
   finally{card.inert=false}
  }));
  grid.replaceChildren(fragment)
 }catch{if(token===exceptionToken){count.textContent='待核对';info.textContent='无法读取最新例外，请刷新。';grid.replaceChildren()}}
 finally{if(token===exceptionToken)grid.inert=false}
}
