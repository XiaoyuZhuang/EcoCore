from pathlib import Path
def render_ui(h):
    a=h.index('<div class="panel"><h3>触摸响应')
    b=h.index('</p></div>',a)+10
    card=h[a:b].replace('<div class="panel">','<div class="panel" id="touchBoost" inert>')
    h=h[:a]+h[b:]
    tag='</div><div class="panel" id="netPanel"'
    assert tag in h
    h=h.replace(tag,card+tag,1)
    a=h.index("  $('restoreInput').disabled=")
    b=h.index('  const state=',a)
    show=h[a:b]
    h=h[:a]+h[b:]
    h=h.replace("if($('input').value)device('input '","if($('input').value)boost('input '")
    h=h.replace("if(read&&(limitPending||applyTimer))return;","if(read&&(limitPending||applyTimer))return;\n if(read)boost('read',auto);")
    h=h.replace("for(const el of $('freqPane').querySelectorAll('input,select,button')){","for(const el of $('freqPane').querySelectorAll('input,select,button')){if(el.id==='input')continue;")
    h=h.replace("if(activePane==='dynamic'){loadDark();","if(activePane==='dynamic'){readScale();loadDark();")
    h=h.replace(' <section class="panel" id="darkCard"', ''' <section class="panel" id="renderCard">
 <h3>应用渲染分辨率</h3>
 <label class="adjust"><span>左侧调试竖条<small>点击青绿色竖条选择比例，深色竖条同时开启时靠右显示。</small></span><input type="checkbox" id="scaleBar"></label>
 <button id="scalePermit" hidden>允许显示在其他应用上层</button>
 <label class="adjust"><span>第三方应用</span><select style="max-width:58%" id="scalePkg"><option value="">选择应用</option></select></label>
 <label class="adjust"><span>宽高比例<small id="scaleNow"></small></span><select id="scaleRatio" disabled></select></label>
 <button id="scaleSave" class="primary" disabled>保存比例</button>
 <p class="hint" id="scaleMsg"></p>
 <div id="scaleOverview"><strong>渲染例外</strong><span id="scaleCount">核对中</span>
 <p class="hint" id="scaleHint"></p><div class="exceptionGrid" id="scaleExceptions"></div>
 <p class="hint">EcoCore 固定排除，不计入例外数量。</p></div>
 <p class="hint">仅调整所选应用。保存后下次冷启动生效。竖条可立即重开应用，未保存内容会丢失。低比例可能导致模糊、留白或直播异常。规则保存在系统中，关闭竖条、总开关或卸载后仍保留，请先选 100% 恢复。</p>
 </section>
 <section class="panel" id="darkCard"''')
    js="""let boostTime=0, boosting=false;
async function boost(cmd,auto=false){
 if(boosting||auto&&boostTime&&performance.now()-boostTime<15000)return;
 const box=$('touchBoost');box.inert=true;boosting=true;
 try{
  const result=(await request('device',cmd)).trim();
  const [,,,,ms,owned,,,,,,,,,,inputMax=ms]=result.split(/\\s+/);
  if(!ms||!owned)throw Error('未读取到触摸提速');
"""+show+"""
  boostTime=performance.now();panePut('device',result);box.inert=false;
  if(cmd!=='read')Eco.tap(2)
 }catch(e){boostTime=0;$('ms').textContent='请刷新核对';if(cmd!=='read')msg(e.message)}
 finally{boosting=false}
}
let scaleToken=0,scaleCurrent=0;
function scaleOptions(){
 const box=$('scalePkg'),old=box.value,prior=box.selectedOptions[0]?.text;
 box.replaceChildren(new Option('选择应用',''),...apps.filter(a=>!a.sys&&a.p!=='io.github.xyzhuang.ecocore').map(a=>new Option(a.n,a.p)));
 if(old&&prior&&!Array.from(box.options).some(o=>o.value===old))box.add(new Option(prior,old));
 box.value=old;
}
$('scaleRatio').replaceChildren(...[100,90,85,80,75,70,65,60,55,50,45,40,35,30].map(n=>new Option(n===100?'100% · 默认':n+'%',n)));
async function readScale(action='read'){
 const token=++scaleToken,box=$('renderCard'),id=$('scalePkg').value;
 box.inert=true;$('scaleMsg').textContent='正在核对…';
 $('scaleSave').disabled=$('scaleRatio').disabled=true;
 try{
  const data=JSON.parse(await request('renderScale',JSON.stringify({action,id,n:+$('scaleRatio').value,bar:$('scaleBar').checked})));
  if(token!==scaleToken)return;
  $('scaleBar').checked=data.bar;$('scalePermit').hidden=data.overlay;
  if(action!=='select')refreshExceptions(data.level||55);
  $('scaleNow').textContent=id?'当前规则 '+data.n+'%':'';
  $('scaleRatio').value=String(scaleCurrent=data.n);$('scaleRatio').disabled=!id;
  $('scaleMsg').textContent=action==='save'?'已核对，请彻底退出并重新打开该应用。':data.bar&&!data.overlay?'请授予悬浮窗权限。':'';
 }catch(e){$('scaleMsg').textContent='未能核对，请检查 Root 和系统兼容性。'}
 finally{if(token===scaleToken)box.inert=false}
}
$('scalePkg').onchange=()=>readScale();
$('scaleRatio').onchange=()=>{$('scaleSave').disabled=+$('scaleRatio').value===scaleCurrent};
$('scaleSave').onclick=()=>readScale('save');
$('scaleBar').onchange=()=>readScale('bar');
$('scalePermit').onclick=()=>loadDark('permission');
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&connected&&$('renderCard').offsetWidth)readScale()});
"""
    h=h.replace('rules=parsed.rows;notes=parsed.comments;stamp=hash;','scaleOptions();rules=parsed.rows;notes=parsed.comments;stamp=hash;',1)
    h=h.replace('</head>','<style>'+Path('grid44.css').read_text(encoding='utf8')+'</style></head>',1)
    js=Path('grid44.js').read_text(encoding='utf8')+'\n'+js
    return h.replace('function queueApply(){',js+'\nfunction queueApply(){',1)
