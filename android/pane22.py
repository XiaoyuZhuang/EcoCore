"""Cache every pane's last reading so opening a tab paints instantly.

The Java bridge uses a single-thread executor: every request() (root shell) is
serialised. Without this cache each tab shows an empty/"核对中" pane until its
command reaches the front of the queue. Now each pane renders the last known
reading immediately and refreshes in the background.
"""
import re


def pane22(h):
    def sub(a, b, n=1):
        nonlocal h
        assert h.count(a) == n, (a[:80], h.count(a))
        h = h.replace(a, b)

    # 1) Shared pane cache, loaded as soon as the script runs (file read, no su).
    sub('let cached=null;', """const paneReady=request('paneCacheRead').then(s=>{try{return JSON.parse(s)||{}}catch{return {}}}).catch(()=>({}));
let paneCache={};paneReady.then(c=>{paneCache=c});
function panePut(k,v){if(paneCache[k]===v)return;paneCache[k]=v;request('paneCacheWrite',JSON.stringify(paneCache)).catch(()=>{})}
let cached=null;""")

    # 2a) Don't paint the cached list twice on a warm start.
    sub("    if(c&&c.key){displayList(c.listing,c.labels,c.data);cached=c;ready=false}",
        "    if(c&&c.key){cached=c;ready=false}")

    # 2) Quick path on a warm start: let the UI go as soon as connect() is done,
    #    verify the package-list key in the background instead of blocking.
    sub("""  const state=await request('listState'),cut=state.indexOf('\\n'),key=state.slice(0,cut),data=state.slice(cut+1);
  if(warm&&key&&cached?.key===key){
   if(cached.data!==data){
    displayList(cached.listing,cached.labels,data);cached.data=data;remember()
   }
   ready=true;msg(notice||'');return
  }
""", """  if(warm&&cached?.key){
   if(!ready)displayList(cached.listing,cached.labels,cached.data);
   ready=true;msg(notice||'');
   request('listState').then(state=>{
    const cut=state.indexOf('\\n'),key=state.slice(0,cut),data=state.slice(cut+1);
    if(key!==cached.key){load(false);return}
    if(cached.data!==data){displayList(cached.listing,cached.labels,data);cached.data=data;remember()}
   }).catch(()=>{});
   return
  }
  const state=await request('listState'),cut=state.indexOf('\\n'),key=state.slice(0,cut),data=state.slice(cut+1);
""")

    # 3) device(): split rendering from the request, warm from cache first.
    i = h.index('async function device(cmd){')
    j = h.index('function previewHz(){', i)
    old = h[i:j]
    body = old[old.index('  if(cmd===\'locks\')'):old.index(' }catch(e){')]
    body = body.replace("  if(cmd==='locks')", " if(cmd==='locks')")
    # drop the result acquisition line and the trailing tap (handled by caller)
    body = body.replace("  const result=(await request('device',cmd)).trim();\n", '')
    body = body.replace(" if(cmd!=='read')Eco.tap(2)\n", '')
    h = h[:i] + """let deviceToken=0;
function showDevice(result,cmd){
 const note=$(activePane==='dynamic'?'hzMsg':'deviceMsg');
""" + body + """}
async function device(cmd){
 const box=$('device'),note=$(activePane==='dynamic'?'hzMsg':'deviceMsg');
 const token=++deviceToken;
 let warm=false;
 if(cmd==='read'){
  await paneReady;
  if(token!==deviceToken)return;
  if(paneCache.device)try{showDevice(paneCache.device,'read');warm=true}catch{}
 }
 if(!warm){box.inert=true;note.textContent='核对中…'}
 try{
  const result=(await request('device',cmd)).trim();
  if(token!==deviceToken)return;
  showDevice(result,cmd);
  if(cmd!=='locks')panePut('device',result);
  if(cmd!=='read'&&cmd!=='locks')Eco.tap(2)
 }catch(e){if(token!==deviceToken)return;if(cmd!=='read'&&cmd!=='locks')await device('read');note.textContent=e.message;msg(e.message)}
 finally{if(!warm&&token===deviceToken)box.inert=false}
}
""" + h[j:]

    # 4) network(): same treatment.
    i = h.index('async function network(cmd){')
    j = h.index("$('allow').onclick=", i)
    old = h[i:j]
    body = old[old.index('  const [on,p,s'):old.index(' }catch(e){')]
    body = body.replace("  const [on,p,s,phase,left,count,method,detail]=(await request('super',cmd)).trim().split(/\\s+/);\n", '')
    body = body.replace("  if(!phase)throw Error('未能读取联网策略');\n", '')
    body = body.replace("  if(cmd!=='read')Eco.tap(2)\n", '')
    h = h[:i] + """let networkToken=0;
function showNetwork(result,cmd){
 const [on,p,s,phase,left,count,method,detail]=result.trim().split(/\\s+/);
 if(!phase)throw Error('未能读取联网策略');
""" + body + """}
async function network(cmd){
 const box=$('netPanel');
 const token=++networkToken;
 let warm=false;
 if(cmd==='read'){
  await paneReady;
  if(token!==networkToken)return;
  if(paneCache.network)try{showNetwork(paneCache.network,'read');warm=true}catch{}
 }
 if(!warm)box.inert=true;
 try{
  const result=(await request('super',cmd)).trim();
  if(token!==networkToken)return;
  showNetwork(result,cmd);panePut('network',result);
  if(cmd!=='read')Eco.tap(2)
 }catch(e){if(token!==networkToken)return;if(cmd!=='read')await network('read');$('netState').textContent=e.message}
 finally{if(!warm&&token===networkToken)box.inert=false}
}
""" + h[j:]

    # 5) Standby pane: doze / sleepMode / aod readings.
    i = h.index('async function dozeRead(){')
    j = h.index("$('dozeRead').onclick=", i)
    h = h[:i] + """function showDoze(v){
 const [d,l,c]=v.trim().split(/\\s+/);
 const labels={ACTIVE:'活动',IDLE:'已进入',IDLE_MAINTENANCE:'维护窗口',INACTIVE:'等待',IDLE_PENDING:'准备进入',SENSING:'检测静止',LOCATING:'定位',WAITING_FOR_NETWORK:'等待联网'};
 $('dozeState').textContent='深度 · '+(labels[d]||d)+'　轻度 · '+(labels[l]||l)+'　'+(c==='true'?'充电中':'未充电')
}
async function dozeRead(){
 await paneReady;if(paneCache.doze)showDoze(paneCache.doze);
 try{const v=await request('doze');showDoze(v);panePut('doze',v)}
 catch(e){$('dozeState').textContent=e.message}
}
""" + h[j:]

    i = h.index('async function setDoze(m,t){')
    j = h.index("$('sleep').onclick=", i)
    h = h[:i] + """function showSleep(v){
 const [mode,delay,phase]=v.trim().split(/\\s+/);
 if(!phase)throw Error('待机状态不完整');
 idleMode=Number(mode);seconds=Number(delay);
 $('sleep').textContent=['系统','温和','激进'][idleMode]+' ›';
 const detail={waiting:'等待断电息屏',countdown:'倒计时中',entered:'上次已进入，强制标记已解除',system:'上次系统已自行进入',denied:'上次请求被拒，请检查近期闹钟',error:'监听未运行，请重新保存'};
 $('idleDetail').textContent=idleMode===2?seconds+' 秒 · '+(detail[phase]||phase):idleMode===1?'两段各 20 秒，保留系统检测与调度窗口':'使用 Android 原有策略';
}
async function setDoze(m,t){
 const b=$('sleep');
 if(m===undefined){await paneReady;if(paneCache.sleepMode)try{showSleep(paneCache.sleepMode)}catch{}}
 b.disabled=true;
 try{
  const v=(await request('sleepMode',m===undefined?'read':'set '+m+' '+t)).trim();
  showSleep(v);panePut('sleepMode',v);
  if(m!==undefined){msg('待机模式已保存',true);Eco.tap(2);dozeRead()}
 }catch(e){$('idleDetail').textContent=e.message;msg(e.message)}
 finally{b.disabled=false}
}
""" + h[j:]

    sub("""async function readAod(cmd='read'){
 const panel=$('aodPanel'),toggle=$('aodEnabled'),was=toggle.checked;
 panel.inert=true;$('aodErr').textContent='';
 try{
  const v=(await request('aod',cmd)).trim().split(/\\s+/);
""", """async function readAod(cmd='read'){
 const panel=$('aodPanel'),toggle=$('aodEnabled'),was=toggle.checked;
 if(cmd==='read'){
  await paneReady;
  if(paneCache.aod)try{const v=paneCache.aod.trim().split(/\\s+/);if(v.length>=7){aod={enabled:v[0]==='1',period:v[1],start:v[2],end:v[3],mask:+v[4],mode:v[5],sw:v[6]};renderAod()}}catch{}
 }
 panel.inert=true;$('aodErr').textContent='';
 try{
  const text=(await request('aod',cmd)).trim();
  const v=text.split(/\\s+/);
  if(v.length>=7)panePut('aod',text);
""")

    # 6) power(): already has a limits file cache; warm from pane cache too so
    #    the first cold start shows real numbers before its su command runs.
    sub("   if(!limitRaw)limitRaw=await request('powerCacheRead').catch(()=>'');",
        "   if(!limitRaw)limitRaw=await request('powerCacheRead').catch(()=>'');\n   if(!limitRaw){await paneReady;limitRaw=paneCache.limits||''}")
    sub("  if(limitRaw!==raw){limitRaw=raw;request('powerCacheWrite',raw).catch(()=>{})}",
        "  if(limitRaw!==raw){limitRaw=raw;request('powerCacheWrite',raw).catch(()=>{});panePut('limits',raw)}")
    sub("function setMaster(mode){if(mode!=='standalone'){limitTime=0;limitToken++;limitRaw='';request('powerCacheWrite','').catch(()=>{})}",
        "function setMaster(mode){if(mode!=='standalone'){limitTime=0;limitToken++;limitRaw='';paneCache={};request('paneCacheWrite','').catch(()=>{});request('powerCacheWrite','').catch(()=>{})}")
    return h
