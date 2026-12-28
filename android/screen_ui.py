from pathlib import Path

def screen_ui(h):
    def sub(old, new):
        nonlocal h
        assert h.count(old) == 1, old[:50]
        h = h.replace(old, new)

    def editor(ext):
        return Path(__file__).with_name("curve_editor."+ext).read_text(encoding="utf8")
    sub('M6 3h12v18H6zM3 12h6l2-4 3 8 2-4h5"/></svg>动态</button>',
        'M7 2h10q2 0 2 2v16q0 2-2 2H7q-2 0-2-2V4q0-2 2-2ZM10 18h4"/></svg>屏幕</button>')
    sub('动态策略 · ', '刷新率 · ')
    sub('动态刷新率、待机、夜间 AOD', '动态刷新率、自动亮度调暗（60%）、增强深色（Android 17 及以上，关闭贴边竖条）、待机、夜间 AOD')
    sub('<div class="panel" id="dynamicPane">', '<div id="dynamicPane"><div class="panel">')
    sub('<div id="standbyPane">', '''<section class="panel" id="dimCard" inert>
 <label class="adjust" for="dimOn"><h3>自动亮度曲线</h3><input type="checkbox" id="dimOn"></label>
 <div id="dimState" class="hint" role="status">正在读取…</div>
 <button type="button" id="dimRetry" hidden>重试恢复原亮度</button>
 <div class="pair" id="dimModes" role="group" aria-label="调光方式">
  <button type="button" id="dimRatio" aria-pressed="true">按比例</button>
  <button type="button" id="dimFixed" aria-pressed="false">固定减值</button>\n  <button type="button" id="dimCustom" aria-pressed="false">自定义</button>
 </div>
 ''' + editor('html') + '''<div id="dimBasics">
 <label class="dimRow" for="dimAmount"><span>调暗幅度</span><output id="dimValue" for="dimAmount"></output></label>
 <input type="range" id="dimAmount" min="1" max="60" step="1" value="20">
 <p class="hint" id="dimExample"></p></div>
 <label class="adjust"><span>高亮时放开<small id="dimHelp"></small></span><input type="checkbox" id="dimRelease" checked></label>
 <div id="dimLimit">
  <label class="dimRow" for="dimThreshold"><span>放开阈值</span><output id="dimLimitValue" for="dimThreshold"></output></label>
  <input type="range" id="dimThreshold" min="10" max="100" step="1" value="85">
 </div>
 <p class="hint">自定义曲线单独生效，不叠加调暗幅度。高亮放开仍按系统参考亮度判断。关闭、息屏或选择手动亮度时交还系统。</p>
 </section>
 <section class="panel" id="darkCard" inert>
 <label class="adjust" for="forceOn"><h3>强制深色</h3><input type="checkbox" id="forceOn"></label>
 <p class="hint" id="forceStatus" role="status">正在读取…</p>
 <label class="adjust"><span>Android 17 增强深色<small>仅第三方应用默认开启，系统应用保持原样。显示异常时可单独排除。关闭此项改用标准深色。</small></span><input type="checkbox" id="expandedDark"></label>
 <label class="adjust" for="edgeOn"><span>贴边竖条<small>黄色表示应用默认，蓝色表示强制深色。上下拖动调整位置，拖过屏幕中线换边。</small></span><input type="checkbox" id="edgeOn"></label>
 <button id="edgeGrant" type="button" hidden>允许显示在其他应用上层</button>
 <details id="forceList"><summary><span id="forceTitle">已排除应用</span> · <span id="forceCount">0</span></summary><div id="forceApps"></div><div class="adjust"><select id="forcePick" aria-label="选择应用" style="width:68%;min-width:0"></select><button id="forceAdd" type="button">添加</button></div></details>
 <p class="hint">在系统深色模式下生效。点按切换并记住当前应用。关闭贴边竖条后，已保存的规则仍然生效。EcoCore 始终排除在强制深色之外。增强模式会接管系统深色名单，卸载前请先关闭强制深色以恢复原设置。部分图片或文字可能变色。</p>
 </section></div>
 <div id="standbyPane">''')
    sub('</head>', '''<style>''' + editor('css') + '''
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
#dimCard .pair button{padding:12px 4px;border-radius:16px;background:var(--sub);color:var(--dim);font-weight:600}
#dimCard .pair button[aria-pressed=true]{background:var(--soft);color:var(--accent);box-shadow:inset 0 0 0 1px var(--green)}
#dimCard .dimRow{display:flex;justify-content:space-between;align-items:center;font-weight:500;margin:14px 0 0}
#dimCard output{color:var(--accent);font-weight:650;font-variant-numeric:tabular-nums}
#dimCard input[type=range]{appearance:none;width:100%;height:40px;display:block;margin:0;padding:0;border:none;background:transparent;touch-action:pan-y}
#dimCard input[type=range]::-webkit-slider-runnable-track{height:6px;border-radius:6px;background:linear-gradient(to right,var(--green) var(--fill),var(--rail) var(--fill))}
#dimCard input[type=range]::-webkit-slider-thumb{appearance:none;width:22px;height:22px;border-radius:50%;background:var(--green);margin-top:-8px;box-shadow:0 1px 5px #0003}
#dimCard #dimExample{margin:0 0 12px}
#dimCard #dimExample+.adjust{border-top:1px solid var(--line)}
#dimCard #dimLimit .dimRow{margin-top:0}
#dimCard p:last-child{margin-bottom:0}
</style></head>''')
    sub("if(activePane==='dynamic')return device('read');",
        "if(activePane==='dynamic'){loadDark();readDim();return device('read')}")
    sub("const errors={", "const errors={89:'曲线数据不完整或数值超出范围，请核对。',88:'临时亮度未撤销，请重试关闭。',87:'调暗服务未能启停，请刷新核对。',")
    sub('function readPane(){', editor("js") + """let darkSerial=0;
async function loadDark(cmd='read'){
 const token=++darkSerial,card=$('darkCard');
 card.inert=true;
 try{
  const v=JSON.parse(await request('dark',cmd));
  if(token!==darkSerial)return;
  $('forceOn').checked=v.on;$('forceOn').disabled=!v.supported&&!v.on;
  $('expandedDark').checked=v.expanded;$('expandedDark').disabled=!v.supported;
  $('forceTitle').textContent=v.expanded?'手动排除的第三方应用':'已适配应用';
  $('forceAdd').textContent=v.expanded?'排除':'添加';
  const choices=(v.choices||[]).sort((a,b)=>a.name.localeCompare(b.name,'zh-CN'));
  $('forcePick').replaceChildren(...choices.map(x=>new Option(x.name+' · '+x.pkg,x.pkg)));$('forceAdd').disabled=!choices.length;
  $('edgeOn').checked=v.bar;$('edgeOn').disabled=!v.on;
  $('edgeGrant').hidden=!v.on||!v.bar||v.overlay;
  $('forceStatus').textContent=!v.supported?'此版本需要 Android 17 的窗口刷新接口':!v.on?'已关闭 · 保留应用选择':!v.night?'请先开启系统深色模式':v.bar&&!v.overlay?'请授予悬浮窗权限，返回后打开要适配的应用':v.state||'正在启动，若未生效请重新开启';
  $('forceCount').textContent=v.apps.length;
  const list=$('forceApps');list.replaceChildren();
  if(!v.apps.length)list.textContent=v.expanded?'暂无手动排除。点按蓝色竖条可恢复当前应用原色。':'打开要适配的应用，点一下屏幕旁的竖条。';
  for(const item of v.apps){
   const row=document.createElement('div'),label=document.createElement('span'),b=document.createElement('button');
   row.className='adjust';label.textContent=item.name;const sub=document.createElement('small');sub.textContent=item.pkg;label.append(sub);b.textContent=v.expanded?'重新开启':'移除';b.type='button';
   b.onclick=()=>loadDark('remove '+item.pkg);row.append(label,b);list.append(row);
  }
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
let dimMode=0,dimToken=0,dimDirty=false;
function dimPreview(){
 const custom=dimMode===2,dimFixed=dimMode===1;
 $('dimCustom').setAttribute('aria-pressed',String(custom));
 $('dimBasics').hidden=custom;$('curveEditor').hidden=!custom;
 if(custom)curveUI.open();
 const amount=+$('dimAmount').value, threshold=+$('dimThreshold').value, release=$('dimRelease').checked;
 $('dimRatio').setAttribute('aria-pressed',String(dimMode===0));
 $('dimFixed').setAttribute('aria-pressed',String(dimFixed));
 $('dimValue').textContent=amount+(dimFixed?' 个百分点':'%');
 $('dimLimitValue').textContent=threshold+'%';
 $('dimLimit').hidden=!release;
 $('dimHelp').textContent=release?'亮度达到 '+threshold+'% 或进入阳光高亮时，交给系统。':'高亮时也继续调暗。';
 for(const id of ['dimAmount','dimThreshold']){
  const el=$(id);el.style.setProperty('--fill',100*(el.value-el.min)/(el.max-el.min)+'%');
 }
 const base=release&&threshold<=50?threshold-1:50;
 const target=dimFixed?Math.max(base-amount,base*.4):base*(1-amount/100);
 $('dimExample').textContent=!dimFixed?'使用曲线参考亮度的 '+(100-amount)+'%。':'以参考亮度 '+base+'% 为例，调暗目标约 '+Number(target.toFixed(1))+'%'+(dimFixed&&amount>base*.6?'（已限制调暗幅度）':'')+'。';
}
function showDim(result){
 const [on,fixed,amount,release,threshold,state]=result.trim().split(/\\s+/);
 if(!state)throw Error('未能读取亮度设置');
 $('dimRetry').hidden=state!=='pending'&&state!=='stopped';
 $('dimOn').checked=on==='1';dimMode=+fixed;$('dimAmount').value=amount;
 $('dimRelease').checked=release==='1';$('dimThreshold').value=threshold;
 $('dimState').textContent=({off:'已关闭 · 可预先调整参数',manual:'手动亮度 · 已暂停',sleep:'息屏 · 已暂停',high:'高亮放开中',active:'曲线调光中',pending:'恢复待确认 · 请重试关闭',waiting:'等待读取环境光',stopped:'服务已停止，请重新开启'})[state]||'请刷新核对';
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
 const config=[+$('dimOn').checked,dimMode,$('dimAmount').value,+$('dimRelease').checked,$('dimThreshold').value];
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
for(const id of ['dimAmount','dimThreshold']){
 $(id).oninput=()=>{dimToken++;dimPreview()};
 $(id).onchange=saveDim;
}
$('dimRatio').onclick=()=>{dimMode=0;saveDim()};
$('dimFixed').onclick=()=>{dimMode=1;saveDim()};
$('dimCustom').onclick=()=>{dimMode=2;saveDim()};
$('dimOn').onchange=$('dimRelease').onchange=saveDim;
$('dimRetry').onclick=()=>{$('dimOn').checked=false;saveDim()};
dimPreview();
function readPane(){""")
    return h
