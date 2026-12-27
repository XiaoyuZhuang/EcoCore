const curveUI=(()=>{
 const plot=$('cePlot'),msg=$('ceMsg'),bar=$('ceBar'),lux=$('ceLux'),pct=$('cePct');
 let original=[],saved=[],draft=[],index=7,history=[],drag=null,sliding=null,working=false,loaded=false;
 const copy=a=>a.map(p=>p.slice());
 const clamp=(v,a,b)=>Math.min(b,Math.max(a,v));
 const percent=y=>{const t=y*12/255;return 100*(t<=1?.5*Math.sqrt(t):.17883277*Math.log(t-.28466892)+.55991073)};
 const code=p=>{const g=p/100;return clamp((g<=.5?4*g*g:Math.exp((g-.55991073)/.17883277)+.28466892)*255/12,4,255)};
 const serialize=a=>a.map(([x,y])=>x+','+Number(y.toFixed(6))).join('\n');
 const changed=()=>serialize(draft)!==serialize(saved);
// Same monotone Hermite interpolation as BrightnessPolicy.Smooth.
 function spline(a){
  const x=a.map(p=>Math.log1p(p[0])),m=x.map(()=>0);
  const d=x.slice(1).map((v,i)=>(a[i+1][1]-a[i][1])/(v-x[i]));
  for(let i=1;i<x.length-1;i++){
   if(d[i-1]<=0||d[i]<=0)continue;
   const l=x[i]-x[i-1],r=x[i+1]-x[i];
   m[i]=3*(l+r)/((l+2*r)/d[i-1]+(2*l+r)/d[i]);
  }
  return lux=>{
   if(lux<=0)return a[0][1];
   const v=Math.log1p(lux);
   for(let i=1;i<x.length;i++){
    if(v>x[i])continue;
    const h=x[i]-x[i-1],t=(v-x[i-1])/h,u=1-t;
    return a[i-1][1]+(a[i][1]-a[i-1][1])*t*t*(3-2*t)+h*t*u*(u*m[i-1]-t*m[i]);
   }
   return a[a.length-1][1]
  }
 }
 // Retain the endpoints and points with the largest visible error when reducing.
 function resize(a,n){
  if(a.length===n)return copy(a);
  const fn=spline(a),last=a[a.length-1][0];
  if(last<n-1)throw Error('末点照度过小，请先提高末点照度。');
  if(n<a.length){
   const out=[a[0],a[a.length-1]];
   while(out.length<n){
    const fit=spline(out);
    let best=null,score=-1;
    for(const p of a){
     if(out.includes(p))continue;
     const gap=Math.min(...out.map(q=>Math.abs(Math.log1p(q[0])-Math.log1p(p[0]))));
     const error=Math.abs(percent(p[1])-percent(fit(p[0])))+.35*gap;
     if(error>score){score=error;best=p}
    }
    out.push(best);out.sort((u,v)=>u[0]-v[0]);
   }
   return copy(out);
  }
  const out=copy(a);
  while(out.length<n){
   let at=0,gap=-1;
   for(let i=1;i<out.length;i++){
    const l=out[i-1][0],r=out[i][0],width=Math.log1p(r)-Math.log1p(l);
    if(r-l>1&&width>gap){gap=width;at=i}
   }
   const l=out[at-1][0],r=out[at][0],v=clamp(Math.round(Math.sqrt((1+l)*(1+r))-1),l+1,r-1);
   out.splice(at,0,[v,clamp(fn(v),out[at-1][1],out[at][1])])
  }
  return out;
 }
 let sourceView=null;
 const counts=[9,18,35];
 function switchCount(n){
  if(!loaded||working||n===draft.length)return;
  const selected=draft[index][0];
  try{
   if(!sourceView)sourceView=copy(draft);
   const next=resize(sourceView,n);
   remember();draft=next;
   index=draft.reduce((k,p,i)=>Math.abs(p[0]-selected)<Math.abs(draft[k][0]-selected)?i:k,0);
   paint();
   msg.textContent='中间亮度已自动平滑，保存后生效。';
  }catch(e){msg.textContent=e.message}
 }
 for(const n of counts)$('ceCount'+n).onclick=()=>switchCount(n);

 function parse(data){
  const lines=data.trim().split('\n').filter(Boolean);
  if(lines[0]==='lux,brightness255')lines.shift();
  const out=lines.map(l=>l.split(',').map(Number));
  if(!counts.includes(out.length)||out.some(([x,y],i)=>!Number.isInteger(x)||x>99999||!(y>=4&&y<=255)||
   (i===0?x!==0:x<=out[i-1][0]||y<out[i-1][1])))throw Error('无法读取完整曲线，请刷新后重试');
  return out;
 }
 function update(data){
  const [a,b]=data.split('CUSTOM');
  const source=parse(a), current=b&&b.trim()?parse(b):copy(source);
  if(source.length!==35)throw Error("系统曲线需要 35 个点");
  sourceView=null;original=source;saved=current;draft=copy(saved);loaded=true;history=[];paint();
 }
 function remember(){
  if(!history.length||serialize(history[history.length-1])!==serialize(draft))history.push(copy(draft));
  if(history.length>50)history.shift();
  msg.textContent='';
 }
 function paint(){
  if(!loaded)return;
  const end=draft.length-1;
  index=clamp(index,0,end);
  for(const n of counts)$('ceCount'+n).setAttribute('aria-pressed',String(n===draft.length));
  const max=Math.max(original[34][0],draft[draft.length-1][0]),x=v=>37+277*Math.log1p(v)/Math.log1p(max),y=v=>173-1.54*percent(v);
  const points=a=>{
   const fn=spline(a),span=Math.log1p(max),all=a.map(p=>p[0]);
   for(let i=0;i<=230;i++)all.push(Math.expm1(i*span/230));
   return all.sort((u,v)=>u-v).map(v=>x(v).toFixed(2)+','+y(fn(v)).toFixed(2)).join(' ');
  };
  const [l,c]=draft[index],p=percent(c).toFixed(1),cx=x(l),cy=y(c);
  let svg='';
  for(const k of [25,50,75,100]){
   const py=173-k*1.54;
   svg+='<path d="M37 '+py+'H314" stroke="var(--rail)"/><text x="30" y="'+(py+4)+'" text-anchor="end">'+k+'%</text>';
  }
  for(const k of [0,10,100,1000,10000]){
   svg+='<text x="'+x(k)+'" y="192" text-anchor="middle">'+(k>=1000?k/1000+'k':k)+'</text>';
  }
  svg+='<text x="320" y="192" text-anchor="end">lux</text>';
  svg+='<polygon points="37,173 '+points(draft)+' 314,173" fill="var(--green)" opacity=".08"/>';
  svg+='<polyline points="'+points(draft)+'" stroke="var(--green)" fill="none" stroke-width="2.4"/>';
  svg+='<polyline points="'+points(original)+'" stroke="var(--dim)" fill="none" stroke-dasharray="4 4" stroke-width="1.3"/>';
  svg+='<path d="M'+cx+' '+cy+'V173" stroke="var(--accent)" stroke-dasharray="3 4"/>';
  for(const [lx,v] of draft)svg+='<circle cx="'+x(lx)+'" cy="'+y(v)+'" r="2.7" stroke="var(--sub)" fill="var(--green)"/>';
  plot.innerHTML=svg+'<circle cx="'+cx+'" cy="'+cy+'" r="9" fill="var(--green)" opacity=".3"/><circle cx="'+cx+'" cy="'+cy+'" r="5" stroke="var(--card)" stroke-width="2" fill="var(--accent)"/>';
  $('ceIndex').textContent='第 '+(index+1)+' / '+draft.length+' 点';
  $('cePrev').disabled=index===0;$('ceNext').disabled=index===end;
  $('ceRef').textContent='系统默认　'+l+' lux　·　'+percent(spline(original)(l)).toFixed(1)+'%';
  lux.min=index?draft[index-1][0]+1:0;lux.max=index<end?draft[index+1][0]-1:99999;
  lux.disabled=!index;lux.value=l;pct.value=p;bar.value=p;
  bar.style.setProperty('--fill',(bar.value-bar.min)*100/(bar.max-bar.min)+'%');
  $('ceDirty').textContent=changed()?'未保存':serialize(saved)===serialize(original)?'默认':'已保存';
  $('ceSave').disabled=!changed();$('ceUndo').disabled=!history.length;
 }
 function setBrightness(value){
  const v=code(clamp(value,+bar.min,100));
  sourceView=null;draft[index][1]=v;
  for(let i=0;i<index;i++)draft[i][1]=Math.min(draft[i][1],v);
  for(let i=index+1;i<draft.length;i++)draft[i][1]=Math.max(draft[i][1],v);
  paint();
 }
 function select(i){index=clamp(i,0,draft.length-1);msg.textContent='';paint()}
 $('cePrev').onclick=()=>select(index-1);$('ceNext').onclick=()=>select(index+1);
 $('ceUndo').onclick=()=>{if(history.length){sourceView=null;draft=history.pop();msg.textContent='';paint()}};
 lux.onchange=()=>{
  if(!lux.value||!Number.isInteger(+lux.value)||+lux.value<+lux.min||+lux.value>+lux.max){
   msg.textContent='此点照度范围为 '+lux.min+'～'+lux.max+' lux';paint();return
  }
  remember();sourceView=null;draft[index][0]=+lux.value;paint()
 };
 pct.onchange=()=>{if(!pct.value||+pct.value<+bar.min||+pct.value>100){msg.textContent='亮度范围为 '+bar.min+'%～100%';paint();return}remember();setBrightness(+pct.value)};
 bar.oninput=()=>{if(!sliding){remember();sliding=copy(draft)}draft=copy(sliding);setBrightness(+bar.value)};
 bar.onchange=()=>{sliding=null};
 plot.onpointerdown=e=>{
  if(!loaded||!e.isPrimary)return;
  const rect=plot.getBoundingClientRect(), px=(e.clientX-rect.left)*330/rect.width,py=(e.clientY-rect.top)*203/rect.height;
  const span=Math.log1p(Math.max(original[34][0],draft[draft.length-1][0]));
  const dist=draft.map(([l,c])=>Math.hypot(px-37-277*Math.log1p(l)/span,py-173+1.54*percent(c)));
  plot.setPointerCapture(e.pointerId);select(dist.indexOf(Math.min(...dist)));
  drag={id:e.pointerId,y:e.clientY,p:percent(draft[index][1]),height:rect.height,start:copy(draft),moving:false};
 };
 plot.onpointermove=e=>{
  if(!drag||drag.id!==e.pointerId)return;
  if(!drag.moving){if(Math.abs(e.clientY-drag.y)<4)return;remember();drag.moving=true}
  draft=copy(drag.start);setBrightness(drag.p+(drag.y-e.clientY)*203/(drag.height*1.54));
 };
 plot.onlostpointercapture=()=>{drag=null};
 async function run(action){
  if(working)return;
  working=true;$('curveEditor').inert=true;msg.textContent=action==='read'?'正在读取系统曲线…':'正在保存…';
  const before=copy(draft);
  try{
   const result=action==='read'?await request('curveRead'):await request('curveSave',action==='reset'?'default':serialize(draft));
   update(result);
   if(action==='reset'&&before.length&&serialize(before)!==serialize(draft)){history.push(before);paint()}
   msg.textContent=action==='read'?'':action==='reset'?'已恢复系统默认曲线，可撤销后重新保存。':$('dimOn').checked?'已保存，曲线调光时生效。':'曲线已保存，开启调光后生效。';
   if(action!=='read')Eco.tap(1)
  }catch(e){msg.textContent=e.message}
  finally{working=false;$('curveEditor').inert=false;$('ceControls').hidden=!loaded}
 }
 $('ceReset').onclick=()=>run('reset');$('ceSave').onclick=()=>run('save');
 return {open(){if(!loaded&&!working)run('read')}}
})();

