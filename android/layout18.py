def layout18(h):
 h=h.replace('id="network">超省','id="network">后台').replace('闲置 GPU','息屏 GPU')
 i=h.index('<div class="panel" id="dynamicPane">')
 j=h.index('<div id="standbyPane">',i)
 h=h[:i]+'''<div class="panel" id="dynamicPane"><h3>动态刷新率</h3>
 <label class="adjust"><span>根据触摸切换<small>触摸时使用活动上限，松手后开始计时。</small></span><input type="checkbox" id="rr"></label>
 <label class="adjust"><span>活动上限</span><select id="highHz"><option value="0">跟随系统</option><option value="90">90 Hz</option><option value="120">120 Hz</option></select></label>
 <label class="adjust"><span>闲置上限</span><select id="lowHz"><option value="60">60 Hz</option><option value="90">90 Hz</option><option value="120">120 Hz</option></select></label>
 <label class="adjust"><span>无触摸等待</span><select id="delay"></select></label>
 <p class="hint" id="previewHz"></p>
 <button id="saveHz" class="primary">保存刷新率设置</button>
 <p class="hint" id="phase"></p>
 <p class="hint">仅设置刷新率上限，实际帧率由系统和应用决定。视频播放期间也可能降刷。息屏或关闭时恢复原值。</p>
 <p class="hint" role="status" id="hzMsg"></p></div>
 <div id="standbyPane"><div class="panel"><h3>息屏限频</h3>
 <p class="hint">仅在息屏时降低上限，亮屏后恢复「限频」页设置。</p>
 <label class="adjust"><span>息屏降低 CPU 上限</span><input type="checkbox" id="cpu"></label>
 <label class="adjust"><span>大核 · 0–5</span><select id="offA"></select></label>
 <label class="adjust"><span>超大核 · 6–7</span><select id="offB"></select></label>
 <label class="adjust"><span>息屏降低 GPU 上限</span><input type="checkbox" id="gpu"></label>
 <label class="adjust"><span>GPU 上限</span><select id="idleG"></select></label>
 <p class="hint" id="standbyCaps"></p>
 <button id="saveTune" class="primary">保存息屏上限</button>
 <p class="hint" role="status" id="deviceMsg"></p></div>'''+h[j+len('<div id="standbyPane">'):].replace('<p class="hint" role="status" id="deviceMsg"></p>','')
 h=h.replace("note=$('deviceMsg')","note=$(activePane==='dynamic'?'hzMsg':'deviceMsg')").replace("offA,offB,idleG]=result","offA,offB,idleG,high='0',low='60']=result")
 h=h.replace("cmd.startsWith('tune ')","cmd.startsWith('tune ')||cmd.startsWith('display ')").replace('...[1,2,3,5,8,10,15,30]','...[0.2,0.5,1,2,3,5,8,10,15,30]').replace("$('delay').value=delay;","$('delay').value=delay;$('highHz').value=high;$('lowHz').value=low;previewHz();")
 h=h.replace("+'　GPU '+",";\n  $('standbyCaps').textContent='当前 GPU 上限 '+")
 h=h.replace("['delay','offA','offB','idleG']","['offA','offB','idleG']").replace("delay:'无触摸等待'","highHz:'活动上限',lowHz:'闲置上限',delay:'无触摸等待'")
 h=h.replace("const errors={","const errors={79:'闲置上限应低于活动上限，也可以将活动档设为跟随系统。',")
 h=h.replace("$('saveTune').onclick=",r'''function previewHz(){
 const a=Number($('highHz').value),b=Number($('lowHz').value);
 const invalid=a&&b>=a;
 $('previewHz').textContent=invalid?'闲置上限须低于活动上限。选择 120 Hz 闲置时，请将活动设为跟随系统。':(a?a+' Hz':'跟随系统')+'　→　'+$('delay').value+' 秒后　→　'+b+' Hz';
 $('saveHz').disabled=!!invalid;
}
for(const id of ['highHz','lowHz','delay'])$(id).onchange=previewHz;
$('saveHz').onclick=()=>device(['display',...['delay','highHz','lowHz'].map(id=>$(id).value)].join(' '));
$('saveTune').onclick=''')
 return h

