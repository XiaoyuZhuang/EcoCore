def decorateIdle(h):
 h=h.replace('快速深度待机与白名单<small>断电息屏后两段等待各 20 秒，仍需系统判断静止等条件。可能延迟推送，卸载前请关闭。','待机模式与白名单<small id="idleDetail">读取中…')
 h=h.replace('系统决定何时进入待机，收到消息不能单独证明尚未休眠。快速待机可独立开启。','待机与间歇联网独立。激进模式仅本次开机有效，卸载前请切回系统默认。')
 h=h.replace("$('sleep').textContent=(d==='1'?'已开启':'未开启')+' ›';$('sleep').dataset.enabled=d;","")
 h=h.replace("$('sleep').onclick=()=>Eco.standbyPage($('sleep').dataset.enabled==='1');",r'''
let idleMode=0,seconds=20;
async function setDoze(m,t){
 const b=$('sleep');b.disabled=true;
 try{
  const [mode,delay,phase]=(await request('sleepMode',m===undefined?'read':'set '+m+' '+t)).trim().split(/\s+/);
  if(!phase)throw Error('待机状态不完整');
  idleMode=Number(mode);seconds=Number(delay);
  b.textContent=['系统','温和','激进'][idleMode]+' ›';
  const detail={waiting:'等待断电息屏',countdown:'倒计时中',entered:'上次已进入，强制标记已解除',system:'上次系统已自行进入',denied:'上次请求被拒，请检查近期闹钟',error:'监听未运行，请重新保存'};
  $('idleDetail').textContent=idleMode===2?seconds+' 秒 · '+(detail[phase]||phase):idleMode===1?'两段各 20 秒，保留系统检测与调度窗口':'使用 Android 原有策略';
  if(m!==undefined){msg('待机模式已保存',true);Eco.tap(2);dozeRead()}
 }catch(e){$('idleDetail').textContent=e.message;msg(e.message)}
 finally{b.disabled=false}
}
$('sleep').onclick=()=>Eco.standbyPage(idleMode,seconds);
''')
 h=h.replace("$('dozeRead').onclick=dozeRead;","$('dozeRead').onclick=()=>{dozeRead();setDoze()};").replace("if(activePane==='standby'){dozeRead();","if(activePane==='standby'){dozeRead();setDoze();")
 return h

