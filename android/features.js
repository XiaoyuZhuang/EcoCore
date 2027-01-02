errors[102]='限频策略正在更新，请稍后刷新核对。';
errors[96]='CPU 核心分组不匹配，需要 0–5 和 6–7 两组。未写入。';
errors[97]='CPU 频率表缺失或档位无效，未应用。';
errors[101]='GPU 上限不能低于起步频率，请先选择更低的起步频率。';
errors[98]='GPU 档位或控制接口无法核实，请检查兼容性。';
errors[99]='缺少亮屏检测接口，性能压制未启动。';
errors[100]='无法核实触摸、显示模式或释放接口，未强制刷新率。';
let experimental=false,hasGPU=true;
$('inspect').onclick=async()=>{
 const b=$('inspect'),out=$('probeResult');
 b.disabled=true;out.hidden=false;out.textContent='正在读取系统状态…';
 try{out.textContent=(await request('inspect')).trim()+'\n读数只反映当前状态，实际限制还可能受温控和系统调度影响。'}
 catch(e){out.textContent='无法核对。'+e.message}
 finally{b.disabled=false}
};
function closestBin(bins,v){
 return bins.reduce((best,n)=>Math.abs(n-v)<Math.abs(best-v)?n:best,bins[0])
}
function allowTrial(){
 return !experimental||confirm('当前设备未经完整验证。将按系统提供的接口尝试启用，跳过不匹配的档位。可在设置中核对实际状态。继续吗？')
}
errors[75]='息屏档位超出当前可用范围，请核对 CPU 和 GPU 上限。';
errors[94]='当前系统不支持应用分辨率调整，未写入。';
errors[95]='应用分辨率尚未完全恢复，请重试关闭。';
errors[70]='此项功能与当前设备不兼容，未应用。';
errors[93]='未能确认系统已接管刷新率，请重新选择系统刷新率或重启手机。';
const controls={
 caps:['capsGroup','限制频率','已解除手动上限，性能压制和息屏策略仍按各自设置运行'],
 touch:['touchBoost','触摸响应','使用系统原值'],
 thread:['apps','线程分配','规则已保留，开启后才会分配线程'],
 refresh:['refreshGroup','刷新率','由系统管理，保留触摸切换设置'],
 scale:['renderCard','应用分辨率','默认 100%，开启后可单独选择或批量设置'],
 idle:['sleepCapGroup','息屏限频','CPU 和 GPU 设置已保留，均不生效'],
 sleep:['dozeGroup','Doze 待机','使用系统默认模式，共用白名单保留']
};
let suspended={},changingFeature=false;
async function hzInfo(){
 try{
  const [display,caps]=(await request('hzInfo')).split('@caps');
  if(caps===undefined)return;
  $('hzInfo').textContent=display.trim();
  $('capInfo').textContent=caps.trim().replace(/\s*\n\s*/g,' · ');
 }catch{}
}
function retained(){
 for(const key of ['idle','refresh']){
  if(!suspended[key])continue;
  const [r,c,g]=suspended[key].split(' ');
  if(key==='idle'){$('cpu').checked=c==='1';$('gpu').checked=g==='1'}
  else $('rr').checked=r==='1'
 }
}
function paintFeatures(){
 for(const [k,[id,name,hint]] of Object.entries(controls)){
  const off=k in suspended,button=$('toggle_'+k);
  button.checked=!off;button.disabled=!connected||changingFeature;
  button.previousElementSibling.querySelector('small').textContent=off?hint:'';
  for(const el of k==='thread'?[$('apps'),$('editor'),$('edit'),$('bar')]:[$(id)]){
   el.classList.toggle('featureOff',off);
   if(off)el.setAttribute('inert','');else if(el.dataset.gated)el.removeAttribute('inert');
   if(off)el.dataset.gated='1';else delete el.dataset.gated
  }
 }
 retained()
}
async function features(){
 const raw=await request('features');
 experimental=raw.startsWith('experimental\n');
 $('trialInfo').hidden=!experimental;
 $('restorePreset').disabled=experimental;
 $('restorePreset').textContent=experimental?'整套预设仅适用荣耀 WIN':'一键恢复预设';
 suspended={};
 for(const m of raw.matchAll(/^(caps|touch|thread|refresh|scale|idle|sleep)\n([\s\S]*?)^end$/gm))suspended[m[1]]=m[2].trim();
 paintFeatures();hzInfo()
}
async function pendingScale(restart=false){
 const card=$('pendingScale'),btn=$('restartScale');
 btn.disabled=true;
 try{
  const rows=JSON.parse(await request('scalePending',restart?'restart':''));
  card.hidden=!rows.length;
  const auto=rows.filter(x=>x.auto),manual=rows.filter(x=>!x.auto);
  $('staleApps').textContent=auto.map(x=>x.name).join('、');
  $('manualApps').textContent=manual.length?'需要手动重启的应用或输入法：'+manual.map(x=>x.name).join('、')+'。输入法可先切换到其他键盘，再切回来。仍异常时请重启手机。':'';
  btn.hidden=!auto.length;btn.textContent='一键重启 '+auto.length+' 个应用'
 }catch(e){card.hidden=false;$('staleApps').textContent='未能核对旧进程，请刷新重试。';btn.hidden=true}
 finally{btn.disabled=false}
}
$('restartScale').onclick=()=>{
 if(!changingFeature&&!busy&&confirm('将依次关闭并打开列出的普通应用，未保存内容可能丢失。请保持亮屏，继续吗？'))pendingScale(true)
};
for(const [k,[id,name]] of Object.entries(controls)){
 const row=document.createElement('label');
 row.className='panel adjust featureRow';row.id='gate_'+k;
 row.innerHTML='<span>'+name+'<small></small></span><input type="checkbox" disabled id="toggle_'+k+'">';
 $(id).before(row);
 const button=$('toggle_'+k);
 button.onchange=async()=>{
  const on=button.checked;
  button.checked=!on;
  if(changingFeature||busy||!connected||bulkBusy||dirty()||boosting&&k==='touch')return msg('请等待保存完成或撤销未保存的修改');
  if(on&&['caps','idle','thread','refresh','touch'].includes(k)&&!allowTrial())return;
  changingFeature=true;paintFeatures();
  clearTimeout(hzTimer);clearTimeout(tuneTimer);clearTimeout(applyTimer);applyTimer=0;
  $('master').disabled=true;
  const note=button.previousElementSibling.querySelector('small');
  note.textContent='正在应用并核对…';
  let error='',result='';
  try{
   result=await request('feature',k+' '+Number(on));
   Eco.tap(2)
  }catch(e){error=e.message}
  finally{
   changingFeature=false;$('master').disabled=false;
   try{await features()}catch(e){error=e.message}
   if(k==='scale'){await readScale();await pendingScale()}
   else if(k==='caps'||k==='touch'){boostTime=limitTime=0;await power('read')}
   else if(k==='sleep')await setDoze();
   else if(k!=='thread')await device('read');
   paintFeatures();
   if(result.includes('CPU_ONLY'))note.textContent=k==='idle'?'仅启用息屏 CPU，GPU 接口未核实。':'仅应用 CPU 上限，已跳过 GPU。';
   else if(on&&!error)note.textContent=({thread:'线程引擎已启动',scale:'已允许调整，实际比例以应用规则为准',sleep:'已读取待机策略',refresh:'请核对下方实时模式与触摸开关',idle:'已保存，息屏时生效',touch:'请核对下方系统读数',caps:'请核对下方驱动上限'})[k];
   if(error){note.textContent=error;msg(error)}
  }
 }
}
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&!$('pendingScale').hidden)pendingScale()});
