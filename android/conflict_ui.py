def conflict_ui(h):
    old = "$('reload').onclick=()=>!$('power').hidden?readPane():load();"
    assert h.count(old) == 1
    h = h.replace(old, """$('reload').onclick=async()=>{
 if(busy)return;
 if(!ready){await load();if(ready&&!$('power').hidden)readPane();return}
 if(!$('power').hidden)readPane();else load()
};""")
    marker = '<div class="row"><h2>整机限频</h2><b id="policy"></b></div>'
    assert h.count(marker) == 1
    h = h.replace(marker, marker + '<button id="stopRuoqing" hidden>停止若晴并恢复</button>')
    marker = " const [[x,y,z,low,other,active],[a,b,max,min,def,level],af,bf,gf]=data;"
    assert h.count(marker) == 1
    h = h.replace(marker, """ if(cmd!=='preview'&&data[0]?.[4]===1){
  const reason=data[0][6];
  $('policy').textContent=reason===2?'状态未核实':reason===3?'等待若晴恢复':'检测到若晴或其他限频';
  $('stopRuoqing').hidden=false;
  $('normal').disabled=true;$('economy').disabled=true;
  msg(reason===2?'无法核实限频进程状态，已暂停写入。':reason===3?'若晴总开关已关，尚未确认两个 CPU 簇都已交还系统。':'检测到若晴或其他限频服务正在运行，EcoCore 已暂停整机限频写入。');
  return
 }
 $('stopRuoqing').hidden=true;
 const [[x,y,z,low,other,active],[a,b,max,min,def,level],af,bf,gf]=data;""")
    marker = "let applyTimer=0;"
    assert h.count(marker) == 1
    h = h.replace(marker, """$('stopRuoqing').onclick=async()=>{
 if(busy||!ready)return;
 if(!confirm('这会调用若晴自带的停止与恢复流程，关闭其全部功能并恢复它接管的设置。继续吗？'))return;
 lock(true);msg('正在停止若晴并恢复设置…');
 try{
  const result=await request('stopRuoqing');
  if(!result.trim().endsWith('DONE'))throw Error('若晴未确认恢复完成，请刷新核对。');
  msg('若晴已停止，正在重新核对 EcoCore。',true);
 }catch(e){msg('停止若晴失败 · '+e.message);return}
 finally{lock(false)}
 limitRaw='';limitTime=0;
 await power('read')
};
let applyTimer=0;""")
    return h.replace('const errors={', "const errors={86:'后台冻结或网络限制尚未解除，请重试关闭。',85:'整机限频未能恢复，请检查 CPU 和 GPU 档位及写入权限，再重试关闭。',82:'请先停用若晴模块。',83:'若晴文件缺失或版本不匹配，未执行停止。',84:'若晴自带恢复流程未完成，请在若晴中核对状态。',").replace('},60000);', "},op==='stopRuoqing'?100000:60000);")
