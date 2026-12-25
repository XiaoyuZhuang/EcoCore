def pressure_ui(h):
    h=h.replace('<div class="panel"><h3>GPU ·', '''<div class="panel">
 <label class="adjust"><span>性能压制<small>仅调整亮屏大核上限</small></span><input type="checkbox" id="pressure"></label>
 <div id="pressurePrefs" hidden>
 <label class="adjust"><span>压制强度</span><select id="pStyle"><option value="1">轻度</option><option value="2">省电</option><option value="3">激进</option></select></label>
 <label class="adjust"><span>上限最低可降至</span><select id="pFloor"></select></label>
 <label class="adjust"><span>降频等待</span><select id="pDelay"><option value="200">0.2 秒</option><option value="500">0.5 秒</option><option value="1000">1 秒</option><option value="2000">2 秒</option></select></label>
 <label class="adjust"><span>自适应余量<small>轻度最多加两档，省电和激进最多加一档。轻载不加档。</small></span><input type="checkbox" id="pLearn"></label>
 <p class="hint">负载上升时最多恢复到手动上限。不会主动触摸加速，游戏同样参与压制，息屏交给待机策略。可能延长任务耗时，省电效果待验证。</p></div>
 <p class="hint" id="pInfo"></p>
 </div><div class="panel"><h3>GPU ·''',1)
    h=h.replace("const names={capA:", "const names={pStyle:'压制强度',pFloor:'上限最低可降至',pDelay:'降频等待',capA:")
    h=h.replace('async function power(cmd){', '''let freqChoices=[];
function updateFloor(saved){
 const max=Number($('capA').value);
 options('pFloor',freqChoices.filter(v=>v>=883200&&v<=max),Math.min(max,saved||998400))
}
$('capA').addEventListener('change',()=>updateFloor(Number($('pFloor').value)));
$('pressure').onchange=()=>{$('pressurePrefs').hidden=!$('pressure').checked;$('pInfo').textContent='点击「应用限频」保存修改'};
async function power(cmd){''')
    h=h.replace('data.length!==5||!gf.length','data.length!==6||!gf.length')
    h=h.replace("options('capB',bf", """const [style,floor,delay,learn,alive,usage,extra]=data[5];
 freqChoices=af;updateFloor(floor);
 $('pressure').checked=!!style;$('pressurePrefs').hidden=!style;
 $('pStyle').value=String(style||2);$('pDelay').value=String(delay);$('pLearn').checked=!!learn;
 $('pInfo').textContent=!style?'默认关闭，修改后点击「应用限频」':!alive?'压制未运行，请重新应用限频':usage<0?'已启动，等待读数':'刷新时负载 '+usage+'% · 上限 '+freq(a)+' · 余量 +'+extra+' 档';
 options('capB',bf""")
    h=h.replace("$('idle').value].join(' ')", """$('idle').value,$('pressure').checked?$('pStyle').value:0,$('pFloor').value,$('pDelay').value,Number($('pLearn').checked)].join(' ')""")
    h=h.replace("errors={42:", "errors={81:'压制程序启动或停止失败，请刷新核对限频状态',42:")
    h=h.replace("preset();msg('已选省电预设，点「应用省电」", "preset();updateFloor(Number($('pFloor').value));msg('已选省电预设，点「应用限频」")
    return h
