const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true});
 try{
 const p=await browser.newPage({viewport:{width:360,height:790}});
 const faults=[];p.on('pageerror',e=>faults.push(e.message));
 await p.addInitScript(()=>{window.Eco={request(){},tap(){},dark(){return true},theme(){return 'system'},vibration(){return false}}});
 await p.goto(require('url').pathToFileURL(process.argv[2]).href);
 for(const width of [320,390]){
 await p.setViewportSize({width,height:800});
 for(const key of ['limit','dynamic','standby','network','limit']){
 await p.evaluate(k=>showTab(k),key);
 const buttons=p.locator('#subTabs button');
 const count=await buttons.count();
 if(count!==({limit:3,dynamic:4,standby:4,network:0}[key]))throw Error('count');
 for(let i=0;i<count;i++){
 await buttons.nth(i).click({timeout:1800});
 const issues=await p.evaluate(()=>{
 const bar=document.getElementById('subTabs');
 return [...bar.children].filter(b=>b.scrollWidth>b.clientWidth+1||b.getAttribute('aria-controls').split(' ').some(id=>!!document.getElementById(id).offsetWidth!==(b.getAttribute('aria-pressed')==='true'))).map(b=>b.textContent)
 });
 if(issues.length)throw Error([width,key,...issues].join(' '));
 if(width===390&&key==='limit'&&i===0)await p.screenshot({path:'tabs55.png'});
 }
 }
 }
 await p.evaluate(async()=>{
 connected=ready=true;busy=false;
 showLimits('1900000 2000000 0 0 0 1 0 0\n1900000 2000000 0 0 0 0\n900000 1400000 1900000 2100000\n1100000 1600000 2000000\n0\n0 900000 500 1 0 -1 0','read');
 preset();
 if($('capA').value!=='1900000'||$('capB').value!=='2000000'||$('capG').value!=='0'||!$('capG').closest('.pair').inert)throw Error('CPU fallback');
 showLimits('1900000 2000000 805 1 0 1 0 1 0 5 1\n1900000 2000000 805 192 6 2\n900000 1400000 1900000 2100000\n1100000 1600000 2000000\n1100 950 805 621 477 321 192\n0 900000 500 1 0 -1 0','read');
 if($('capG').value!=='805'||$('capG').options.length!==8||$('idle').value!=='106'||$('idle').options.length!==3)throw Error('dynamic GPU options');
 showDevice('0 1 1 0 40 1 active 120 2 0.2 900000 1100000 321 0 60 80 900000,1400000,1900000 1100000,1600000 1100,950,805,621,477,321,192 2 6','read');
 if($('idleG').value!=='321'||$('idleG').options.length!==4||$('offA').options.length!==3)throw Error('idle GPU options');
 let state={};request=async(op,arg)=>{
 if(op==='feature'){const [k,v]=arg.split(' ');if(v==='0')state[k]='1 1 1';else delete state[k]}
 if(op==='features')return Object.keys(state).map(k=>k+'\n'+state[k]+'\nend\n').join('');
 if(op==='scalePending')return '[{"name":"键盘","ime":true,"auto":false}]';
 return ''
 };
 power=async()=>{};device=async()=>{};setDoze=async()=>{};readScale=async()=>{};readPane=async()=>{};
 await features();
 for(const [key,pageName,i] of [['caps','limit',1],['touch','limit',2],['thread','home',0],['refresh','dynamic',0],['scale','dynamic',2],['idle','standby',1],['sleep','standby',2]]){
 if(pageName==='home')page(false);else{showTab(pageName);$('subTabs').children[i].click()}
 let visible=Array.from(document.querySelectorAll('.featureRow')).filter(x=>x.offsetWidth);
 if(visible.length!==1||visible[0].id!=='gate_'+key)throw Error('visible '+key+' '+visible.map(x=>x.id));
 let btn=$('toggle_'+key);btn.checked=false;await btn.onchange();
 if(btn.checked||!$(controls[key][0]).inert)throw Error('off '+key);
 if(key==='idle'&&(!$('cpu').checked||!$('gpu').checked))throw Error('lost');
 btn.checked=true;await btn.onchange();if(!btn.checked||$(controls[key][0]).inert)throw Error('on '+key)
 }
 showTab('standby');$('subTabs').children[1].click();suspended={idle:'1 1 1'};paintFeatures();
 $('pendingScale').hidden=true;
 });
 await p.screenshot({path:'inspect.png'});
 await p.evaluate(async()=>{request=async op=>op==='features'?'experimental\ncaps\n1 2 3 4\nend\ndone':op==='inspect'?'CPU · 模拟检查':'';
 await features();
 if($('trialInfo').hidden||!$('restorePreset').disabled)throw Error('trial not indicated');
 await $('inspect').onclick();
 if(!$('probeResult').textContent.includes('模拟检查'))throw Error('diagnostic');
 request=async()=> '[{"name":"键盘","ime":true,"auto":false}]';
 setMaster('off');await pendingScale();if(!$('pendingScale').offsetWidth)throw Error('paused warning')
});
if(faults.length)throw Error(faults.join('; '));console.log('UI regression PASS')
 }finally{await browser.close()}
})().catch(e=>{console.error(e.message);process.exitCode=1})
