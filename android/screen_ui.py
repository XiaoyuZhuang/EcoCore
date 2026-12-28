from pathlib import Path

def screen_ui(h):
    def sub(old, new):
        nonlocal h
        assert h.count(old) == 1, old[:50]
        h = h.replace(old, new)

    sub('M6 3h12v18H6zM3 12h6l2-4 3 8 2-4h5"/></svg>动态</button>',
        'M7 2h10q2 0 2 2v16q0 2-2 2H7q-2 0-2-2V4q0-2 2-2ZM10 18h4"/></svg>屏幕</button>')
    sub('动态策略 · ', '刷新率 · ')
    sub('动态刷新率、待机、夜间 AOD', '动态刷新率、亮度调节（50%）、增强深色（Android 17 及以上，关闭贴边竖条）、待机、夜间 AOD')
    sub('<div class="panel" id="dynamicPane">', '<div id="dynamicPane"><div class="panel">')
    sub('<div id="standbyPane">', '''<section class="panel" id="dimCard" inert>
 <label class="adjust" for="dimOn"><h3>亮度调节</h3><input type="checkbox" id="dimOn"></label>
 <div id="dimState" class="hint" role="status">正在读取…</div>
 <button type="button" id="dimRetry" hidden>重试恢复系统色彩</button>
 <div id="rgbBasics">
  <label class="dimRow" for="rgbLevel"><span>红绿蓝同步</span><output id="rgbValue"></output></label>
  <input type="range" id="rgbLevel" min="0" max="100" value="50">
  <label class="dimRow" for="rgbLimit"><span>高亮恢复阈值</span><output id="rgbAt"></output></label>
  <input type="range" id="rgbLimit" min="10" max="100" value="85">
  <p class="hint" id="rgbHelp"></p>
  <div class="hint" id="systemRGB"></div>
  <p class="hint">仅临时调整显示效果，系统滑条保留原值。系统手动调色也会改变画面，下次亮屏或跨过阈值时重新应用。关闭后恢复系统最新保存的颜色。</p>
 </div>
 </section>
 <section class="panel" id="darkCard" inert>
 <label class="adjust" for="forceOn"><h3>强制深色</h3><input type="checkbox" id="forceOn"></label>
 <p class="hint" id="forceStatus" role="status">正在读取…</p>
 <label class="adjust"><span>Android 17 增强深色<small>仅第三方应用默认开启，系统应用保持原样。显示异常时可单独排除。关闭此项改用标准深色。</small></span><input type="checkbox" id="expandedDark"></label>
 <label class="adjust" for="edgeOn"><span>贴边竖条<small>黄色表示应用默认，蓝色表示强制深色。上下拖动调整位置，拖过屏幕中线换边。</small></span><input type="checkbox" id="edgeOn"></label>
 <button id="edgeGrant" type="button" hidden>允许显示在其他应用上层</button>
 <details open id="forceList"><summary><span id="forceTitle">已排除应用</span><span id="forceCount">0</span></summary><p id="forceHint" class="hint"></p><div class="exceptionGrid" id="forceApps"></div><div class="adjust"><select id="forcePick" aria-label="选择应用" style="width:68%;min-width:0"></select><button id="forceAdd" type="button">添加</button></div></details>
 <p class="hint">在系统深色模式下生效。点按切换并记住当前应用。关闭贴边竖条后，已保存的规则仍然生效。EcoCore 始终排除在强制深色之外。增强模式会接管系统深色名单，卸载前请先关闭强制深色以恢复原设置。部分图片或文字可能变色。</p>
 </section></div>
 <div id="standbyPane">''')
    sub('</head>', '''<style>
#darkCard>.adjust:first-child{padding:0;min-height:32px}
#darkCard .hint{margin:6px 0 12px}
#darkCard .hint:last-child{margin:10px 0 0}
#darkCard button{border-radius:14px;padding:9px 14px;font-weight:600;background:var(--soft);color:var(--accent);flex-shrink:0}
#edgeGrant{width:100%;margin:0 0 10px}
#forceList{border-top:1px solid var(--line)}
#forceList summary{padding:14px 0;cursor:pointer;font-weight:550}
#forceApps .adjust span{overflow-wrap:anywhere;min-width:0}
#dimCard>.adjust:first-child{padding:0;min-height:32px}
#dimCard #dimState{margin:5px 0 14px}
#dimCard .dimRow{display:flex;justify-content:space-between;align-items:center;font-weight:500;margin:14px 0 0}
#dimCard output{color:var(--accent);font-weight:650;font-variant-numeric:tabular-nums}
#dimCard input[type=range]{appearance:none;width:100%;height:40px;display:block;margin:0;padding:0;border:none;background:transparent;touch-action:pan-y}
#dimCard input[type=range]::-webkit-slider-runnable-track{height:6px;border-radius:6px;background:linear-gradient(to right,var(--green) var(--fill),var(--rail) var(--fill))}
#dimCard input[type=range]::-webkit-slider-thumb{appearance:none;width:22px;height:22px;border-radius:50%;background:var(--green);margin-top:-8px;box-shadow:0 1px 5px #0003}
#systemRGB{border-top:1px solid var(--line);padding-top:12px}
#dimCard p:last-child{margin-bottom:0}
</style></head>''')
    sub("if(activePane==='dynamic')return device('read');",
        "if(activePane==='dynamic'){loadDark();readDim();return device('read')}")
    sub("const errors={", "const errors={89:'曲线数据不完整或数值超出范围，请核对。',88:'临时亮度未撤销，请重试关闭。',87:'调暗服务未能启停，请刷新核对。',")
    sub('function readPane(){', """let darkSerial=0;
async function loadDark(cmd='read'){
 const token=++darkSerial,card=$('darkCard');
 card.inert=true;
 try{
  const v=JSON.parse(await request('dark',cmd));
  if(token!==darkSerial)return;
  $('forceOn').checked=v.on;$('forceOn').disabled=!v.supported&&!v.on;
  $('expandedDark').checked=v.expanded;$('expandedDark').disabled=!v.supported;
  $('forceTitle').textContent=v.expanded?'深色排除名单':'已适配应用';
  $('forceAdd').textContent=v.expanded?'排除':'添加';
  const choices=(v.choices||[]).sort((a,b)=>a.name.localeCompare(b.name,'zh-CN'));
  $('forcePick').replaceChildren(...choices.map(x=>new Option(x.name+' · '+x.pkg,x.pkg)));$('forceAdd').disabled=!choices.length;
  $('edgeOn').checked=v.bar;$('edgeOn').disabled=!v.on;
  $('edgeGrant').hidden=!v.on||!v.bar||v.overlay;
  $('forceStatus').textContent=!v.supported?'此版本需要 Android 17 的窗口刷新接口':!v.on?'已关闭 · 保留应用选择':!v.night?'请先开启系统深色模式':v.bar&&!v.overlay?'请授予悬浮窗权限，返回后打开要适配的应用':v.state||'正在启动，若未生效请重新开启';
  $('forceCount').textContent=v.apps.length+' 个';
  const list=$('forceApps');list.replaceChildren();
  $('forceHint').textContent=v.apps.length?(v.expanded?'点 × 重新开启强制深色。':'点 × 从适配名单移除。'):(v.expanded?'暂无手动排除的应用。':'尚未添加应用。');
  for(const item of v.apps)list.append(exceptionTile(item,'',v.expanded?'重新开启强制深色':'移除适配',()=>loadDark('remove '+item.pkg)));
  if(cmd!=='read'&&cmd!=='permission'||v.state==='正在连接…'&&cmd!=='read')setTimeout(()=>{if(token===darkSerial)loadDark()},1400);
 }catch(e){$('forceStatus').textContent='读取失败，请刷新核对'}
 finally{if(token===darkSerial)card.inert=false}
}
$('expandedDark').onchange=()=>loadDark('expanded '+Number($('expandedDark').checked));
$('forceAdd').onclick=()=>{if($('forcePick').value)loadDark('add '+$('forcePick').value)};
$('forceOn').onchange=()=>loadDark('on '+Number($('forceOn').checked));
$('edgeOn').onchange=()=>loadDark('bar '+Number($('edgeOn').checked));
$('edgeGrant').onclick=()=>loadDark('permission');
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&$('darkCard').offsetWidth)loadDark()});
let dimToken=0,dimDirty=false;
function dimPreview(){
 $('rgbValue').textContent=$('rgbLevel').value+'%';
 $('rgbAt').textContent=$('rgbLimit').value+'%';
 $('rgbHelp').textContent='系统亮度达到 '+$('rgbLimit').value+'% 或进入阳光高亮时，三色恢复 100%。低于阈值 2 个百分点后恢复设定值。';
 for(const id of ['rgbLevel','rgbLimit']){
  const el=$(id);el.style.setProperty('--fill',100*(el.value-el.min)/(el.max-el.min)+'%');
 }
}
function showDim(result){
 const [on,mode,amount,release,threshold,state,...pairs]=result.trim().split(/\\s+/);
 if(!state||mode!=='3')throw Error('未能读取 RGB 设置');
 $('dimRetry').hidden=state!=='pending'&&state!=='stopped';
 $('dimOn').checked=on==='1';$('rgbLevel').value=amount;$('rgbLimit').value=threshold;
 const saved=Object.fromEntries(pairs.map(p=>p.split('=')));
 $('systemRGB').textContent='系统保存值　'+['R','G','B'].map(k=>k+' '+(saved[k]===undefined?'—':Math.round(saved[k]*100/16384)+'%')).join('　');
 $('dimState').textContent=({off:'已关闭 · 跟随系统色彩',rgb:'已开启 · 目标 '+amount+'%',rgbSleep:'息屏待命',rgbHigh:'高亮 · 目标 100%',pending:'恢复待确认，请重试',waiting:'等待读取亮度',stopped:'服务已停止，请重新开启'})[state]||'请刷新核对';
 dimPreview();
}
async function readDim(){
 if(dimDirty)return;
 const token=++dimToken;
 try{const result=await request('brightness','read');if(token===dimToken)showDim(result)}
 catch(e){if(token===dimToken)$('dimState').textContent=e.message}
 finally{if(token===dimToken)$('dimCard').inert=false}
}
async function saveDim(){
 dimPreview();dimDirty=true;
 const token=++dimToken;
 const config=[+$('dimOn').checked,3,$('rgbLevel').value,1,$('rgbLimit').value];
 $('dimState').textContent='正在应用…';
 try{
  const result=await request('brightness','set '+config.join(' '));
  if(token===dimToken){showDim(result);Eco.tap(1)}
 }catch(e){
  if(token!==dimToken)return;
  try{const result=await request('brightness','read');if(token===dimToken)showDim(result)}catch{}
  if(token===dimToken)$('dimState').textContent=e.message;
 }finally{if(token===dimToken)dimDirty=false}
}
for(const id of ['rgbLevel','rgbLimit']){
 $(id).oninput=()=>{dimToken++;dimPreview()};
 $(id).onchange=saveDim;
}

$('dimOn').onchange=saveDim;
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&$('dimCard').offsetWidth)readDim()});
$('dimRetry').onclick=()=>{$('dimOn').checked=false;saveDim()};
dimPreview();
function readPane(){""")
    return h
