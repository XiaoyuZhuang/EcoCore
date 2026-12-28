def freq_ui(h):
    h=h.replace('</head>',"""<style>
#exceptPanel .excTop,#exceptRows>div{display:flex;align-items:center;justify-content:space-between;gap:10px}
#exceptPanel .excTop h3{margin:0}
#exceptPanel button{flex:none;margin:0;padding:8px 14px;background:var(--soft);color:var(--accent);border:0;border-radius:14px;font-size:14px}
#exceptRows>div{border-top:1px solid var(--line);padding:10px 0}
#exceptRows span{flex:1;min-width:0;overflow-wrap:anywhere}
#exceptRows small{display:block;color:var(--dim);font-size:12px}
#exceptRows img{width:34px;height:34px}
</style></head>""",1)
    tag='<div class="panel" id="touchBoost"'
    assert tag in h
    h=h.replace(tag,"""<div class="panel" id="exceptPanel">
<div class="excTop"><h3>限频例外 <small id="exceptCount"></small></h3><button id="exceptAdd" disabled>＋ 添加应用</button></div>
<p class="hint">所选应用在前台时，CPU 和 GPU 交还系统，暂停负载压制。离开后恢复限频，息屏策略照常生效。</p>
<div id="exceptRows"></div><div class="hint" id="exceptInfo"></div></div>"""+tag,1)
    h=h.replace("if(el.id==='input')continue;","if(el.id==='input'||el.closest('#exceptPanel'))continue;")
    h=h.replace("if(read)boost('read',auto);","if(read){boost('read',auto);readExceptions()}")
    h=h.replace("const dark=id==='forcePick',s=$(id),query", "const freq=id==='freq',dark=id==='forcePick',s=$(id),query")
    h=h.replace("const items=dark?darkChoices:apps.filter(a=>!a.sys", "const items=dark?darkChoices:apps.filter(a=>(!freq||!exceptIds.has(a.p))&&!a.sys")
    h=h.replace("(dark?($('expandedDark')", "(freq?'添加限频例外':dark?($('expandedDark')")
    h=h.replace("String(s.value===a.pkg)","String(!freq&&s.value===a.pkg)")
    h=h.replace("b.onclick=()=>{s.value=a.pkg;", "b.onclick=()=>{if(freq){chooser.close();readExceptions('add '+a.pkg);return}s.value=a.pkg;")
    h=h.replace("box.value=old;updateChoice('scalePkg');","box.value=old;updateChoice('scalePkg');exceptReady()")
    js="""
let exceptIds=new Set(),exceptBusy=false,exceptLoaded=false;
function exceptReady(){$('exceptAdd').disabled=exceptBusy||!exceptLoaded||!apps.length||!connected}
$('exceptAdd').onclick=()=>choose('freq');
async function readExceptions(cmd='read'){
 if(exceptBusy)return;
 exceptBusy=true;exceptReady();$('exceptRows').inert=true;
 try{
  const items=JSON.parse(await request('freqExcept',cmd));
  exceptIds=new Set(items.map(a=>a.id));exceptLoaded=true;
  $('exceptCount').textContent=items.length?'· '+items.length:'';
  $('exceptRows').replaceChildren();
  for(const a of items){
   const row=document.createElement('div'),img=document.createElement('img'),title=document.createElement('span'),sub=document.createElement('small'),del=document.createElement('button');
   img.src='https://eco.invalid/icons/'+a.id;img.alt='';title.textContent=a.name;sub.textContent=a.id;title.append(sub);del.textContent='移除';
   del.onclick=()=>readExceptions('remove '+a.id);row.append(img,title,del);$('exceptRows').append(row)
  }
  $('exceptInfo').textContent=items.length?'仅调整整机频率。线程分配、刷新率与渲染比例保持原设置。':'尚未添加例外，可选择游戏或其他高负载应用。'
 }catch(e){$('exceptInfo').textContent='未能核对例外名单，请刷新。'+e.message}
 finally{exceptBusy=false;$('exceptRows').inert=false;exceptReady()}
}
"""
    return h.replace('let darkChoices=',js+'\\nlet darkChoices='.replace('\\n','\n'),1)
