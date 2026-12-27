def hz21(h):
    def sub(a, b):
        assert h.count(a) == 1, (a[:70], h.count(a))
        return h.replace(a, b)

    rates = ('60', '90', '120', '185')
    options = ''.join(f'<option value="{hz}">{hz} Hz</option>' for hz in rates)
    # 语义改成「活动时 / 闲置时的实际档位」，不再是上限；开关说明收成一行
    h = sub('<label class="adjust"><span>根据触摸切换<small>触摸时使用活动上限，松手后开始计时。</small></span><input type="checkbox" id="rr"></label>',
            '<label class="adjust"><span>根据触摸切换</span><input type="checkbox" id="rr"></label>')
    h = sub('<div class="pair"><label class="adjust"><span>活动上限</span><select id="highHz"><option value="0">跟随系统</option><option value="90">90 Hz</option><option value="120">120 Hz</option></select></label>',
            f'<div class="pair"><label class="adjust"><span>活动时</span><select id="highHz"><option value="0">跟随系统</option>{options}</select></label>')
    h = sub('<label class="adjust"><span>闲置上限</span><select id="lowHz"><option value="60">60 Hz</option><option value="90">90 Hz</option><option value="120">120 Hz</option>',
            f'<label class="adjust"><span>闲置时</span><select id="lowHz">{options}')
    # 无触摸等待仍由用户自行选择，保持可见
    h = sub('<p class="hint">仅设置刷新率上限，实际帧率由系统和应用决定。视频播放期间也可能降刷。息屏或关闭时恢复原值。</p>',
            '<p class="hint">活动时与闲置时分别直接切换显示模式，覆盖系统智能刷新率；停止触摸达到设定时长后切换档位。息屏或关闭开关后交回系统原生刷新率，不改动系统设置。</p>')
    h = sub("const errors={81:\"压制程序未正常启停，请刷新核对。\",79:'闲置上限应低于活动上限，也可以将活动档设为跟随系统。'",
            "const errors={81:\"压制程序未正常启停，请刷新核对。\",79:'请选择活动时与闲置时的刷新率（" + " / ".join(rates) + " Hz）'")
    h = sub("$('phase').textContent='动态策略 · '+state+'　刷新率上限 '+(hz==='null'?'系统':Number(hz)+' Hz');",
            "$('phase').textContent='动态策略 · '+state+'　'+(hz==='null'?'跟随系统':Number(hz)+' Hz');")
    h = sub("""function previewHz(){
 const a=Number($('highHz').value),b=Number($('lowHz').value);
 const invalid=a&&b>=a;
 $('previewHz').textContent=invalid?'闲置上限须低于活动上限。选择 120 Hz 闲置时，请将活动设为跟随系统。':(a?a+' Hz':'跟随系统')+'　→　'+$('delay').value+' 秒后　→　'+b+' Hz';
 $('saveHz').disabled=!!invalid;
}
for(const id of ['highHz','lowHz','delay'])$(id).onchange=previewHz;""",
            """function previewHz(){
 const a=Number($('highHz').value),b=Number($('lowHz').value);
 $('previewHz').textContent='活动时 '+(a?a+' Hz':'跟随系统')+' · 闲置时 '+b+' Hz · 停止触摸 '+$('delay').value+' 秒后切换';
 $('saveHz').disabled=false;
}
for(const id of ['highHz','lowHz','delay'])$(id).onchange=previewHz;""")
    h = sub("highHz:'活动上限',lowHz:'闲置上限'", "highHz:'活动时',lowHz:'闲置时'")
    return h
