def durations(h):
    def sub(a, b):
        nonlocal h
        assert a in h, a
        h=h.replace(a,b)
    sub('<option value="">选择时长</option><option value="0">关闭</option>', '<option value="">读取中</option><option value="0">0 ms</option>')
    for n in (10,20,30,40,60,80,100):
        sub(f'value="{n}">{n} 毫秒</option>',f'value="{n}">{n} ms</option>')
    sub("level,delay,offA,offB,idleG,high='0',low='60'", "level,delay,offA,offB,idleG,high='0',low='60',inputMax=ms")
    sub("$('ms').textContent='当前 '+ms+' 毫秒';$('restoreInput').disabled=owned!=='1';$('input').value='';",
        """$('restoreInput').disabled=owned!=='1';
  $('input').disabled=!Number.isInteger(+ms)||!Number.isInteger(+inputMax);
  $('ms').textContent=$('input').disabled?'无法读取设备参数':+ms===0?'触摸提速已关闭':'设备原值 '+inputMax+' ms';
  if(!$('input').disabled){
   $('input').dataset.max=inputMax;
   for(const o of $('input').options)if(o.value!==''&&o.value!=='reset')o.disabled=+o.value>+inputMax;
   setDuration('input',ms)
  }""")
    sub("$('pDelay').value=String(delay)", "setDuration('pDelay',delay)")
    sub("$('delay').value=delay;", "setDuration('delay',delay);")
    sub("$('period').value=p;$('windowS').value=s;", "setDuration('period',p);setDuration('windowS',s);")
    sub("const sec=Number($('period').value)*60,len=", "const sec=periodSeconds($('period').value),len=")
    sub("$('cycle').textContent=sec>len?", "$('netSave').disabled=sec<=len;$('cycle').textContent=sec>len?")
    sub("function chooseEco(id,i){",r'''function periodSeconds(value){
 return value.endsWith('s')?Number(value.slice(0,-1)):Number(value)*60
}
function setDuration(id,raw){
 const s=$(id), value=String(raw);
 for(const o of [...s.options])if(o.dataset.extra)o.remove();
 if(![...s.options].some(o=>o.value===value)){
  const label=id==='input'?value+' ms':id==='pDelay'?(+value/1000)+' 秒':
   id==='period'?(value.endsWith('s')?periodSeconds(value)+' 秒':value+' 分钟'):value+' 秒';
  const opt=new Option(label,value);opt.dataset.extra='1';
  s.add(opt,id==='input'?$('restoreInput'):null)
 }
 s.value=value;
}
function customDuration(id,n){
 const s=$(id);
 if(!s||s.disabled||!Number.isSafeInteger(n))return;
 // Native duration editor returns milliseconds for fractional seconds.
 const value=id==='delay'?n/1000:id==='period'?(n%60?n+'s':n/60):n;
 setDuration(id,value);
 s.dispatchEvent(new Event('change',{bubbles:true}))
}
function chooseEco(id,i){''')
    sub("Eco.pick(id,name,JSON.stringify([...s.options].map(o=>({label:o.text,skip:o.disabled||o.value===''}))),s.selectedIndex)",
        """Eco.pick(id,name,JSON.stringify([...s.options].map(o=>({label:o.text,skip:o.disabled||o.value==='',value:o.value,max:s.dataset.max||''}))),s.selectedIndex)""")
    sub('</style>', '''
html[data-dark=yes]{
 --card:#1c211f;--sub:#2b332f;--line:#414b46;--nav:#202623;
 --fg:#f7fbf9;--dim:#bdc9c2;--soft:#1b4938;--accent:#88efbb;
 --gold:#523711;--game:#ffda8e;--purple:#43355e;--other:#dfcfff
}
html[data-dark=yes] :is(.panel,.modes button,.tile,dialog,header nav,#multi,#q,#find,#edit,#next,#text,#powerFoot #normal,header #settings,header #reload){
 box-shadow:inset 0 0 0 1px #ffffff1b
}
html[data-dark=yes] .pair .adjust,html[data-dark=yes] #power .adjust:not(.pair .adjust) .pick select,html[data-dark=yes] #prefs .pick select{
 box-shadow:inset 0 0 0 1px #ffffff14
}
html[data-dark=yes] .modes button[aria-pressed=true]{
 background:linear-gradient(130deg,#277d59,#145539);
 box-shadow:inset 0 0 0 1.5px #79e8aa
}
html[data-dark=yes] #grid .tile.selected{box-shadow:inset 0 0 0 2px var(--accent)}
html[data-dark=yes] header nav{box-shadow:inset 0 0 0 1px #ffffff26,0 7px 0 4px #000,0 0 19px #000a}
html[data-dark=yes] #power input[type=checkbox]:not(:checked),html[data-dark=yes] #prefs input[type=checkbox]:not(:checked),html[data-dark=yes] #master[aria-checked=false]:before{background:#525c57}
html[data-dark=yes] .tag.auto{background:#343b38;color:#d5dfda}
html[data-dark=yes] .filters label:not(:has(:checked)){background:var(--card)}
html[data-dark=yes] .pair .adjust:has(:checked){box-shadow:inset 0 0 0 1px #50b28777}
</style>''')
    return h
