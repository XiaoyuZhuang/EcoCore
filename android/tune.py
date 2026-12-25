def tune(h):
 def change(a,b):
  nonlocal h
  assert a in h,a
  h=h.replace(a,b)
 change('降低 GPU 起步频率<small>最低档与默认档调至 160 MHz</small></span><input id="idle" type="checkbox">','GPU 起步频率<small>同时调节最低档与默认档</small></span><select id="idle"><option value="0">系统原值</option><option value="1">160 MHz</option><option value="16">191 MHz</option><option value="15">222 MHz</option></select>')
 change("$('idle').checked=true","$('idle').value='1'")
 change("$('idle').checked=x?!!low:true","$('idle').value=String(x?low:1)")
 change("$('idle').checked?1:0","$('idle').value")
 change('min!==160||gf[def]!==160','min!==gf[low===1?17:low]||gf[def]!==gf[low===1?17:low]')
 change('无触摸约 3–5 秒降至','无触摸达到设定时间后降至')
 change('息屏后大核 1324.8、超大核 1497.6 MHz，','息屏时按下方上限运行，')
 change('无触摸或息屏时压到 500 MHz','无触摸或息屏时降低频率上限')
 change('需先选高于 500 MHz 的上限。','')
 change('请先应用整机限频，GPU 动态策略还需选择高于 500 MHz 的上限。','请先应用整机限频，息屏 CPU 不得超过日常上限，闲置 GPU 须低于日常上限。')
 change('<p class="hint" id="phase">','''<h3>动态参数</h3>
 <label class="adjust"><span>无触摸等待<small>刷新率与闲置 GPU 共用</small></span><select id="delay"></select></label>
 <label class="adjust"><span>息屏 · 大核</span><select id="offA"></select></label>
 <label class="adjust"><span>息屏 · 超大核</span><select id="offB"></select></label>
 <label class="adjust"><span>闲置 · GPU 上限</span><select id="idleG"></select></label>
 <button id="saveTune" class="primary">保存动态参数</button>
 <p class="hint" id="phase">''')
 change('phase,hz,level]','phase,hz,level,delay,offA,offB,idleG]')
 change('if(!level)',"""if(!idleG)""")
 change("for(const [key,v] of Object.entries({rr:r,cpu:c,gpu:g,sleep:d}))","""if(cmd==='read'||cmd.startsWith('tune ')||!$('delay').value){
 $('delay').replaceChildren(...[1,2,3,5,8,10,15,30].map(n=>new Option(n+' 秒',n)));$('delay').value=delay;
 options('offA',[883200,998400,1113600,1228800,1324800,1440000,1555200,1670400,1785600,1900800,1996800,2112000,2227200],offA);
 options('offB',[1017600,1132800,1267200,1382400,1497600,1632000,1747200,1862400,1977600,2112000,2227200,2438400],offB);
 options('idleG',[342,382,422,461,500,539,578,646,726],idleG,true);
 }
 $('sleep').textContent=(d==='1'?'已开启':'未开启')+' ›';$('sleep').dataset.enabled=d;
 for(const [key,v] of Object.entries({rr:r,cpu:c,gpu:g}))""")
 change('578,539,500][level]','578,539,500,461,422,382,342][level]')
 change('<input type="checkbox" id="sleep">','<button id="sleep" style="flex-shrink:0">管理 ›</button>')
 change('快速深度待机<small>','快速深度待机与白名单<small>')
 i=h.index("for(const key of ['rr','cpu','gpu','sleep'])")
 j=h.index(" device(key+' '",i)
 h=h[:i]+"""$('saveTune').onclick=()=>device(['tune',...['delay','offA','offB','idleG'].map(id=>$(id).value)].join(' '));
 $('sleep').onclick=()=>Eco.standbyPage($('sleep').dataset.enabled==='1');
 for(const key of ['rr','cpu','gpu'])$(key).onchange=()=>{
 """+h[j:]
 return h

