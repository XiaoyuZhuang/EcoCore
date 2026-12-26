from pathlib import Path

def icon(path):
    return f'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="{path}"/></svg>'

def rounded(h):
    css=Path('rounded.css').read_text(encoding='utf8')
    h=h.replace('</style>',css+'</style>',1)
    tabs=[
        ('home','线程','M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z'),
        ('limit','限频','M3 18a10 10 0 1 1 18 0H3zM12 14l5-6M12 14h.1'),
        ('dynamic','动态','M6 3h12v18H6zM3 12h6l2-4 3 8 2-4h5'),
        ('network','后台','M3 8l9-5 9 5-9 5zM3 12l9 5 9-5M3 16l9 5 9-5'),
        ('standby','待机','M20 15A9 9 0 0 1 9 4a9 9 0 1 0 11 11zM17 3v6m-3-3h6')]
    nav=''.join(f'<button id="{key}">{icon(path)}{label}</button>' for key,label,path in tabs)
    h=h[:h.index('<nav>')]+'<nav>'+nav.replace('id="home"','id="home" class="on"')+h[h.index('</nav>'):]
    i=h.index('<div class="panel">\n <label class="adjust"><span>性能压制')
    j=h.index('<label class="adjust"><span>上限最低',i)
    cards=''
    for k,(name,code,desc,angle) in enumerate([('关闭','OFF','保留手动上限',60),('轻度','LIGHT','保留更多余量',22),('省电','ECO','减少高频运行',-23),('激进','DEEP','优先降低上限',-60)]):
        cards+=f'''<button data-style="{k}" aria-pressed="false"><span class="row">{code}</span>
<strong>{name}<svg viewBox="0 0 48 32" fill="none" stroke-linecap="round"><path d="M4 26a20 20 0 0 1 40 0" stroke="currentColor" opacity=".24" stroke-width="5"/><path d="M4 26a20 20 0 0 1 40 0" stroke="currentColor" stroke-width="5" pathLength="180" stroke-dasharray="{90+angle} 180"/><path d="M24 26V10" stroke="currentColor" stroke-width="3.5" transform="rotate({angle} 24 26)"/><circle cx="24" cy="26" r="3.5" fill="currentColor"/></svg></strong><small>{desc}</small></button>'''
    settings=h[i:j].replace('<div class="panel">','<div hidden>').replace('<div id="pressurePrefs" hidden>','')
    controls=settings+'''</div><div class="row"><h2>性能压制</h2><small>仅亮屏大核</small></div><div class="modes">'''+cards+'''</div><div class="panel" id="pressurePrefs" hidden>'''
    end=h.index('<div class="panel"><h3>GPU',j)
    part=controls+h[j:end].rstrip().removesuffix('</div>')
    i0=h.index('<div class="panel"><div class="row"><h3>CPU')
    h=h[:i0]+part+h[i0:i]+h[end:]
    h=h.replace('errors={','errors={81:"压制程序未正常启停，请刷新核对。",',1)
    h=h.replace("freqChoices=af;updateFloor(floor);","markStyle(style);freqChoices=af;updateFloor(floor);")
    h=h.replace("!style?'默认关闭，修改后点击「应用限频」'", "!style?'选择压制强度后，点击下方「应用限频」保存'")
    h=h.replace("const b=e.target.closest('button,select,input,textarea');if(!b","const b=e.target.closest('button,select,input,textarea');if(!e.isTrusted||!b")
    h=h.replace("\nload();",r'''
const modeButtons=[...document.querySelectorAll('[data-style]')];
function markStyle(k){for(const btn of modeButtons)btn.setAttribute('aria-pressed',String(+btn.dataset.style===k))}
for(const btn of modeButtons)btn.onclick=()=>{
 const k=+btn.dataset.style;
 $('pressure').checked=k!==0;
 if(k)$('pStyle').value=String(k);
 $('pressure').onchange();markStyle(k)
};
load();''')

    h=h.replace("$('mode').textContent='Root 已连接 · APK 独立调度';","$('mode').textContent='';")
    h=h.replace('等待 KernelSU 授权','').replace("$('mode').textContent='连接中 · 请允许 Root 请求';","$('mode').textContent='';")
    h=h.replace('<div class="row" style="margin-bottom:10px"><div id="mode" class="hint">','<div class="row" id="appHead"><h2 id="threadTitle">线程分配</h2><div id="mode" class="hint">')
    h=h.replace('切换纯文本','纯文本').replace('切换图标','应用图标')
    h=h.replace('<h3>超级省电 · 后台联网</h3>','<div class="row"><h3>后台策略</h3><span id="netState" role="status"></span></div>').replace('<p id="netState" role="status"></p>','')
    h=h.replace('<h3>动态刷新率</h3>','<h3>动态刷新率</h3><div id="phase" class="hint"></div>').replace('<p class="hint" id="phase"></p>','')
    for first,last in [('大核 · 0–5','capB'),('最高性能档','idle'),('上限最低可降至','pDelay'),('亮屏间歇联网','superSleep'),('活动上限','lowHz'),('释放间隔','windowS'),('大核 · 0–5','offB')]:
        j=h.index('</label>',h.index('id="'+last+'"'))+8
        i=h.rindex('<label class="adjust"><span>'+first,0,j)
        h=h[:i]+'<div class="pair">'+h[i:j]+'</div>'+h[j:]
    h=h.replace("const mode=(await request('connect')).trim();",r"const [mode,notice]=(await request('connect')).trim().split('\n');")
    h=h.replace("$('apps').hidden=!$('editor').hidden;msg('');","$('apps').hidden=!$('editor').hidden;msg(notice||'');")
    h=h.replace("$('capA').value='2227200';$('capB').value='2438400';","$('capA').value='1996800';$('capB').value='1977600';")
    h=h.replace('x||2227200','x||1996800').replace('y||2438400','y||1977600')
    h=h.replace("String(style||2)","String(style||3)")
    h=h.replace('省电 · 监听中','监听中').replace('省电 · 未监听','未监听')
    h=h.replace("!style?'选择压制强度后，点击下方「应用限频」保存'","!style?'选择强度后，点击下方「应用限频」保存'")
    h=h.replace('左侧为驱动读数，右侧为待应用上限。','小字为驱动读数，绿色数字为待应用值。')
    h=h.replace('同时调节最低档与默认档','最低档与默认档').replace('上限最低可降至','压制下限')
    h=h.replace('仅限制普通后台应用对外联网。前台、前台服务、系统应用和 Doze 白名单放行。','按周期限制后台').replace('息屏时也按周期限制，休眠期间不主动唤醒。实际窗口以系统唤醒为准。','深睡时不唤醒')
    h=h.replace('亮屏间歇联网','亮屏限制').replace('息屏间歇联网','息屏限制')
    h=h.replace('冻结后台在限制期间持续检查已缓存的进程。前台、前台服务、播放音频、定位中的应用及白名单会豁免。','仅限制联网时，应用仍可运行。冻结只暂停符合条件的缓存进程。系统应用、前台、前台服务、音乐、导航和白名单豁免。')
    h=h.replace('两个开关共用下方周期和 Doze 白名单。','亮屏与息屏共用周期和 Doze 白名单。')
    h=h.replace('on,p,s,phase,left,count,method]', 'on,p,s,phase,left,count,method,detail]')
    h=h.replace("start:'启动中',error:'监听中断，请关闭后重新开启'", """start:'启动中',retry:'正在恢复监听',error:({'watch':'监听中断','watch-start':'监听启动失败',packages:'应用或白名单读取失败',media:'音频或定位读取失败',snapshot:'进程读取失败',thaw:'解冻未完成',cleanup:'清理未完成'})[detail]||'监听中断，点保存重试'""")
    h=h.replace("?'冻结中 · '+count+' 个进程'", "?(+count?'冻结中 · '+count+' 个进程':'监听中 · 无新增冻结')")
    h=h.replace('id="netState" role="status"', 'id="netState" role="status" aria-live="polite"')
    h=h.replace(" $('netState').textContent=", " $('netState').dataset.phase=phase; $('netState').textContent=")
    return h
