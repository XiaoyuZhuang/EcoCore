from pathlib import Path
def decorate(h):
 h=h.replace('xyzhuang · 1.0','xyzhuang · 1.8').replace('color-scheme:light dark','color-scheme:light')
 i=h.index('@media(prefers-color-scheme:dark)');j=h.index('*{box-sizing',i)
 h=h[:i]+'''html[data-dark="yes"]{color-scheme:dark;--bg:#000;--fg:#f5f7f6;--dim:#a3aeaa;--card:#111413;--line:#262e2b;--accent:#7ce3c3;--soft:#123329;--game:#fac979;--gold:#43351f;--other:#c5b7ff;--purple:#322e4b}
'''+h[j:]
 h=h.replace('</style>', '''#prefs select,.adjust select{font:inherit;min-width:0;max-width:100%;padding:10px 8px;border-radius:10px;background:var(--bg);color:var(--fg);border:1px solid var(--line)}
 #settings svg{width:22px;height:22px;vertical-align:middle}#settings{padding:9px}#prefs label{padding:15px 0;justify-content:space-between;border-top:1px solid var(--line)}
 #prefs input,#power input{width:20px;height:20px}#by{font-size:11px;margin-right:auto}header .row{gap:4px}
 .panel{padding:15px;border-radius:18px;background:var(--card);border:1px solid var(--line);margin:10px 0}
 .adjust{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:12px}
 .adjust small{display:block;margin-top:3px}.adjust select{max-width:52%}
 #power h3{font-size:16px;margin:0}#policy{font-size:13px;color:var(--accent)}
 #powerFoot{position:sticky;bottom:0;padding:10px 0 15px;background:var(--bg)}#powerFoot button{flex:1}
 #prefs p,#power p{margin-bottom:6px}#msg{top:120px}#power label{cursor:pointer}
 #power p,#prefs p{line-height:1.65}#mode{font-size:11px}
 @media(max-width:360px){#by{display:none}nav button{padding:8px 4px}.adjust select{font-size:13px}}
 </style>''')
 h=h.replace('</button></div>\n<nav>', '''</button><button id="settings" aria-label="设置" title="设置"><svg viewBox="0 0 24 24" stroke="currentColor" fill="none" stroke-width="1.8" stroke-linecap="round"><path d="M4 6h3m4 0h9M4 12h10m4 0h2M4 18h4m4 0h8"/><circle cx="9" cy="6" r="2"/><circle cx="16" cy="12" r="2"/><circle cx="10" cy="18" r="2"/></svg></button></div>
<nav>''')
 h=h.replace('</nav>', '<button id="limit">限频</button></nav>')
 h=h.replace('<dialog id="sheet"', '''<dialog id="prefs"><div class="row"><h2>设置</h2><button class="plain" id="done">完成</button></div>
 <label>显示主题<select id="theme"><option value="black">纯黑夜间</option><option value="light">浅色</option><option value="system">跟随系统</option></select></label>
 <label>触感反馈<input type="checkbox" id="buzz"></label>
 <p class="hint">点击应用、标签和按钮时振动。反馈强度跟随手机的触感设置。</p></dialog>
 <section id="power" hidden>
 <div class="row"><h2>整机限频</h2><b id="policy"></b></div>
 <p class="hint">所有应用共用上限。应用页的「系统」只解除绑核，不解除整机限频。</p>
 <div class="panel"><div class="row"><h3>CPU · 骁龙 8E5</h3><button class="plain" id="recommended">省电预设</button></div>
 <label class="adjust"><span>大核 · 0–5<small id="aNow"></small></span><select id="capA"></select></label>
 <label class="adjust"><span>超大核 · 6–7<small id="bNow"></small></span><select id="capB"></select></label></div>
 <div class="panel"><h3>GPU · Adreno 840</h3>
 <label class="adjust"><span>最高性能档<small id="gNow"></small></span><select id="capG"></select></label>
 <label class="adjust"><span>降低 GPU 起步频率<small>最低档与默认档调至 160 MHz</small></span><input id="idle" type="checkbox"></label>
 <p id="gpuRead" class="hint"></p></div>
 <p class="hint">左侧为驱动读数，右侧为待应用上限。监听期间会纠正被抬高的上限，系统调度和温控仍可降低频率。省电模式可能影响流畅度，重启后需重新应用。</p>
 <div id="powerFoot" class="row"><button id="normal">系统默认</button><button id="economy" class="primary">应用省电</button></div></section>
 <dialog id="sheet"''')
 h=h.replace("function page(edit){","function page(edit){").replace("$('apps').hidden=edit;","$('power').hidden=true;$('limit').classList.remove('on');$('apps').hidden=edit;")
 h=h.replace("$('reload').onclick=load;", "$('reload').onclick=()=>!$('power').hidden?power('read'):load();")
 h=h.replace("for(const id of ['save'","for(const id of ['limit','save'")
 h=h.replace("const errors={42:", """const errors={70:'当前机型或频率表未适配，未写入。',71:'若晴限频仍在运行，未写入。',72:'档位不适用，请刷新。',73:'驱动未接受设置，已尝试回退。请刷新核对。',42:""")
 h=h.replace('stamp=hash;rules=rows;', 'Eco.tap(2);stamp=hash;rules=rows;')
 h=h.replace('\nload();',"""
function setLook(){
 document.documentElement.dataset.dark=Eco.dark()?'yes':'no';
 $('theme').value=Eco.theme();$('buzz').checked=Eco.vibration()
}
setLook();
$('settings').onclick=()=>$('prefs').showModal();
$('done').onclick=()=>$('prefs').close();
$('theme').onchange=$('buzz').onchange=()=>{Eco.configure($('theme').value,$('buzz').checked);setLook();Eco.tap(1)};
document.addEventListener('click',e=>{
 const b=e.target.closest('button,select,input,textarea');if(!b||b.disabled||b.id==='buzz')return;
 Eco.tap(b.matches('[data-m],.tile,nav button,.primary')?1:0)
},true);
document.addEventListener('change',e=>{if(e.target.matches('#power select'))Eco.tap(1)});
function freq(v){return Number(v/1000).toFixed(1).replace(/\\.0$/,'')+' MHz'}
function options(id,values,defaultV,gpu=false){
 const s=$(id);s.replaceChildren();for(let v of values)s.add(new Option(gpu?(v?v+' MHz':'不限制'):freq(v),v));s.value=String(defaultV);if(!s.value)s.selectedIndex=0
}
function preset(){
 $('capA').value='2227200';$('capB').value='2438400';$('capG').value='826';$('idle').checked=true;
}
$('recommended').onclick=()=>{preset();msg('已选省电预设，点「应用省电」生效',true)};
$('limit').onclick=()=>{
 if(busy||!ready)return;
 if(dirty()){msg('请先保存或撤销纯文本修改');return}
 $('power').hidden=false;$('apps').hidden=true;$('editor').hidden=true;
 for(const e of document.querySelectorAll('nav button'))e.classList.toggle('on',e.id==='limit');
 window.scrollTo(0,0);power('read')
};
async function power(cmd){
 if(busy)return;lock(true);$('power').inert=true;msg(cmd==='read'?'读取中…':'正在写入并核对…');
 try{
 const data=(await request('power',cmd)).trim().split('\\n').map(l=>l.trim().split(/\\s+/).map(Number));
 const [[x,y,z,low,other,active],[a,b,max,min,def,level],af,bf,gf]=data;
 if(data.length!==5||!gf.length||!a||!b||gf[level]===undefined)throw Error('驱动读数不完整');
 $('policy').textContent=other?'检测到若晴':x?(active?'省电 · 监听中':'省电 · 未监听'):'系统默认';
 $('aNow').textContent='上限 '+freq(a);$('bNow').textContent='上限 '+freq(b);
 $('gNow').textContent='档位 '+gf[level]+' MHz';
 $('gpuRead').textContent='最低 '+min+' MHz · 默认 '+gf[def]+' MHz · 温控上限 '+max+' MHz';
 options('capA',af.filter(v=>v>=1324800),x||2227200);
 options('capB',bf.filter(v=>v>=1536000),y||2438400);
 options('capG',[0,...gf.filter(v=>v>=500)],x?z:826,true);$('idle').checked=x?!!low:true;
 $('normal').disabled=!x||!!other;$('economy').disabled=!!other;
 if(other)msg('其他限频服务仍在运行，已暂停写入。');
 else if(x&&!active)msg('上限已写入，监听未运行，请重新应用。');
 else if(x&&(a>x||b>y||(z&&gf[level]>z)||(low&&(min!==160||gf[def]!==160))))msg('部分设置已被系统改写，请核对读数。');
 else msg(cmd==='read'?'':x?'省电设置已应用':'已解除 EcoCore 整机限频',true);
 if(cmd!=='read')Eco.tap(2)
 }catch(e){msg(e.message);$('economy').disabled=true;$('normal').disabled=true}
 finally{$('power').inert=false;lock(false);updateBar()}
}
$('normal').onclick=()=>power('reset');
$('economy').onclick=()=>power(['apply',$('capA').value,$('capB').value,$('capG').value,$('idle').checked?1:0].join(' '));
load();""")
 assert 'id="settings"' in h and 'function setLook' in h
 h=h.replace('<button id="edit">纯文本</button>','')
 h=h.replace('<div id="mode" class="hint" style="margin:0 0 8px">等待 KernelSU 授权</div>', '<div class="row" style="margin-bottom:10px"><div id="mode" class="hint">等待 KernelSU 授权</div><button id="edit" style="flex-shrink:0;color:var(--accent);font-size:13px;padding:9px 12px">切换纯文本</button></div>')
 h=h.replace("function page(edit){","let textMode=false;function page(edit){")
 h=h.replace("$('home').classList.toggle('on',!edit);$('edit').classList.toggle('on',edit);","textMode=edit;$('home').classList.add('on');$('edit').hidden=false;$('edit').textContent=edit?'切换图标':'切换纯文本';")
 h=h.replace("$('home').onclick=()=>page(false);$('edit').onclick=()=>page(true);","$('home').onclick=()=>page(textMode);$('edit').onclick=()=>page(!textMode);")
 h=h.replace("$('power').hidden=false;$('apps').hidden=true;", "$('power').hidden=false;$('edit').hidden=true;$('apps').hidden=true;")
 assert h.count('id="edit"')==1
 return h

