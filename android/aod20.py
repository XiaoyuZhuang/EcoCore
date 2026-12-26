def aod20(h):
    h = h.replace('<div id="standbyPane">', '''<div id="standbyPane"><div class="panel" id="aodPanel">
 <h3>息屏显示</h3>
 <label class="adjust"><span>定时暂停<small id="aodWhen">23:00 暂停，次日 09:00 恢复</small></span><input type="checkbox" id="aodEnabled"></label>
 <p class="hint">按本机时间每天生效。深睡时等自然唤醒再切换；暂停期间手动恢复后，本时段保持开启。</p>
 <div class="pair" id="aodTime">
  <label class="adjust"><span>暂停时间<small>到点置为 0</small></span><input type="time" id="aodStart" value="23:00" step="60"></label>
  <label class="adjust"><span>恢复时间<small>到点恢复为 1</small></span><input type="time" id="aodEnd" value="09:00" step="60"></label>
 </div>
 <p class="hint">暂停时把勾选的参数设为 0，恢复时设回 1。可只选一个，也可都选：</p>
 <div id="aodKeys" role="group" aria-label="暂停时置 0 的参数">
  <button type="button" data-key="1" aria-pressed="false"><b>aod_display_<wbr>mode</b><small>全屏 AOD 模式<br>置 0：只显示约 15 秒</small></button>
  <button type="button" data-key="2" aria-pressed="false"><b>aod_switch</b><small>息屏显示总开关<br>置 0：直接黑屏</small></button>
 </div>
 <p class="hint" id="aodErr" role="alert"></p>
 <button id="aodSave" class="primary">保存定时设置</button>
 <div class="row"><span class="hint" id="aodValue" role="status"></span><button id="aodRestore">手动恢复为 1</button></div>
 </div>''', 1)
    h = h.replace("dozeRead();setDoze();", "dozeRead();setDoze();readAod();")
    h = h.replace("dozeRead();setDoze()};", "dozeRead();setDoze();readAod()};", 1)
    h = h.replace('</style>', '''
#aodTime{margin:2px 0 4px}
#aodTime .adjust{gap:6px}
#aodPanel input[type=time]{font:inherit;font-weight:650;font-size:clamp(14px,4vw,18px);color:var(--accent);background:transparent;border:0;border-top:1px solid var(--line);border-radius:0;padding:8px 0 0;width:100%;min-width:0;font-variant-numeric:tabular-nums}
#aodKeys{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;margin:10px 0 12px}
#aodPanel #aodKeys button{display:flex;flex-direction:column;align-items:flex-start;gap:7px;text-align:left;padding:13px;border-radius:19px;background:var(--sub);color:var(--fg);font-weight:600;min-height:92px;position:relative;box-shadow:none;border:0;line-height:1.35}
#aodPanel #aodKeys button b{font:650 13px/1.3 ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:-.2px;overflow-wrap:anywhere}
#aodPanel #aodKeys button small{font-size:11px;font-weight:400;line-height:1.5;color:var(--dim);margin-top:auto}
#aodPanel #aodKeys button[aria-pressed=true]{background:var(--soft);color:var(--accent);box-shadow:inset 0 0 0 2px var(--accent)}
#aodPanel #aodKeys button[aria-pressed=true] small{color:var(--accent)}
#aodPanel #aodSave{width:100%;margin:2px 0 8px}
#aodErr{color:#dc634b;margin:4px 0 8px}
#aodErr:empty{display:none}
#aodValue{flex:1;min-width:0;overflow-wrap:anywhere}
#aodRestore{flex-shrink:0}
@media(max-width:340px){#aodKeys{gap:8px}#aodPanel #aodKeys button{padding:11px}}
</style>''', 1)
    return h.replace('\nload();', r'''
let aod={enabled:false,period:'day',start:'23:00',end:'09:00',mask:3,mode:'1',sw:'1'};
function aodWhen(s,e){
 const n=t=>{const [h,m]=t.split(':').map(Number);return h*60+m};
 return n(e)<=n(s)?`${s} 暂停，次日 ${e} 恢复`:`${s} 暂停，当日 ${e} 恢复`;
}
function aodMask(m){for(const b of $('aodKeys').children)b.setAttribute('aria-pressed',String((m&+b.dataset.key)!==0))}
function aodChecked(){let m=0;for(const b of $('aodKeys').children)if(b.getAttribute('aria-pressed')==='true')m+=+b.dataset.key;return m}
function renderAod(){
 $('aodEnabled').checked=aod.enabled;
 $('aodStart').value=aod.start;$('aodEnd').value=aod.end;
 aodMask(aod.mask);
 $('aodWhen').textContent=aodWhen(aod.start,aod.end);
 $('aodValue').textContent=`当前 aod_display_mode=${aod.mode} · aod_switch=${aod.sw}`;
 $('aodRestore').disabled=aod.mode!=='0'&&aod.sw!=='0';
}
async function readAod(cmd='read'){
 const panel=$('aodPanel'),toggle=$('aodEnabled'),was=toggle.checked;
 panel.inert=true;$('aodErr').textContent='';
 try{
  const v=(await request('aod',cmd)).trim().split(/\s+/);
  if(v.length<7)throw Error('无法读取息屏显示设置');
  aod={enabled:v[0]==='1',period:v[1],start:v[2],end:v[3],mask:+v[4],mode:v[5],sw:v[6]};
  renderAod();
  if(cmd!=='read')Eco.tap(2);
 }catch(e){
  if(cmd==='on')toggle.checked=false;else if(cmd==='off')toggle.checked=true;else toggle.checked=was;
  $('aodErr').textContent=e.message||e;
 }
 finally{panel.inert=false}
}
$('aodEnabled').onchange=()=>readAod($('aodEnabled').checked?'on':'off');
$('aodRestore').onclick=()=>readAod('restore');
for(const b of $('aodKeys').children)b.onclick=()=>{
 b.setAttribute('aria-pressed',String(b.getAttribute('aria-pressed')!=='true'));
 Eco.tap(1);
};
$('aodTime').oninput=()=>{
 const s=$('aodStart').value.slice(0,5),e=$('aodEnd').value.slice(0,5);
 if(s&&e)$('aodWhen').textContent=aodWhen(s,e);
};
$('aodSave').onclick=()=>{
 const s=($('aodStart').value||'').slice(0,5),e=($('aodEnd').value||'').slice(0,5),m=aodChecked();
 const err=t=>{$('aodErr').textContent=t};
 const re=/^([01][0-9]|2[0-3]):[0-5][0-9]$/;
 if(!re.test(s)||!re.test(e))return err('请选择完整的暂停与恢复时间');
 if(s===e)return err('暂停时间与恢复时间不能相同');
 if(!m)return err('请至少勾选一个要设为 0 的参数');
 readAod('save '+s+' '+e+' '+m);
};
load();''')
