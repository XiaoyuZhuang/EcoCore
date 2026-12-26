"""Make option changes take effect immediately; keep only the confirm-style
saves (plain-text rules, thread dialog, AOD timer + AOD parameter mask).
"""
def instant23(h):
    def sub(a, b, n=1):
        nonlocal h
        assert h.count(a) == n, (a[:80], h.count(a))
        h = h.replace(a, b)

    # Hide the four now-redundant save buttons (kept in the DOM because several
    # readers still reference their disabled state).
    for old in ('<button id="saveHz" class="primary">保存刷新率设置</button>',
                '<button id="saveTune" class="primary">保存息屏上限</button>',
                '<button id="netSave" class="primary">保存周期</button>',
                '<button id="economy" class="primary">应用限频</button>'):
        sub(old, old.replace('>', ' hidden>', 1))

    # 1) 限频页：选项变化后防抖自动应用
    sub("$('normal').onclick=()=>power('reset');", """let applyTimer=0;
function queueApply(){
 clearTimeout(applyTimer);
 applyTimer=setTimeout(()=>{
  if($('economy').disabled||busy||!ready)return;
  power(['apply',$('capA').value,$('capB').value,$('capG').value,$('idle').value,$('pressure').checked?$('pStyle').value:0,$('pFloor').value,$('pDelay').value,Number($('pLearn').checked)].join(' '))
 },260)
}
for(const id of ['capA','capB','capG','idle','pFloor','pDelay','pLearn'])$(id).addEventListener('change',queueApply);
$('normal').onclick=()=>power('reset');""")
    sub("$('pressure').onchange=()=>{$('pressurePrefs').hidden=!$('pressure').checked;$('pInfo').textContent='点击「应用限频」保存修改'};",
        "$('pressure').onchange=()=>{$('pressurePrefs').hidden=!$('pressure').checked;queueApply()};")
    sub("$('recommended').onclick=()=>{preset();updateFloor(Number($('pFloor').value));msg('已选省电预设，点「应用限频」生效',true)};",
        "$('recommended').onclick=()=>{preset();updateFloor(Number($('pFloor').value));queueApply()};")
    sub("!style?'选择强度后，点击下方「应用限频」保存':!alive?'压制未运行，请重新应用限频'",
        "!style?'选择强度后自动应用':!alive?'压制未运行，可重新选择强度'")

    # 2) 动态刷新率：改档位/延时后自动保存
    sub("for(const id of ['highHz','lowHz','delay'])$(id).onchange=previewHz;", """let hzTimer=0;
function queueHz(){clearTimeout(hzTimer);if(busy)return;hzTimer=setTimeout(()=>$('saveHz').onclick(),200)}
for(const id of ['highHz','lowHz','delay'])$(id).onchange=()=>{previewHz();queueHz()};""")

    # 3) 息屏上限：改档位后自动保存
    sub("$('saveTune').onclick=()=>device(['tune',...['offA','offB','idleG'].map(id=>$(id).value)].join(' '));",
        """$('saveTune').onclick=()=>device(['tune',...['offA','offB','idleG'].map(id=>$(id).value)].join(' '));
let tuneTimer=0;
function queueTune(){clearTimeout(tuneTimer);if(busy)return;tuneTimer=setTimeout(()=>$('saveTune').onclick(),200)}
for(const id of ['offA','offB','idleG'])$(id).addEventListener('change',queueTune);""")

    # 4) 后台周期：改周期/时长/方式后自动保存（保留 superOn/superSleep 原有即时逻辑）
    sub("$('netSave').onclick=()=>network('set '+scope()+' '+$('period').value+' '+$('windowS').value+' '+$('superMethod').value);",
        """$('netSave').onclick=()=>{if(!$('netSave').disabled)network('set '+scope()+' '+$('period').value+' '+$('windowS').value+' '+$('superMethod').value)};
let netTimer=0;
function queueNet(){clearTimeout(netTimer);if(busy)return;netTimer=setTimeout(()=>{$('netSave').onclick()},200)}
for(const id of ['period','windowS','superMethod'])$(id).addEventListener('change',queueNet);""")
    sub("||'监听中断，点保存重试'", "||'监听中断，调整选项可重试'")
    return h
