"""AOD timer settings take effect immediately: hide the save button and
auto-submit the time / parameter-mask changes with a short debounce.
"""
def aod24(h):
    def sub(a, b, n=1):
        nonlocal h
        assert h.count(a) == n, (a[:90], h.count(a))
        h = h.replace(a, b)

    # Keep the button in the DOM (readers use its onclick) but hidden.
    sub('<button id="aodSave" class="primary">保存定时设置</button>',
        '<button id="aodSave" class="primary" hidden>保存定时设置</button>')
    sub('<p class="hint">暂停时把勾选的参数设为 0，恢复时设回 1。可只选一个，也可都选：</p>',
        '<p class="hint">暂停时把勾选的参数设为 0，恢复时设回 1。可只选一个，也可都选；调整后自动生效：</p>')

    # Auto-save must not lock the whole panel (would interrupt typing) nor
    # re-render every control (would overwrite an edit in progress).
    sub(""" panel.inert=true;$('aodErr').textContent='';
 try{
  const text=(await request('aod',cmd)).trim();""",
        """ const auto=cmd.startsWith('save ');
 if(!auto)panel.inert=true;$('aodErr').textContent='';
 try{
  const text=(await request('aod',cmd)).trim();""")
    sub("""  aod={enabled:v[0]==='1',period:v[1],start:v[2],end:v[3],mask:+v[4],mode:v[5],sw:v[6]};
  renderAod();
  if(cmd!=='read')Eco.tap(2);
 }catch(e){
  if(cmd==='on')toggle.checked=false;else if(cmd==='off')toggle.checked=true;else toggle.checked=was;
  $('aodErr').textContent=e.message||e;
 }
 finally{panel.inert=false}
}""",
        """  aod={enabled:v[0]==='1',period:v[1],start:v[2],end:v[3],mask:+v[4],mode:v[5],sw:v[6]};
  if(auto){
   $('aodWhen').textContent=aodWhen(aod.start,aod.end);
   $('aodValue').textContent='已自动生效 · 当前 aod_display_mode='+aod.mode+' · aod_switch='+aod.sw;
   clearTimeout(aodToast);
   aodToast=setTimeout(()=>{$('aodValue').textContent='当前 aod_display_mode='+aod.mode+' · aod_switch='+aod.sw},1800)
  }else renderAod();
  if(cmd!=='read')Eco.tap(2);
 }catch(e){
  if(auto){$('aodErr').textContent=e.message||e;return}
  if(cmd==='on')toggle.checked=false;else if(cmd==='off')toggle.checked=true;else toggle.checked=was;
  $('aodErr').textContent=e.message||e;
 }
 finally{if(!auto)panel.inert=false}
}""")

    # Flush a pending edit before an on/off/restore so it is not lost.
    sub("$('aodEnabled').onchange=()=>readAod($('aodEnabled').checked?'on':'off');",
        "$('aodEnabled').onchange=()=>{flushAod();readAod($('aodEnabled').checked?'on':'off')};")
    sub("$('aodRestore').onclick=()=>readAod('restore');",
        "$('aodRestore').onclick=()=>{flushAod();readAod('restore')};")
    sub(""" b.setAttribute('aria-pressed',String(b.getAttribute('aria-pressed')!=='true'));
 Eco.tap(1);
};""",
        """ b.setAttribute('aria-pressed',String(b.getAttribute('aria-pressed')!=='true'));
 Eco.tap(1);queueAod();
};""")
    sub("""$('aodTime').oninput=()=>{
 const s=$('aodStart').value.slice(0,5),e=$('aodEnd').value.slice(0,5);
 if(s&&e)$('aodWhen').textContent=aodWhen(s,e);
};""",
        """$('aodTime').oninput=()=>{
 const s=$('aodStart').value.slice(0,5),e=$('aodEnd').value.slice(0,5);
 if(s&&e)$('aodWhen').textContent=aodWhen(s,e);
 queueAod();
};""")

    # Debounced submit: time pickers fire several input events, so wait a beat.
    sub("""$('aodSave').onclick=()=>{""",
        """let aodTimer=0,aodToast=0;
function submitAod(){$('aodSave').onclick()}
function queueAod(){clearTimeout(aodTimer);aodTimer=setTimeout(submitAod,450)}
function flushAod(){if(aodTimer){clearTimeout(aodTimer);aodTimer=0;submitAod()}}
$('aodSave').onclick=()=>{""")
    return h
