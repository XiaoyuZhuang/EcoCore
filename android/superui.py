def integrate(h):
 h=h.replace('</style>','''#power .pick,#prefs .pick{position:relative;display:inline-flex;min-width:0;max-width:55%;flex-shrink:0}
 #power .pick select,#prefs .pick select{max-width:100%;pointer-events:none;font-size:13px;appearance:none;padding:10px 26px 10px 12px}
 .pick button{position:absolute;inset:0;background:transparent!important;border:0!important;padding:0 9px;text-align:right;color:var(--accent);font-size:13px}
 #netState{color:var(--accent);font-size:13px}#netPanel .row{flex-wrap:wrap}
 </style>''')
 h=h.replace('<div id="device">','''<div class="panel" id="netPanel">
 <h3>超级省电</h3>
 <label class="adjust"><span>亮屏间歇联网<small>仅限制普通后台应用对外联网。前台、前台服务、系统应用和 Doze 白名单放行。</small></span><input id="superOn" type="checkbox"></label>
 <label class="adjust"><span>后台限制方式</span><select id="superMethod"><option value="0">仅限制联网</option><option value="1">冻结后台</option></select></label>
 <p class="hint">冻结后台在限制期间持续检查已缓存的进程。前台、前台服务、播放音频、定位中的应用及白名单会豁免。</p>
 <label class="adjust"><span>释放间隔<small>两次开放开始之间的时间</small></span><select id="period"></select></label>
 <label class="adjust"><span>每次释放时长</span><select id="windowS"></select></label>
 <p class="hint" id="cycle"></p>
 <p class="hint">息屏后交回系统，不主动唤醒。消息、下载和同步可能延迟，放行期间不保证送达。</p>
 <div class="row"><button id="allow">共用白名单</button><button id="netSave" class="primary">保存周期</button></div>
 <p id="netState" role="status"></p></div><div id="device">''')
 h=h.replace("finally{await device('read');","finally{await device('read');await network('read');")
 h=h.replace('const errors={',"const errors={76:'后台策略未正常运行，请关闭并刷新核对。',77:'释放时长必须小于间隔。',")
 return h.replace('\nload();',r'''
const periods=[1,2,3,5,10,15,20,30,45,60],windows=[10,15,20,30,45,60,90,120,180,300];
$('period').replaceChildren(...periods.map(x=>new Option(x+' 分钟',x)));
$('windowS').replaceChildren(...windows.map(x=>new Option(x+' 秒',x)));
function showCycle(){
 const sec=Number($('period').value)*60,len=Number($('windowS').value);
 $('cycle').textContent=sec>len?'每轮限制 '+(sec-len)+' 秒，开放 '+len+' 秒。':'请缩短释放时间。';
}
$('period').onchange=$('windowS').onchange=showCycle;
async function network(cmd){
 $('netPanel').inert=true;
 try{
  const [on,p,s,phase,left,count,method]=(await request('super',cmd)).trim().split(/\s+/);
  if(!phase)throw Error('未能读取联网策略');
  $('superOn').checked=on==='1';$('superMethod').value=method||'0';$('period').value=p;$('windowS').value=s;showCycle();
  $('netState').textContent=({off:'未开启',sleep:'息屏 · 系统管理',open:'开放中',hold:method==='1'?'冻结中 · '+count+' 个进程':'限制中 · '+count+' 个后台应用',start:'启动中',error:'监听中断，请关闭后重新开启'})[phase]||phase;
  if(cmd!=='read')Eco.tap(2)
 }catch(e){if(cmd!=='read')await network('read');$('netState').textContent=e.message}
 finally{$('netPanel').inert=false}
}
$('allow').onclick=()=>Eco.sharedList();
$('netSave').onclick=()=>network('set '+(Number($('superOn').checked))+' '+$('period').value+' '+$('windowS').value+' '+$('superMethod').value);
$('superOn').onchange=()=>network($('superOn').checked?'set 1 '+$('period').value+' '+$('windowS').value+' '+$('superMethod').value:'stop');
function chooseEco(id,i){
 const s=$(id);if(!s||!s.options[i]||s.options[i].disabled)return;
 s.selectedIndex=i;s.dispatchEvent(new Event('change',{bubbles:true}))
}
const names={capA:'大核上限',capB:'超大核上限',capG:'GPU 上限',idle:'GPU 起步频率',delay:'无触摸等待',offA:'息屏大核',offB:'息屏超大核',idleG:'闲置 GPU 上限',input:'触摸提速持续时间',theme:'显示主题',period:'释放间隔',windowS:'释放时长',superMethod:'后台限制方式'};
for(const [id,name] of Object.entries(names)){
 const s=$(id),wrap=document.createElement('span'),b=document.createElement('button');
 wrap.className='pick';s.before(wrap);wrap.append(s,b);s.tabIndex=-1;s.setAttribute('aria-hidden','true');
 b.type='button';b.textContent='⌄';b.setAttribute('aria-label',name);
 b.onclick=e=>{e.preventDefault();if(!s.disabled)Eco.pick(id,name,JSON.stringify([...s.options].map(o=>({label:o.text,skip:o.disabled||o.value===''}))),s.selectedIndex)};
 s.parentNode.parentNode.htmlFor='pick-'+id;b.id='pick-'+id;
}
load();''')

