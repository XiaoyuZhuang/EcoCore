import re


def tabs(h):
    def sub(a, b, n=1):
        nonlocal h
        assert h.count(a) == n, (a[:70], h.count(a))
        h = h.replace(a, b)

    # 1) 导航顺序：限频在前，线程在后；默认高亮限频
    m = re.search(r'<nav>.*?</nav>', h, re.S)
    nav = m.group(0)
    home = re.search(r'<button id="home"[^>]*>.*?</button>', nav, re.S).group(0)
    limit = re.search(r'<button id="limit"[^>]*>.*?</button>', nav, re.S).group(0)
    assert 'class="on"' in home and 'class="on"' not in limit
    assert nav.count(home + limit) == 1
    limit_on = limit.replace('<button id="limit"', '<button id="limit" class="on"')
    home_off = home.replace(' class="on"', '')
    new_nav = nav.replace(home + limit, limit_on + home_off)
    assert new_nav.index('id="limit"') < new_nav.index('id="home"')
    h = h.replace(nav, new_nav)

    # 2) 默认显示限频页，其余面板初始隐藏
    sub('<section id="power" hidden>', '<section id="power">')
    sub('<div class="panel" id="netPanel">', '<div class="panel" id="netPanel" hidden>')
    sub('</div><div id="device">', '</div><div id="device" hidden>')
    sub('<button id="edit" style="flex-shrink:0;color:var(--accent);font-size:13px;padding:9px 12px">纯文本</button>',
        '<button id="edit" hidden style="flex-shrink:0;color:var(--accent);font-size:13px;padding:9px 12px">纯文本</button>')

    # 3) 线程网格延迟到打开线程页再渲染，启动时只做纯数据解析
    sub("let textMode=false;function page(edit){", "let textMode=false,threadDirty=false;function page(edit){")
    sub("$('home').classList.add('on');$('edit').hidden=false;$('edit').textContent=edit?'应用图标':'纯文本';",
        "$('home').classList.add('on');$('edit').hidden=false;$('edit').textContent=edit?'应用图标':'纯文本';if(!edit&&threadDirty){threadDirty=false;render()}")
    sub("syncText();render();$('apps').hidden=!$('editor').hidden;",
        "syncText();if($('power').hidden)render();else threadDirty=true;$('apps').hidden=!$('editor').hidden||!$('power').hidden;")

    # 4) 抽出 showTab，供启动与恢复流程复用
    old = """ for(const tab of ['limit','dynamic','network','standby'])$(tab).onclick=()=>{
 if(busy||!ready)return;
 if(dirty()){msg('请先保存或撤销纯文本修改');return}
 $('power').hidden=false;$('edit').hidden=true;$('apps').hidden=true;$('editor').hidden=true;
 for(const e of document.querySelectorAll('nav button'))e.classList.toggle('on',e.id===tab);
 activePane=tab;
 $('freqPane').hidden=tab!=='limit';$('netPanel').hidden=tab!=='network';
 $('device').hidden=tab!=='dynamic'&&tab!=='standby';$('dynamicPane').hidden=tab!=='dynamic';$('standbyPane').hidden=tab!=='standby';
 msg('');window.scrollTo(0,0);if(tab==='limit')power('read',true);else readPane()
};"""
    new = """function showTab(tab){
 $('power').hidden=false;$('edit').hidden=true;$('apps').hidden=true;$('editor').hidden=true;
 for(const e of document.querySelectorAll('nav button'))e.classList.toggle('on',e.id===tab);
 activePane=tab;
 $('freqPane').hidden=tab!=='limit';$('netPanel').hidden=tab!=='network';
 $('device').hidden=tab!=='dynamic'&&tab!=='standby';$('dynamicPane').hidden=tab!=='dynamic';$('standbyPane').hidden=tab!=='standby';
 msg('');window.scrollTo(0,0);if(tab==='limit')power('read',true);else readPane()
}
for(const tab of ['limit','dynamic','network','standby'])$(tab).onclick=()=>{
 if(busy||!ready)return;
 if(dirty()){msg('请先保存或撤销纯文本修改');return}
 showTab(tab)
};"""
    sub(old, new)

    # 5) 启动完成即进入限频页
    sub("load(true);", "load(true).finally(()=>{if(ready&&!$('power').hidden&&activePane==='limit')power('read',true)});")
    # 6) 恢复总开关 / 恢复预设后同样回到限频页
    sub("await load();if(ready)page(false);", "await load();if(ready)showTab('limit');", 2)
    return h
