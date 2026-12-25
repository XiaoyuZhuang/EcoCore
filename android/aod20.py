def aod20(h):
    h = h.replace('<div id="standbyPane">', '''<div id="standbyPane"><div class="panel" id="aodPanel">
 <h3>息屏显示</h3>
 <label class="adjust"><span>夜间暂停<small>23:00 暂停，次日 09:00 恢复</small></span><input type="checkbox" id="aodEnabled"></label>
 <p class="hint">深睡时等自然唤醒再切换。夜间手动恢复后，本时段保持开启。</p>
 <div class="row"><span class="hint" id="aodValue" role="status"></span><button id="aodRestore">手动设为 1</button></div>
 </div>''', 1)
    h = h.replace("dozeRead();setDoze();", "dozeRead();setDoze();readAod();")
    h = h.replace("dozeRead();setDoze()};", "dozeRead();setDoze();readAod()};")
    return h.replace('\nload();', r'''
async function readAod(cmd='read'){
 const panel=$('aodPanel'), toggle=$('aodEnabled'), status=$('aodValue');
 const was=toggle.checked;
 panel.inert=true;
 try{
  const [enabled,value]=(await request('aod',cmd)).trim().split(/\s+/);
  if(!value)throw Error('无法读取息屏显示参数');
  toggle.checked=enabled==='1';
  status.textContent='当前参数 '+value;
  if(cmd!=='read')Eco.tap(2);
 }catch(e){toggle.checked=cmd==='on'?false:cmd==='off'?true:was;status.textContent=e.message}
 finally{panel.inert=false}
}
$('aodEnabled').onchange=()=>readAod($('aodEnabled').checked?'on':'off');
$('aodRestore').onclick=()=>readAod('restore');
load();''')

