def features(h):
 from pathlib import Path
 h=h.replace('<div id="dozeGroup" class="row">','<div class="row">').replace('<div id="wakeGroup" class="row">','<div class="row">')
 h=h.replace('规则保存在系统中，关闭竖条、总开关或卸载后仍保留，请先选 100% 恢复。','关闭应用分辨率或 EcoCore 总开关可恢复 100%。请在卸载前关闭，划掉最近任务不会撤销策略。').replace('微信输入法已设为 100% 时保留原值。','输入法不参与批量缩放。只自动清理能确认由 EcoCore 设置的输入法缩放，不强制重启键盘。')
 h=h.replace('#power input:checked',':is(#power,#gate_thread) input:checked')
 h=h.replace('#power input[type=checkbox]',':is(#power,#gate_thread) input[type=checkbox]')
 h=h.replace('</head>',"""<style>
 .featureRow.panel{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:13px 16px;margin:0 0 12px;border:1px solid var(--line);background:var(--card);border-radius:18px;font-weight:650}
 .featureRow small{font-weight:400;line-height:1.45}
 .featureRow small:empty{display:none}
 .featureRow:has(+.subInactive),body:not(:has(#home.on)) #gate_thread,.paused .featureRow{display:none!important}
 .featureOff{opacity:.43!important;pointer-events:none!important;filter:grayscale(.65)}
 #pendingScale p{overflow-wrap:anywhere;max-height:18vh;overflow:auto}
 </style></head>""").replace('<div id="pauseInfo"',"""<section class="panel" id="pendingScale" hidden><h3>部分应用尚未重启，分辨率可能异常</h3><p class="hint" id="staleApps"></p><button class="primary" id="restartScale">一键重启</button><p class="hint" id="manualApps"></p></section><div id="pauseInfo" """)
 h=h.replace("op==='scaleBatch'?300000","['scaleBatch','feature','master','scalePending'].includes(op)?300000")
 h=h.replace('gatePanels();setMaster(mode);','gatePanels();setMaster(mode);pendingScale();if(connected)await features();')
 h=h.replace("setMaster('off');cached", "connected=false;setMaster('off');pendingScale();cached")
 h=h.replace('$(key).checked=v===\'1\';',"""$(key).checked=v==='1';retained();""")
 h=h.replace("if(el.id==='input'||","if(el.closest('.featureRow')||el.id==='input'||")
 h=h.replace("defaultLevel(r.level);","defaultLevel(r.level);pendingScale();").replace("if(action!=='select')refreshExceptions","if(action==='save')pendingScale();if(action!=='select')refreshExceptions")
 h=h.replace("\nload(true);","\n"+Path('features.js').read_text('utf8')+"\nload(true);")
 assert 'const controls=' in h
 h=h.replace('动态刷新率、亮度调节','刷新率（默认关闭）、亮度调节')
 h=h.replace('<h3>息屏限频</h3>','<h3>息屏限频</h3><p class="hint" id="capInfo"></p>')
 h=h.replace('<div id="phase"', '<p class="hint" id="hzInfo"></p><div id="phase"')
 h=h.replace('defaultLevel(55);','defaultLevel(100);').replace('默认 55%','默认 100%')
 h=h.replace("$('policy').textContent='未核实';if(visible())", "$('policy').textContent=e.message===errors[70]?'未适配 · 未应用':'未核实';if(visible())")
 h=h.replace("if(!ms||!owned)","if(ms==='NA')throw Error(errors[70]);if(!ms||!owned)").replace("finally{boosting=false}","finally{box.inert=false;boosting=false}")
 h=h.replace('<button id="checkUpdates"',"""<p id="trialInfo" class="hint" hidden>当前机型可按功能尝试启用。CPU 和 GPU 分别检查，未匹配的驱动不会套用荣耀 WIN 档位。</p>
 <button id="inspect" style="width:100%">检查兼容性与运行状态</button>
 <div id="probeResult" hidden role="status" style="white-space:pre-line;user-select:text;line-height:1.7;font-size:13px;margin-top:10px;overflow-wrap:anywhere;max-height:40vh;overflow:auto"></div>
 <button id="checkUpdates" """)
 h=h.replace('CPU · 骁龙 8E5','CPU · 双簇限频').replace('GPU · Adreno 840','GPU · 频率上限').replace('826 MHz 为可选上限，原厂最高 1200 MHz。','档位来自本机驱动。起步频率仅可选系统最低频率或更低的档位。')
 h=h.replace("const [[x,y,z,low,other,active]", "const [[x,y,z,low,other,active,reasonCode,gpuOK=0,baseTop=0,baseMin=0,canStart=0]")
 h=h.replace(" options('capG',[0,...gf.filter(v=>v>=500)],x?z:826,true);$('idle').value=String(x?low:1);","")
 h=h.replace(" $('normal').disabled=!x", """ hasGPU=gpuOK===1&&gf.length>1;
 const topChoices=hasGPU?gf.slice(baseTop,canStart?gf.length:baseMin+1):[];
 const fallback=topChoices.length?closestBin(topChoices,826):0;
 options('capG',[0,...topChoices],x?z:fallback,true);
 const start=$('idle');
 start.replaceChildren(new Option('系统原值',0));
 if(hasGPU&&canStart){
  for(let i=baseMin;i<gf.length;i++)start.add(new Option(gf[i]+' MHz',100+i));
 }
 start.disabled=!canStart;
 start.value=String(!canStart?0:!x?99+gf.length:low===1?99+gf.length:(low===15||low===16)?100+low:low);
 if(!start.value)start.value='0';
 if(hasGPU)$('gpuRead').textContent='本机 '+gf.length+' 档 · 当前上限 '+gf[level]+' MHz · 最低 '+min+' MHz'+(canStart?' · 默认 '+gf[def]+' MHz':' · 起步档不可调');

 $('capG').closest('.pair').inert=!hasGPU;
 if(!hasGPU){
  $('capG').value='0';$('idle').value='0';$('gNow').textContent='未接管';
  $('gpuRead').textContent='未读到可核实的 GPU 表或控制接口，仅控制 CPU。';
 }
 $('normal').disabled=!x""")
 h=h.replace("s.value=String(defaultV);if(!s.value)s.selectedIndex=0","s.value=String(defaultV);if(!s.value&&values.length)s.value=String(closestBin(values,+defaultV))")
 h=h.replace("$('capA').value='1996800';$('capB').value='1977600';$('capG').value='826';$('idle').value='1';",""" for(const [id,v] of [['capA',1996800],['capB',1977600]])$(id).value=closestBin(Array.from($(id).options,o=>+o.value),v);
 const bins=Array.from($('capG').options,o=>+o.value).filter(Boolean);
 $('capG').value=bins.length?closestBin(bins,826):'0';
 $('idle').selectedIndex=$('idle').options.length-1;""")
 h=h.replace("const k=+btn.dataset.style;", "const k=+btn.dataset.style;if(k&&!$('pressure').checked&&!allowTrial())return;")
 h=h.replace("gf[low===1?17:low]","gf[low===1?gf.length-1:low>=100?low-100:low]")
 h=h.replace("low='60',inputMax=ms]=result.split", "low='60',inputMax=ms,aList='',bList='',gList='',daily=-1,bottom=-1]=result.split")
 i=h.index(" options('offA',[883200,")
 j=h.index(" for(const [key,v] of Object.entries({rr:r",i)
 h=h[:i]+""" const bins=s=>s.split(',').map(Number).filter(n=>n>0);
 const aa=bins(aList),bb=bins(bList),gg=bins(gList);
 const lower=gg.slice(+daily+1,+bottom+1);
 options('offA',aa.length?aa:[+offA],offA);
 options('offB',bb.length?bb:[+offB],offB);
 options('idleG',lower.length?lower:[+idleG],idleG,true);
 $('idleG').disabled=!lower.length;
 $('gpu').disabled=!lower.length&&g!=='1';
 }
 """+h[j:]
 i=h.index("  $('standbyCaps').textContent='当前 GPU 上限")
 j=h.index("  note.textContent=phase==='stopped'",i)
 h=h[:i]+"""  const gpuBins=gList.split(',').map(Number);
  $('standbyCaps').textContent=gpuBins[level]?'当前 GPU 上限 '+gpuBins[level]+' MHz'+(+bottom<=+daily?' · 没有更低的可用档位':''):'GPU 频率表未核实';
  if(phase==='hz-error'||phase==='cap-error'){note.textContent='读回不符合目标，请关闭后检查兼容性。';return}
 """+h[j:]
 i=h.index('<select id="idle">')+len('<select id="idle">')
 h=h[:i]+'<option value="0">系统原值</option>'+h[h.index('</select>',i):]
 h=h.replace("  limitTime=0;writableLimits(false);$('policy').textContent=", """  if(!read&&[errors[101],errors[72],errors[99]].includes(e.message)&&limitRaw){
   showLimits(limitRaw,'preview');writableLimits(true);msg(e.message);return
  }
  limitTime=0;writableLimits(false);$('policy').textContent=""")
 return h
