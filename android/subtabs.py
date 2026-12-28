def subtabs(h):
    def replace(a,b):
        nonlocal h
        assert h.count(a)==1,a
        h=h.replace(a,b)
    replace('<div id="freqPane">','<div id="subTabs" role="group" aria-label="功能分类"></div><div id="freqPane">')
    for title,key in [('动态刷新率','refreshGroup'),('息屏限频','sleepCapGroup')]:
        a='<div class="panel"><h3>'+title
        replace(a,a.replace('class=',f'id="{key}" class='))
    for title,key in [('Doze 待机','dozeGroup'),('唤醒锁','wakeGroup')]:
        a='<div class="panel"><div class="row"><h3>'+title
        replace(a,a.replace('class=',f'id="{key}" class='))
    replace('<div class="row"><h2>性能压制','<div id="pressureGroup"><div class="row"><h2>性能压制')
    replace('<p class="hint" id="pInfo"></p>','<p class="hint" id="pInfo"></p></div><div id="capsGroup">')
    replace('<div class="panel" id="touchBoost"','</div><div class="panel" id="touchBoost"')
    replace('<p class="hint">所有应用共用上限。','<p id="capHint" class="hint">所有应用共用上限。')
    replace('</head>','''<style>
#subTabs{position:sticky;top:6px;z-index:3;display:flex;align-items:stretch;
 padding:4px;gap:2px;background:var(--card);box-shadow:var(--lift);
 border:1px solid var(--line);border-radius:19px;margin:4px 0 16px}
#subTabs button{flex:1 1 0;min-width:0;margin:0;border:0;box-shadow:none;padding:0 2px;
 transition:transform .12s;min-height:42px;line-height:1.25;font-size:clamp(12px,3.45vw,15px);font-weight:550;
 border-radius:15px;color:var(--dim);background:transparent;white-space:nowrap}
#subTabs button[aria-pressed=true]{background:var(--soft);color:var(--accent);font-weight:700;box-shadow:inset 0 0 0 1px var(--green)}
#subTabs button:focus-visible{outline:2px solid var(--green);outline-offset:-2px}
#subTabs button:active{opacity:.72}
#pressureGroup>.row:first-child{display:none}#freqPane>.row:first-child{flex-wrap:wrap;gap:6px}#power .subInactive{display:none!important}
@media(max-width:335px){#subTabs{gap:0;padding:3px}#subTabs button{font-size:11px}}
</style></head>''')
    replace("let activePane='limit';","""let activePane='limit';
const subPages={
 limit:[['性能压制','pressureGroup'],['限制频率','capsGroup','capHint'],['触摸响应','touchBoost']],
 dynamic:[['刷新率','refreshGroup'],['亮度调节','dimCard'],['分辨率','renderCard'],['强制深色','darkCard']],
 standby:[['息屏显示','aodPanel'],['息屏限频','sleepCapGroup'],['Doze 待机','dozeGroup'],['唤醒锁','wakeGroup']]
};
const subChoice={limit:0,dynamic:0,standby:0};
function mountSubTabs(page){
 const bar=$('subTabs'), groups=subPages[page];
 bar.hidden=!groups;
 bar.replaceChildren();
 if(!groups)return;
 function select(index){
  subChoice[page]=index;
  if(page==='limit')document.querySelector('#freqPane>.row h2').textContent=['性能压制 · 亮屏大核','整机限频','整机限频'][index];
  groups.forEach((group,i)=>{
   bar.children[i].setAttribute('aria-pressed',String(i===index));
   for(const id of group.slice(1))$(id).classList.toggle('subInactive',i!==index)
  });
 }
 groups.forEach(([label,...ids],i)=>{
  const button=document.createElement('button');
  button.type='button';button.textContent=label;
  button.setAttribute('aria-controls',ids.join(' '));
  button.onclick=()=>{
   select(i);
   window.scrollTo(0,0)
  };
  bar.append(button)
 });
 select(subChoice[page])
}
mountSubTabs(activePane);""")
    replace(' activePane=tab;', ' activePane=tab;mountSubTabs(tab);')
    return h
