def batch_ui(h):
    css="""
#chooseApps{padding:0;border:1px solid var(--line);border-radius:24px;background:var(--card);color:var(--fg);width:min(94vw,650px);max-width:96vw;max-height:92dvh;margin:auto;box-sizing:border-box}
#chooseApps[open]{display:flex;flex-direction:column;height:88dvh}
#chooseApps::backdrop{background:#06131699}
#chooseApps header{position:static;display:flex;align-items:center;justify-content:space-between;padding:14px 16px 9px;background:none;box-shadow:none}
#chooseApps button,.appOpen{background:var(--sub);color:var(--fg);border:0;box-shadow:none;border-radius:14px;margin:0}
#chooseApps #appClose{padding:7px 14px;font-size:14px}
#appQuery{margin:0 14px 10px;width:calc(100% - 28px);border:1px solid var(--line);background:var(--sub);border-radius:14px;color:var(--fg);padding:11px 12px;box-sizing:border-box;font-size:15px;flex:none}
#appGrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(102px,30%),1fr));gap:6px;padding:0 12px 16px;overflow-y:auto;align-content:start;overscroll-behavior:contain}
#chooseApps #appGrid button{display:flex;align-items:center;flex-direction:column;justify-content:center;gap:4px;padding:8px 3px;width:100%;min-width:0;height:72px;font-size:13px}
#chooseApps #appGrid button.hasScale{height:92px;gap:3px}
#appGrid .scaleStatus{font-size:12px;line-height:17px;color:var(--dim)}
#chooseApps #appGrid button.isExcluded{opacity:1;color:var(--fg);background:var(--soft)}
#appGrid .isExcluded .scaleStatus{color:var(--accent);font-weight:600}
#appGrid img{width:34px;height:34px;object-fit:contain}
#appGrid span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;width:100%}
#chooseApps #appGrid button[aria-pressed=true]{color:var(--accent);background:var(--soft);box-shadow:inset 0 0 0 1px var(--accent)}
#power .appOpen{max-width:66%;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding:10px 14px;color:var(--accent);background:var(--soft)}
#power #bulkActions{display:flex;gap:8px;margin:8px 0}
#bulkActions button{flex:1;margin:0}
#batchConfirm[data-report=yes] #runList{max-height:48dvh}#runList{max-height:31dvh;overflow:auto;overscroll-behavior:contain}
#batchConfirm .runRow{display:flex;width:100%;align-items:center;gap:10px;background:var(--sub);color:var(--fg);border-radius:12px;margin:4px 0;text-align:left;font-size:14px}
#batchConfirm .runRow span{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#batchConfirm .runRow[aria-pressed=true]{background:var(--soft);color:var(--accent)}
#batchConfirm .runRow img{width:28px;height:28px}
#batchConfirm .runRow small{font-size:12px;white-space:nowrap}
#batchConfirm #markAll{height:34px;background:var(--soft);color:var(--accent);font-size:13px}
#runTools{display:flex;align-items:center;justify-content:space-between;font-size:13px}
#runTools[hidden],#batchRisk[hidden],#batchYes[hidden]{display:none!important}
#bulkInfo{overflow-wrap:anywhere}
#batchConfirm{box-sizing:border-box;padding:22px;margin:auto;border-radius:26px;border:1px solid var(--line);width:min(90vw,376px);max-height:88dvh;background:var(--card);color:var(--fg);box-shadow:0 18px 58px #0004;overflow:auto}
#batchConfirm::backdrop{background:#020b0bad}
#batchConfirm h3{font-size:19px;line-height:1.4;margin:0 0 16px}
#batchConfirm .summary37{display:flex;align-items:center;justify-content:space-between;padding:14px;background:var(--soft);color:var(--accent);border-radius:16px;font-weight:600;font-size:14px}
#batchPercent{font-size:25px;letter-spacing:-.5px}
#batchConfirm p{font-size:14px;line-height:1.6;color:var(--dim);margin:14px 0}
#batchConfirm #batchRisk{border-radius:14px;background:#ed89321c;color:var(--fg);padding:10px 12px}
#batchConfirm .actions37{display:flex;gap:10px;margin-top:20px}
#batchConfirm button{border:0;border-radius:15px;height:46px;margin:0;padding:0 8px;font-size:15px;font-weight:600}
#batchCancel{flex:1;background:var(--sub);color:var(--fg)}
#batchYes{flex:1.6;background:var(--accent);color:var(--card)}
#batchConfirm[data-close=yes] #batchYes{background:#ffb574;color:#351c09}
"""
    h=h.replace('</head>','<style>'+css+'</style></head>',1)
    h=h.replace('<script>',"""<dialog id="batchConfirm" aria-labelledby="batchTitle">
<h3 id="batchTitle"></h3>
<div class="summary37"><span>全部第三方应用</span><strong id="batchPercent"></strong></div>
<p>将覆盖单独设置，并作为新应用的默认比例。系统应用和 EcoCore 不参与缩放。微信输入法已设为 100% 时保留原值。</p>
<p id="batchEffect"></p><p id="batchRisk" hidden>将先强停再打开。未保存内容可能丢失，通话和下载可能中断。重启后请检查重要消息。</p>
<div id="runTools" hidden><span id="runCount"></span><button id="markAll"></button></div><div id="runList"></div>
<div class="actions37"><button id="batchCancel" autofocus>取消</button><button id="batchYes"></button></div></dialog>
<dialog id="chooseApps"><header><strong id="appHeading"></strong><button id="appClose">关闭</button></header>
<input id="appQuery" placeholder="搜索应用名或包名" type="search" autocomplete="off" aria-label="搜索应用名或包名">
<div id="appGrid"></div></dialog><script>""",1)
    h=h.replace('<label class="adjust"><span>第三方应用</span>',"""<label class="adjust"><span>全部第三方应用<small id="bulkDefault">默认 55%</small></span><select id="bulkLevel"></select></label>
<label class="adjust" for="closeBatch"><span>设置后重启选中的应用<small>仅重启勾选的运行中应用。会依次打开应用，再返回 EcoCore。</small></span><input type="checkbox" id="closeBatch" checked></label>
<div id="bulkActions"><button class="primary" id="bulkSave">全部应用</button><button id="bulkReset">全部恢复 100%</button></div>
<button id="lastReport">查看上次重启结果</button><p class="hint" id="bulkInfo">批量设置会覆盖单独档位，并作为新应用下次连接时的默认值。系统应用和 EcoCore 除外。</p>
<div class="adjust"><span>单独调整</span><button class="appOpen" id="scaleOpen">选择应用 ›</button></div>
<label hidden style="display:none"><span>第三方应用</span>""")
    h=h.replace('<select id="forcePick"','<button class="appOpen" id="darkOpen">选择应用 ›</button><select hidden id="forcePick"').replace('style="width:68%;min-width:0"','style="display:none"')
    h=h.replace("const choices=(v.choices", "const previousChoice=$('forcePick').value;const choices=(v.choices")
    h=h.replace("$('forceAdd').disabled=!choices.length;", """$('forcePick').value=previousChoice;
  darkChoices=choices;updateChoice('forcePick');""")
    h=h.replace('box.value=old;',"""box.value=old;updateChoice('scalePkg');""")
    h=h.replace("if(token!==scaleToken)return;\n  $('scaleBar')","if(token!==scaleToken)return;\n  defaultLevel(data.level||55);$('scaleBar')")
    h=h.replace("op==='stopRuoqing'?100000:60000","op==='scaleBatch'?300000:op==='stopRuoqing'?100000:60000")
    js="""
let darkChoices=[],bulkBusy=false,lastDefault=0;
const chooser=$('chooseApps');
function updateChoice(id){
 const dark=id==='forcePick',s=$(id),v=s.value;
 const item=dark?darkChoices.find(a=>a.pkg===v):apps.find(a=>a.p===v)||(v&&s.selectedOptions[0]?{n:s.selectedOptions[0].text}:null);
 $(dark?'darkOpen':'scaleOpen').textContent=(item?(dark?item.name:item.n):'选择应用')+' ›';
 if(dark)$('forceAdd').disabled=!item
}
function choose(id){
 const dark=id==='forcePick',s=$(id),query=$('appQuery'),grid=$('appGrid');
 const scaling=id==='scalePkg';let items=dark?darkChoices:apps.filter(a=>!a.sys&&a.p!=='io.github.xyzhuang.ecocore').map(a=>({name:a.n,pkg:a.p}));
 function draw(){
  const q=query.value.trim().toLowerCase(),shown=items.filter(a=>(a.name+' '+a.pkg).toLowerCase().includes(q));
  $('appHeading').textContent=(dark?($('expandedDark').checked?'选择排除应用':'选择适配应用'):'选择渲染应用')+' · '+shown.length;
  const fragment=document.createDocumentFragment();
  for(const a of shown){
   const b=document.createElement('button'),icon=document.createElement('img'),label=document.createElement('span');
   b.type='button';b.title=a.name+' · '+a.pkg;b.setAttribute('aria-pressed',String(s.value===a.pkg));
   icon.alt='';icon.loading='lazy';icon.decoding='async';icon.src='https://eco.invalid/icons/'+a.pkg;
   label.textContent=a.name;b.append(icon,label);
   if(scaling){
    const badge=document.createElement('small');badge.className='scaleStatus';badge.textContent=a.status||'待核对';
    b.classList.add('hasScale');b.append(badge);
    if(a.pkg==='io.github.xyzhuang.ecocore'){b.classList.add('isExcluded');b.disabled=true;b.setAttribute('aria-label','EcoCore，已排除，不参与渲染缩放')}
   }
   b.onclick=()=>{if(scaling&&!Array.from(s.options).some(o=>o.value===a.pkg))s.add(new Option(a.name,a.pkg));s.value=a.pkg;updateChoice(id);chooser.close();if(!dark&&s.value)readScale('select')};
   fragment.append(b)
  }
  grid.replaceChildren(fragment);grid.scrollTop=0;if(!shown.length)grid.textContent='没有匹配的应用'
 }
 if(scaling){
  const self={pkg:'io.github.xyzhuang.ecocore',name:'EcoCore',status:'已排除'};
  items.unshift(self);
  request('scaleCatalog').then(raw=>{
   if(!chooser.open||query.oninput!==draw)return;
   const list=JSON.parse(raw).filter(a=>a.pkg!==self.pkg);
   if(!list.length&&items.length>1)return;
   items=[self,...list.sort((a,b)=>compareName(a.name,b.name))];
   indexNames(items.map(a=>a.name));const y=grid.scrollTop;draw();grid.scrollTop=y
  }).catch(()=>{})
 }
 query.value='';query.oninput=draw;draw();chooser.showModal();$('appClose').focus()
}
$('scaleOpen').onclick=()=>choose('scalePkg');$('darkOpen').onclick=()=>choose('forcePick');
$('appClose').onclick=()=>chooser.close();
chooser.addEventListener('close',()=>{$('appGrid').replaceChildren()});
$('bulkLevel').replaceChildren(...[90,85,80,75,70,65,60,55,50,45,40,35,30].map(n=>new Option(n+'%',n)));
function defaultLevel(n){
 if(lastDefault!==n)$('bulkLevel').value=String(n===100?55:n);
 lastDefault=n;$('bulkDefault').textContent='新应用默认 '+n+'%';
 $('bulkSave').textContent='全部设为 '+$('bulkLevel').value+'%'
}
defaultLevel(55);
$('bulkLevel').onchange=()=>defaultLevel(lastDefault);
errors[91]='批量缩放操作异常，请检查系统兼容性记录。';
errors[92]='无法读取或更新该应用的渲染比例。';
function row38(a){
 const b=document.createElement('button'),img=document.createElement('img'),label=document.createElement('span'),state=document.createElement('small');
 b.type='button';b.className='runRow';b.title=a.id;img.src='https://eco.invalid/icons/'+a.id;img.alt='';label.textContent=a.name;b.append(img,label,state);return b
}
function restartReport(items){
 const d=$('batchConfirm'),states={failed:'启动失败',absent:'未运行',unknown:'待核实',skip:'已跳过',running:'已运行'};
 const total=items.filter(a=>a.state==='running').length;
 items.sort((a,b)=>Object.keys(states).indexOf(a.state)-Object.keys(states).indexOf(b.state)||a.name.localeCompare(b.name,'zh-CN'));
 $('batchTitle').textContent='重启结果 · 已运行 '+total+' / '+items.length;
 d.dataset.close='no';d.dataset.report='yes';d.querySelector('.summary37').style.display='none';
 $('batchRisk').hidden=true;$('batchYes').hidden=true;$('runTools').hidden=true;
 $('batchCancel').textContent='完成';
 $('batchEffect').textContent='点按任意应用可再次打开。检测到进程不代表消息推送已恢复。已跳过的应用未执行重启。';
 $('runList').replaceChildren();
 for(const a of items){
  const b=row38(a);b.lastChild.textContent=states[a.state]+' ↗';
  if(['failed','absent','unknown'].includes(a.state))b.lastChild.style.color='var(--fg)';
  b.onclick=async()=>{try{await request('scaleLaunch',a.id);b.lastChild.textContent='已请求打开'}catch{b.lastChild.textContent='请手动打开'}};
  $('runList').append(b)
 }
 d.onclose=null;d.showModal();$('runList').scrollTop=0
}
$('lastReport').onclick=async()=>{
 try{
  const rows=JSON.parse(await request('scaleReport'));
  if(rows.length)restartReport(rows);else $('bulkInfo').textContent='暂无重启记录。'
 }catch{$('bulkInfo').textContent='暂时无法读取重启记录。'}
};
function confirmBatch(n,items,close){
 const chosen=new Set(),d=$('batchConfirm');d.dataset.report='no';
 $('batchCancel').textContent='取消';$('batchYes').hidden=false;
 d.querySelector('.summary37').hidden=false;d.querySelector('.summary37').style.display='flex';
 $('batchTitle').textContent=n===100?'恢复默认分辨率':'批量调整渲染比例';
 $('batchPercent').textContent=n+'%';
 $('batchEffect').textContent=close?(items.length?'请选择需要重启的应用，操作期间请保持亮屏。':'没有可重启的运行中应用。'):'保持应用运行，下次重新启动应用时生效。';
 $('runTools').hidden=!items.length;
 const grid=$('runList');grid.replaceChildren();
 function refresh(){
  const count=chosen.size;
  $('batchRisk').hidden=!count;d.dataset.close=count?'yes':'no';
  $('batchYes').textContent=count?'应用并重启 '+count+' 个':'仅应用设置';
  $('runCount').textContent='已选 '+count+' / '+items.length;
  $('markAll').textContent=count===items.length?'清空选择':'全选';
  Array.from(grid.children).forEach((b,i)=>{const on=chosen.has(items[i].id);b.setAttribute('aria-pressed',String(on));b.lastChild.textContent=on?'✓ 重启':'保留'})
 }
 for(const a of items){const b=row38(a);b.onclick=()=>{if(!chosen.delete(a.id))chosen.add(a.id);refresh()};grid.append(b)}
 $('markAll').onclick=()=>{if(chosen.size===items.length)chosen.clear();else items.forEach(a=>chosen.add(a.id));refresh()};
 refresh();d.returnValue='cancel';
 $('batchCancel').onclick=()=>d.close('cancel');
 $('batchYes').onclick=()=>d.close('apply');
 return new Promise(resolve=>{d.onclose=()=>resolve(d.returnValue==='apply'?items.filter(a=>chosen.has(a.id)):null);d.showModal();grid.scrollTop=0})
}
async function batch(n){
 if(bulkBusy||!connected)return;
 const preview=$('closeBatch').checked;
 let items=[],selected;
 bulkBusy=true;
 try{
  if(preview){
   $('bulkInfo').textContent='正在核对运行中的应用…';
   items=JSON.parse(await request('scalePreview')).sort((a,b)=>a.name.localeCompare(b.name,'zh-CN'));
   $('bulkInfo').textContent='未勾选的应用会继续运行。'
  }
  if(activePane!=='dynamic'||$('power').hidden||document.hidden)return;
  selected=await confirmBatch(n,items,preview)
 }catch{$('bulkInfo').textContent='未能读取运行名单，未执行批量操作。';return}
 finally{bulkBusy=false}
 if(!selected||!connected||busy)return;
 const close=selected.length>0;
 $('closeBatch').disabled=true;
 bulkBusy=true;const box=$('bulkInfo');
 for(const x of ['bulkSave','bulkReset','bulkLevel','scaleSave','scaleOpen'])$(x).disabled=true;
 $('lastReport').disabled=true;box.textContent=close?'正在设置并依次重启，请保持亮屏。':'正在设置并核对，请稍候。可切换页面。';
 try{
  const r=JSON.parse(await request('scaleBatch',JSON.stringify({level:n,restart:selected.map(a=>a.id)})));defaultLevel(r.level);
  box.textContent='已核对 '+(r.total-r.failed.length)+' / '+r.total+' 个应用 · '+n+'% · '+(close?'已检测到 '+r.report.filter(a=>a.state==='running').length+' 个应用运行，请查看重启结果。':'下次冷启动生效。')+(r.failed.length?' 未成功：'+r.failed.join('、'):'');
  if(close)restartReport(r.report);
 }catch(e){box.textContent='未完成核对。'+e.message}
 finally{bulkBusy=false;$('lastReport').disabled=false;$('closeBatch').disabled=false;for(const x of ['bulkSave','bulkReset','bulkLevel','scaleOpen'])$(x).disabled=false;readScale()}
}
$('bulkSave').onclick=()=>batch(+$('bulkLevel').value);$('bulkReset').onclick=()=>batch(100);
"""
    return h.replace('let boostTime=',js+'\\nlet boostTime='.replace('\\n','\n'),1)
