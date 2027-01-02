package io.github.xyzhuang.ecocore;
import android.content.*;
import android.os.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.util.*;
import java.util.regex.*;

final class RenderScale {
 static final int[] levels={100,90,85,80,75,70,65,60,55,50,45,40,35,30};
 static boolean valid(Context c,String id){
  return id.matches("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+")&&!id.equals(c.getPackageName())&&DarkLists.thirdParty(c,id);
 }
 static String run(String cmd)throws Exception{
  java.lang.Process pr=new ProcessBuilder("su","-c",cmd).redirectErrorStream(true).start();
  try(BufferedReader r=new BufferedReader(new InputStreamReader(pr.getInputStream()))){
   StringBuilder out=new StringBuilder();String line;
   while((line=r.readLine())!=null)out.append(line).append('\n');
   if(pr.waitFor()!=0)throw new IOException();
   return out.toString();
  }finally{pr.destroy();}
 }
 static class State{
  boolean enabled;
  List<Integer> sizes=new ArrayList<>();
  int value(){return enabled&&!sizes.isEmpty()?Collections.max(sizes):100;}
 }
 static State read(Context c,String id)throws Exception{
  if(!valid(c,id))throw new IOException();
  State s=new State();
  Pattern pkg=Pattern.compile("(?:\\{|,\\s*)"+Pattern.quote(id)+"=true[,}]");
  int found=0;
  for(String line:run("dumpsys platform_compat | grep 'name=DOWNSCALE'").split("\n")){
   if(line.contains("name=DOWNSCALED;"))found++;
   if(line.contains("name=DOWNSCALE_50;"))found++;
   if(!pkg.matcher(line).find())continue;
   if(line.contains("name=DOWNSCALED_INVERSE;"))throw new IOException();
   if(line.contains("name=DOWNSCALED;"))s.enabled=true;
   Matcher m=Pattern.compile("name=DOWNSCALE_(\\d+);").matcher(line);
   if(m.find())s.sizes.add(Integer.parseInt(m.group(1)));
  }
  if(found!=2)throw new IOException();
  return s;
 }
 static void write(Context c,String id,State old,int n)throws Exception{
  StringBuilder b=new StringBuilder("set -e\n");
  if(n!=100&&!old.sizes.contains(n))b.append("am compat enable --no-kill DOWNSCALE_"+n+" "+id+"\n");
  for(int k:old.sizes)if(k!=n)b.append("am compat reset --no-kill DOWNSCALE_"+k+" "+id+"\n");
  if(old.enabled!=(n!=100))b.append("am compat "+(n==100?"reset":"enable")+" --no-kill DOWNSCALED "+id+"\n");
  run(b.toString());
  State check=read(c,id);
  if(check.value()!=n||check.enabled!=(n!=100)||check.sizes.size()!=(n==100?0:1))throw new IOException();
 }
 static synchronized void apply(Context c,String id,int n,boolean reopen)throws Exception{
  if(!ScaleSwitch.enabled(c)||!Arrays.stream(levels).anyMatch(x->x==n)||DarkService.prefs(c).getBoolean("paused",false))throw new IOException();
  ScaleSwitch.recover(c);
  if(ScaleSwitch.keyboards(c).contains(id)&&(n!=100||reopen))throw new IOException();
  Intent launch=c.getPackageManager().getLaunchIntentForPackage(id);
  if(reopen&&(launch==null||launch.getComponent()==null))throw new IOException();
  State old=read(c,id);
  if(old.value()==n&&old.sizes.size()==(n==100?0:1)&&old.enabled==(n!=100))return;
  if(!"0".equals(run("am get-current-user").trim()))throw new IOException();
  ScaleSwitch.remember(c,Collections.singleton(id));
  ScaleSwitch.begin(c,ScaleBatch.snapshot(),Collections.singleton(id),n);
  try{
   write(c,id,old,n);
   ScaleSwitch.track(c,Collections.singleton(id),n);
   if(!ScaleBatch.prefs(c).edit().remove("scaleTxn").commit())throw new IOException();
  }catch(Exception e){ScaleSwitch.recover(c);throw e;}
  if(reopen){
   String component=launch.getComponent().flattenToString();
   if(!component.matches("[A-Za-z0-9_.$/]+"))throw new IOException();
   run("am start -S --user 0 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n '"+component+"'");
  }
 }
 final DarkService d;
 TextView bar;
 View panel;
 volatile String target="";
 boolean saving;
 RenderScale(DarkService service){d=service;}
 boolean enabled(){return ScaleSwitch.enabled(d)&&d.p.getBoolean("scaleBar",false)&&!d.p.getBoolean("paused",false)&&android.provider.Settings.canDrawOverlays(d);}
 void track(String id){
  String next=enabled()&&d.allowed(id)&&valid(d,id)?id:"";
  if(!target.equals(next))d.ui.post(()->show(next));
 }
 int dp(int n){return d.dp(n);}
 WindowManager.LayoutParams params(int w,int h){
  WindowManager.LayoutParams a=new WindowManager.LayoutParams(w,h,WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
   WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE|WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,PixelFormat.TRANSLUCENT);
  a.gravity=Gravity.TOP|Gravity.LEFT;a.setTitle("EcoScale");return a;
 }
 GradientDrawable bg(int color,int r){
  GradientDrawable g=new GradientDrawable();g.setColor(color);g.setCornerRadius(dp(r));return g;
 }
 void close(){if(panel!=null){d.wm.removeViewImmediate(panel);panel=null;}}
 void show(String id){
  close();target="";
  if(bar!=null){d.wm.removeViewImmediate(bar);bar=null;}
  if(id.isEmpty()||d.closed||!enabled())return;
  TextView v=new TextView(d);v.setForceDarkAllowed(false);v.setContentDescription("调整应用渲染比例");
  GradientDrawable track=bg(0xff32e1be,4);track.setStroke(dp(1),0xff123e43);
  v.setBackground(new android.graphics.drawable.InsetDrawable(track,dp(3),dp(4),dp(11),dp(4)));
  WindowManager.LayoutParams a=params(dp(22),dp(48));
  int max=Math.max(1,d.getResources().getDisplayMetrics().heightPixels-dp(120));
  a.y=Math.round(max*d.p.getFloat("scaleY",.52f));
  v.setOnClickListener(x->{if(panel!=null)close();else if(!saving)open(id);});
  v.setOnTouchListener(new View.OnTouchListener(){
   int y;float start;boolean drag;
   public boolean onTouch(View x,MotionEvent e){
    switch(e.getActionMasked()){
     case 0:start=e.getRawY();y=a.y;drag=false;break;
     case 2:int delta=(int)(e.getRawY()-start);
      if(Math.abs(delta)>ViewConfiguration.get(d).getScaledTouchSlop())drag=true;
      if(drag){close();a.y=Math.max(0,Math.min(max,y+delta));d.wm.updateViewLayout(v,a);}break;
     case 1:if(drag)d.p.edit().putFloat("scaleY",(float)a.y/max).apply();else v.performClick();break;
    }return true;
   }
  });
  try{d.wm.addView(v,a);bar=v;target=id;}catch(Exception ignored){}
 }
 TextView label(String text){
  TextView v=new TextView(d);v.setText(text);v.setTextSize(14);v.setTextColor(Color.WHITE);v.setGravity(Gravity.CENTER);
  v.setPadding(dp(3),dp(8),dp(3),dp(8));return v;
 }
 void open(String id){
  d.jobs.execute(()->{
   try{
    int value=read(d,id).value();
    String name=d.getPackageManager().getApplicationInfo(id,0).loadLabel(d.getPackageManager()).toString();
    d.ui.post(()->{if(id.equals(target)&&panel==null&&!d.closed)menu(id,name,value);});
   }catch(Exception ex){d.toast("读取缩放失败，请核对 Root 权限");}
  });
 }
 void menu(String id,String name,int current){
  LinearLayout box=new LinearLayout(d);box.setOrientation(1);box.setPadding(dp(10),dp(6),dp(10),dp(8));
  box.addView(label(name+" · 当前 "+current+"%"));
  int[] selected={current};
  ArrayList<TextView> choices=new ArrayList<>();
  LinearLayout row=null;
  for(int n:levels){
   if(choices.size()%4==0){row=new LinearLayout(d);box.addView(row);}
   TextView v=label(n+"%");choices.add(v);
   row.addView(v,new LinearLayout.LayoutParams(0,dp(40),1));
   v.setOnClickListener(x->{selected[0]=n;for(TextView t:choices)t.setBackground(t==v?bg(0xff087965,9):null);});
   if(n==current)v.performClick();
  }
  box.addView(label("100% 恢复默认 · 重开会丢失未保存内容"));
  LinearLayout actions=new LinearLayout(d);box.addView(actions);
  TextView cancel=label("关闭"),ok=label("应用并重开");ok.setBackground(bg(0xff087965,10));
  actions.addView(cancel,new LinearLayout.LayoutParams(0,dp(44),1));actions.addView(ok,new LinearLayout.LayoutParams(0,dp(44),2));
  cancel.setOnClickListener(v->close());
  ok.setOnClickListener(v->{
   close();if(saving||selected[0]==current)return;saving=true;
   d.jobs.execute(()->{
    try{
     if(!enabled()||!d.awake()||!d.ask("?").split("\\|",2)[0].equals(id)){d.toast("前台应用已变化");return;}
     apply(d,id,selected[0],true);d.toast("渲染比例 "+selected[0]+"%");
    }catch(Exception e){d.toast("请核对渲染比例，必要时手动重开应用");}
    finally{d.ui.post(()->saving=false);}
   });
  });
  ScrollView scroll=new ScrollView(d);scroll.setForceDarkAllowed(false);scroll.addView(box);scroll.setBackground(bg(0xfa172632,16));
  android.util.DisplayMetrics m=d.getResources().getDisplayMetrics();
  WindowManager.LayoutParams a=params(Math.min(dp(288),m.widthPixels-dp(48)),Math.min(dp(350),m.heightPixels-dp(80)));
  a.gravity=Gravity.CENTER_VERTICAL|Gravity.LEFT;a.x=dp(24);
  try{d.wm.addView(scroll,a);panel=scroll;}catch(Exception ignored){}
 }
}
