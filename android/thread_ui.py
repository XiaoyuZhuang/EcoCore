def thread_ui(h):
    def sub(old,new):
        nonlocal h
        assert h.count(old)==1,old
        h=h.replace(old,new)

    sub('<div id="grid"></div>', '''<div id="policyFilter" role="group" aria-label="按调度配置筛选"></div>
<p class="hint" id="processHint" hidden>含单独设为 0–2 的子规则。点带紫色说明的卡片，只编辑该条规则。</p>
<div id="grid"></div><p class="hint" id="emptyGrid" hidden>没有匹配的应用</p>''')
    sub('</head>', '''<style>
#apps .filters{margin:11px 0 10px}
#policyFilter{display:flex;align-items:center;background:var(--card);border:1px solid var(--line);padding:3px;border-radius:21px;margin:0 0 13px;gap:2px}
#policyFilter button{flex:1 1 auto;display:flex;align-items:center;justify-content:center;gap:4px;min-width:0;padding:0 4px;height:34px;border:0;border-radius:18px;background:transparent;font-size:13px;font-weight:550;white-space:nowrap;color:var(--dim);box-shadow:none}
#policyFilter button[aria-pressed=true]{background:var(--soft);color:var(--accent);font-weight:700}
#policyFilter button[hidden]{display:none}
#policyFilter svg{height:15px;width:15px;flex:none}
#apps .modeIcon svg{color:inherit}#apps .modeIcon{display:inline-flex;align-items:center;justify-content:center}
#apps .pm-save{color:#11895b}
#apps .pm-auto{color:#4974bb}
#apps .pm-other{color:#9060ce}
#apps .pm-custom{color:#b36a13}
html[data-dark=yes] #apps .pm-save{color:#7ae0b0}
html[data-dark=yes] #apps .pm-auto{color:#92bdff}
html[data-dark=yes] #apps .pm-other{color:#c4a0ff}
html[data-dark=yes] #apps .pm-custom{color:#ffc376}
#grid .tile{min-height:0;padding:11px 3px 9px;gap:6px;border-radius:18px}
#grid .name{line-height:17px}
#grid .icon{margin:0;width:42px;height:42px}
#grid .appGlyph{position:relative;display:inline-flex}
#grid .modeIcon{position:absolute;top:-5px;right:-11px;background:var(--card);border-radius:50%;width:20px;height:20px}
#grid .modeIcon svg{width:15px;height:15px}
#grid .tile.selected .modeIcon{background:var(--soft)}
#grid .tile.selected:after{right:auto;left:4px;width:17px;height:17px;line-height:17px;font-size:12px}
@media(max-width:355px){#policyFilter button{font-size:12px;padding:0 2px;gap:2px}#policyFilter svg{width:13px;height:13px}}
#grid .tile[hidden],#grid .processName[hidden],#presets [hidden]{display:none!important}
#grid .tile:active{opacity:1;transform:none;background:var(--soft)}
#grid .icon{background:var(--sub)}
#grid .modeIcon.pm-auto{top:auto;bottom:-5px}
#grid .pm-save+.pm-other,#grid .pm-custom+.pm-other{top:auto;bottom:-5px}
#grid .processName{font-size:11px;line-height:15px;color:var(--process);width:100%;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#apps{--process:#7944b5}
html[data-dark=yes] #apps{--process:#c4a0ff}
#apps #processHint{font-size:12px;margin:-2px 3px 12px;line-height:1.5}
#presets.processEdit{grid-template-columns:repeat(2,minmax(0,1fr))}
</style></head>''')
    start=h.index('function visible(){')
    end=h.index('function updateBar()',start)
    h=h[:start]+r"""
const policyModes=[
 ['all','全部',''],
 ['save','省电','<path d="M20.8 3C17 5 12 3 7 6.6c-4.2 3-4.3 8.1-.9 11.1 3.5 3.1 9 2.1 11.6-1.8C20 12.5 19.5 7 20.8 3Z"/><path d="M3 21c2.6-4.2 6.2-7.8 11.5-11"/>'],
 ['auto','系统','<rect x="5" y="5" width="14" height="14" rx="3"/><path d="M9 2v3m6-3v3M9 19v3m6-3v3M2 9h3m-3 6h3m14-6h3m-3 6h3"/><rect x="10" y="10" width="4" height="4" rx="1"/>'],
 ['other','其他','<path d="M20.8 14.2A9 9 0 0 1 9.8 3.1a9 9 0 1 0 11 11.1Z"/>'],
 ['custom','自定义','<path d="M3 7h3m6 0h9M3 17h9m6 0h3"/><circle cx="9" cy="7" r="3"/><circle cx="15" cy="17" r="3"/>']
].map(([key,title,svg])=>({key,title,icon:svg?'<span class="modeIcon pm-'+key+'" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round">'+svg+'</svg></span>':''}));
function policyFor(v){
 return policyModes[v==='0-5'?1:v==='auto'?2:v==='0-2'?3:4]
}
let chosenPolicy='all';
const policyFilter=$('policyFilter');
policyFilter.innerHTML=policyModes.map(m=>'<button type="button" data-policy="'+m.key+'">'+m.icon+m.title+'</button>').join('');
policyFilter.onclick=e=>{
 const b=e.target.closest('button[data-policy]');
 if(!b||busy||b.dataset.policy===chosenPolicy)return;
 chosenPolicy=b.dataset.policy;
 filterChanged();
};
function splitOwner(k){return k.split(/[:{]/,1)[0]}
function subLabel(key){
 return ({'com.tencent.mm:push':'微信推送','com.coolapk.market:xg_vip_service':'酷安 · xg','com.tencent.wetype:play':'进程 · play'})[key]||key.slice(splitOwner(key).length)
}
// App cards keep their original image node across searches, saves and selection.
const appTiles=new Map();
function otherRules(){
 const groups=new Map();
 for(const [k,v] of rules){
  const pkg=splitOwner(k);
  if(pkg===k||v!=='0-2')continue;
  if(!groups.has(pkg))groups.set(pkg,[]);
  groups.get(pkg).push(k)
 }
 return groups
}
function visible(groups=otherRules()){
 const q=$('q').value.trim().toLowerCase(),sys=$('sys').checked,user=$('user').checked;
 const rows=[];
 for(const a of apps){
  if(!(a.sys?sys:user))continue;
  const terms=a.n+' '+a.p;
  if((chosenPolicy==='all'||policyFor(value(a.p)).key===chosenPolicy)&&terms.toLowerCase().includes(q))rows.push(a);
  if(chosenPolicy==='other')for(const k of groups.get(a.p)||[]){
   if((terms+' '+k+' '+subLabel(k)).toLowerCase().includes(q))rows.push({...a,p:k,owner:a.p})
  }
 }
 return rows
}
function newTile(pkg){
 const b=document.createElement('button');
 b.type='button';b.className='tile';
 b.innerHTML='<span class="appGlyph"><span class="icon"></span><span class="markers"></span></span><span class="name"></span><small class="processName" hidden></small>';
 const box=b.querySelector('.icon'),img=new Image();
 img.alt='';img.loading='lazy';img.decoding='async';
 img.onerror=()=>{
  const hue=[...pkg].reduce((h,c)=>(h*31+c.charCodeAt(0))%360,0);
  box.style.background='hsl('+hue+' 42% 40%)';
  box.textContent=Array.from(b.querySelector('.name').textContent)[0]||'?'
 };
 box.append(img);img.src='https://eco.invalid/icons/'+pkg;
 return b
}
function render(){
 const hasCustom=apps.some(a=>policyFor(value(a.p)).key==='custom');
 for(const b of policyFilter.children){
  b.hidden=b.dataset.policy==='custom'&&!hasCustom&&chosenPolicy!=='custom';
  b.setAttribute('aria-pressed',String(b.dataset.policy===chosenPolicy))
 }
 const groups=otherRules(),list=visible(groups),grid=$('grid'),used=new Set();
 const subCount=list.filter(a=>a.owner).length;
 $('count').textContent=list.length+(subCount?' 条':' 个');
 $('processHint').hidden=!subCount;
 let index=0;
 for(const a of list){
  const pkg=a.owner||a.p,key=used.has(pkg)?a.p:pkg;
  used.add(key);
  let b=appTiles.get(key);
  if(!b){b=newTile(pkg);appTiles.set(key,b)}
  if(!b.parentNode)grid.appendChild(b);
  b.style.order=String(index++);
  b.hidden=false;b.dataset.p=a.p;
  b.classList.toggle('selected',selected.has(a.p));
  const v=value(a.p),m=policyFor(v),extra=!a.owner&&groups.has(pkg)&&m.key!=='other';
  const signature=[a.n,a.p,v,extra].join('|');
  if(b._signature===signature)continue;
  b._signature=signature;
  b.querySelector('.name').textContent=a.n;
  const note=b.querySelector('.processName');
  note.hidden=!a.owner;note.textContent=a.owner?subLabel(a.p):'';
  const desc=a.n+' · '+(a.owner?a.p+' · ':'')+m.title+(v==='auto'?'调度':' '+v)+(extra?' · 含 0–2 子规则':'');
  b.setAttribute('aria-label',desc);b.title=desc+' · '+pkg;
  b.querySelector('.markers').innerHTML=m.icon+(extra?policyModes[3].icon:'')
 }
 const installed=new Set(apps.map(a=>a.p));
 for(const [key,b] of appTiles)if(!used.has(key)){
  if(!installed.has(splitOwner(key))||key!==splitOwner(key)&&!rules.has(key)){
   b.remove();appTiles.delete(key)
  }else b.hidden=true
 }
 $('emptyGrid').hidden=!!list.length;updateBar()
}

"""+h[end:]
    sub('<p class="hint">标签按核心范围显示。','<p class="hint" id="editHint">标签按核心范围显示。')
    sub("targets=t;const one=t.length===1,a=apps.find(x=>x.p===t[0]);",r"""
 targets=t;
 const one=t.length===1,a=apps.find(x=>x.p===splitOwner(t[0]));
 const partial=t.some(k=>splitOwner(k)!==k);
 $('presets').classList.toggle('processEdit',partial);
 for(const b of tiles)if(b.dataset.m==='auto')b.hidden=partial;
 $('editHint').textContent=partial?'只修改所选规则。子规则恢复默认后会被删除，应用主进程配置不变。':'选「系统」后交还调度。独立的子进程和线程规则会保留。';
 if(partial){
  $('title').textContent=one?a.n+' · 子规则':'批量设置 · '+t.length+' 条规则';
  $('desc').textContent=one?t[0]:'仅修改下列规则';
  $('custom').value=one?value(t[0]):'';highlight();$('jump').hidden=!one;
  $('more').textContent=one?'主进程 · '+(value(a.p)==='auto'?'系统调度':value(a.p)):t.join('\n');
  $('err').textContent='';$('sheet').showModal();return
 }
""")
    sub("let v=$('custom').value.trim();","""let v=$('custom').value.trim();
 if(v==='auto'&&targets.some(k=>splitOwner(k)!==k)){
  $('err').textContent='子规则请使用「恢复默认」或输入核心范围';return
 }""")
    sub("按各应用的默认策略恢复，核心服务保留系统调度。","保存后恢复所选项的默认策略，所选子规则会被移除。")
    return h

