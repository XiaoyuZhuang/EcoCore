def extend(h):
 h=h.replace('>限频</button>', '>省电</button>').replace('>系统默认</button><button id="economy" class="primary">应用省电','>恢复频率</button><button id="economy" class="primary">应用限频')
 h=h.replace('const errors={',"const errors={74:'已有其他设置或原值已改变，为避免覆盖，请刷新后检查。',").replace('检测到模块停用或引擎冲突','请先停用旧模块并停止旧引擎').replace('现有模块版本不匹配，需要 EcoCore v22。','旧配置不兼容。')
 h=h.replace('<div id="powerFoot"', '''<p class="hint">826 MHz 为可选上限，原厂最高 1200 MHz。降低起步频率允许轻负载使用更低档，可能影响响应速度。两项均不控制 GPU Boost。</p><div id="powerFoot"''')
 i=h.index('</section>',h.index('id="powerFoot"'))
 h=h[:i]+'''<div id="device">
 <div class="panel"><h3>动态省电</h3>
 <label class="adjust"><span>动态刷新率<small>无触摸约 3–5 秒降至 60 Hz，触碰后交回系统。视频等场景也会降刷。</small></span><input type="checkbox" id="rr"></label>
 <label class="adjust"><span>息屏降低 CPU 上限<small>息屏后大核 1324.8、超大核 1497.6 MHz，亮屏恢复。需先应用限频。</small></span><input type="checkbox" id="cpu"></label>
 <label class="adjust"><span>闲置抑制 GPU 提速<small>无触摸或息屏时压到 500 MHz，触碰后恢复所选上限。需先选高于 500 MHz 的上限。厂商 GPU Boost 开关未确认。</small></span><input type="checkbox" id="gpu"></label>
 <p class="hint" id="phase"></p>
 <p class="hint">动态策略仅在本次开机有效。触摸检测只判断是否有输入，不保存坐标或按键内容。</p></div>
 <div class="panel"><h3>待机与响应</h3>
 <label class="adjust"><span>快速深度待机<small>断电息屏后两段等待各 20 秒，仍需系统判断静止等条件。可能延迟推送，卸载前请关闭。</small></span><input type="checkbox" id="sleep"></label>
 <label class="adjust"><span>触摸提速持续时间<small id="ms"></small></span><select id="input"><option value="">选择时长</option><option value="0">关闭</option><option value="10">10 毫秒</option><option value="20">20 毫秒</option><option value="30">30 毫秒</option><option value="40">40 毫秒</option><option value="60">60 毫秒</option><option value="80">80 毫秒</option><option value="100">100 毫秒</option><option value="reset" id="restore">恢复原值</option></select></label>
 <p class="hint">触摸后 CPU 额外提速维持的时间。缩短可减少额外提速，也可能影响滑动流畅度。</p></div>
 <p class="hint" role="status" id="deviceMsg"></p>
 <div class="panel"><div class="row"><h3>唤醒锁</h3><button id="locks">查看当前</button></div>
 <p class="hint">显示当前持有的部分唤醒锁，最多 25 条。不会拦截后台任务。</p>
 <div class="hint" style="white-space:pre-wrap;overflow-wrap:anywhere" id="lockList"></div></div></div>'''+h[i:]
 h=h.replace('const errors={',"const errors={75:'请先应用整机限频，GPU 动态策略还需选择高于 500 MHz 的上限。',")
 h=h.replace("finally{$('power').inert=false;", "finally{await device('read');$('power').inert=false;")
 return h.replace('\nload();',r'''
async function device(cmd){
 const box=$('device'), note=$('deviceMsg');
 box.inert=true;note.textContent='核对中…';
 try{
  const result=(await request('device',cmd)).trim();
  if(cmd==='locks'){$('lockList').textContent=result||'当前没有部分唤醒锁';note.textContent='';return}
  const [r,c,g,d,ms,owned,phase,hz,level]=result.split(/\s+/);
  if(!level)throw Error('读数不完整，请刷新');
  for(const [key,v] of Object.entries({rr:r,cpu:c,gpu:g,sleep:d}))$(key).checked=v==='1';
  $('ms').textContent='当前 '+ms+' 毫秒';$('restore').disabled=owned!=='1';$('input').value='';
  const state=({active:'活动',idle:'闲置',off:'息屏',stopped:'未运行',starting:'启动中'})[phase]||phase;
  $('phase').textContent='动态策略 · '+state+'　刷新率上限 '+(hz==='null'?'系统':Number(hz)+' Hz')+'　GPU '+([1200,1050,967,902,826,726,646,578,539,500][level]||'低频')+' MHz';
  note.textContent=phase==='stopped'&&r+c+g!=='000'?'监听中断，请关闭后重新开启。':cmd==='read'?'':'已核对设置';
  if(cmd!=='read')Eco.tap(2)
 }catch(e){if(cmd!=='read'&&cmd!=='locks')await device('read');note.textContent=e.message;msg(e.message)}
 finally{box.inert=false}
}
for(const key of ['rr','cpu','gpu','sleep'])$(key).onchange=()=>{
 if(key==='sleep'&&$('sleep').checked&&!confirm('快速待机可能延迟推送和同步，确定开启？')){$('sleep').checked=false;return}
 device(key+' '+($(key).checked?1:0))
};
$('input').onchange=()=>{if($('input').value)device('input '+$('input').value)};
$('locks').onclick=()=>device('locks');
load();''')


