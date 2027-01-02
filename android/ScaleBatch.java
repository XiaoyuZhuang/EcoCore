package io.github.xyzhuang.ecocore;
import android.content.*;
import android.content.pm.ApplicationInfo;
import java.io.*;
import java.util.*;
import java.util.regex.*;
import org.json.*;

final class ScaleBatch {
 static SharedPreferences prefs(Context c){return c.getSharedPreferences("renderDefaults",0);}
 static int level(Context c){return prefs(c).getInt("level",100);}
 static Set<String> packages(Context c)throws Exception{
  Set<String> targets=new TreeSet<>();
  for(ApplicationInfo app:c.getPackageManager().getInstalledApplications(0))
   if((app.flags&ApplicationInfo.FLAG_SYSTEM)==0&&app.packageName.matches("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+"))targets.add(app.packageName);
  if(!targets.remove(c.getPackageName()))throw new IOException();
  return targets;
 }
 static Map<String,Set<String>> snapshot()throws Exception{
  Map<String,Set<String>> out=new HashMap<>();
  boolean sawBase=false,sawRatio=false;
  Pattern key=Pattern.compile("name=(DOWNSCALED|DOWNSCALE_[0-9]+|DOWNSCALED_INVERSE);");
  for(String line:RenderScale.run("dumpsys platform_compat | grep 'name=DOWNSCALE'").split("\n")){
   Matcher m=key.matcher(line);if(!m.find())continue;
   String change=m.group(1);
   sawBase|=change.equals("DOWNSCALED");sawRatio|=change.equals("DOWNSCALE_50");
   if(!line.contains("packageOverrides={")){if(line.contains("rawOverrides="))throw new IOException();continue;}
   int start=line.indexOf("packageOverrides={")+"packageOverrides={".length();
   int end=line.indexOf('}',start);
   if(end<start)throw new IOException("Incomplete override list");
   String entries=line.substring(start,end);
   for(String part:entries.split(",")){
    String[] kv=part.trim().split("=");
    if(kv.length==2&&kv[1].equals("true"))out.computeIfAbsent(kv[0],k->new TreeSet<>()).add(change);
   }
  }
  if(!sawBase||!sawRatio)throw new IOException("Incomplete scale table");
  return out;
 }
 static final String INPUT="com.tencent.wetype";
 static boolean protectedInput(String id,Set<String> rules){
  return INPUT.equals(id)&&!rules.contains("DOWNSCALED");
 }
 static String catalog(Context c)throws Exception{
  Map<String,Set<String>> current=null;
  try{current=snapshot();}catch(Exception ignored){}
  Set<String> keyboards=ScaleSwitch.keyboards(c);
  JSONArray list=new JSONArray();
  for(ApplicationInfo app:c.getPackageManager().getInstalledApplications(0)){
   String id=app.packageName;
   if((app.flags&ApplicationInfo.FLAG_SYSTEM)!=0)continue;
   String label=id;
   try{label=app.loadLabel(c.getPackageManager()).toString();}catch(Exception ignored){}
   boolean self=id.equals(c.getPackageName());
   String status=self?"已排除":"待核对";
   if(!self&&current!=null){
    Set<String> have=current.getOrDefault(id,Collections.emptySet());
    int level=100;
    if(have.contains("DOWNSCALED"))
     for(int n:RenderScale.levels)if(n<100&&have.contains("DOWNSCALE_"+n)){level=n;break;}
    if(!have.contains("DOWNSCALED_INVERSE"))status=keyboards.contains(id)&&!have.contains("DOWNSCALED")?"100% · 保留":level+"%";
   }
   list.put(new JSONObject().put("name",self?"EcoCore":label).put("pkg",id).put("status",status));
  }
  return list.toString();
 }
 static synchronized void protectSelf(Context c)throws Exception{
  if(android.os.Build.VERSION.SDK_INT<33)return;
  SharedPreferences p=prefs(c);
  synchronized(RenderScale.class){
   if(!"0".equals(RenderScale.run("am get-current-user").trim()))throw new IOException();
   if(p.contains("known"))resetSelf(c,p);
   Set<String> keys=ScaleSwitch.keyboards(c);
   Set<String> owned=new HashSet<>(p.getStringSet("owned202",Collections.emptySet()));
   keys.retainAll(owned);
   if(keys.isEmpty())return;
   Map<String,Set<String>> current=snapshot();
   boolean failed=false;
   for(String id:keys){
    if(!RenderScale.valid(c,id))continue;
    try{
     Set<String> rules=current.getOrDefault(id,Collections.emptySet());
     int last=p.getInt("last."+id,level(c));
     if(!rules.isEmpty()){
      if(!ScalePolicy.owned(rules,last))continue;
      ScaleSwitch.remember(c,Collections.singleton(id));
      ScaleSwitch.begin(c,current,Collections.singleton(id),100);
      RenderScale.write(c,id,RenderScale.read(c,id),100);
     }
     ScaleSwitch.track(c,Collections.singleton(id),100);
     if(!p.edit().remove("scaleTxn").commit())throw new IOException();
    }catch(Exception ex){failed=true;ScaleSwitch.recover(c);}
   }
   if(failed)throw new IOException();
  }
 }
 static void resetSelf(Context c,SharedPreferences p)throws Exception{
  if(p.getBoolean("selfProtected42",false))return;
  String id=c.getPackageName();
  Set<String> rules=snapshot().getOrDefault(id,Collections.emptySet());
  if(!rules.isEmpty()){
   StringBuilder reset=new StringBuilder("set -e\n");
   for(String k:rules)reset.append("am compat reset --no-kill "+k+" "+id+"\n");
   RenderScale.run(reset.toString());
   if(snapshot().containsKey(id))throw new IOException();
  }
  p.edit().putBoolean("selfProtected42",true).apply();
 }
 static Set<Integer> running()throws Exception{
  Set<Integer> ids=new HashSet<>();
  for(String line:RenderScale.run("ps -A -o UID").split("\n")){
   String uid=line.trim();
   if(uid.matches("[0-9]+"))ids.add(Integer.parseInt(uid));
  }
  if(!ids.contains(android.os.Process.myUid()))throw new IOException();
  return ids;
 }
 static Map<String,Integer> candidates(Context c)throws Exception{
  if(!"0".equals(RenderScale.run("am get-current-user").trim()))throw new IOException();
  Set<Integer> live=running();
  Map<Integer,List<String>> byUid=new HashMap<>();
  for(ApplicationInfo a:c.getPackageManager().getInstalledApplications(0))
   byUid.computeIfAbsent(a.uid,k->new ArrayList<>()).add(a.packageName);
  Set<String> ime=ScaleSwitch.keyboards(c);
  Map<String,Integer> eligible=new TreeMap<>();
  for(int uid:live){
   List<String> names=byUid.get(uid);
   if(uid<10000||uid>=20000||uid==android.os.Process.myUid()||names==null||names.size()!=1)continue;
   String id=names.get(0);
   if(!ime.contains(id)&&RenderScale.valid(c,id)&&c.getPackageManager().getLaunchIntentForPackage(id)!=null)eligible.put(id,uid);
  }
  return eligible;
 }
 static String preview(Context c)throws Exception{
  JSONArray out=new JSONArray();
  for(String id:candidates(c).keySet()){
   String name=id;
   try{name=c.getPackageManager().getApplicationInfo(id,0).loadLabel(c.getPackageManager()).toString();}catch(Exception ignored){}
   out.put(new JSONObject().put("id",id).put("name",name));
  }
  return out.toString();
 }
 static boolean unlocked(Context c){
  return c.getSystemService(android.os.PowerManager.class).isInteractive()&&!c.getSystemService(android.app.KeyguardManager.class).isKeyguardLocked();
 }
 static JSONArray report(Context c)throws Exception{
  Set<Integer> live=null;
  try{live=running();}catch(Exception ignored){}
  JSONObject saved=new JSONObject(prefs(c).getString("restartLog","{}"));
  JSONArray rows=new JSONArray();
  for(Iterator<String> it=saved.keys();it.hasNext();){
   String id=it.next(),name=id,state=saved.getString(id);
   try{
    ApplicationInfo a=c.getPackageManager().getApplicationInfo(id,0);
    name=a.loadLabel(c.getPackageManager()).toString();
    if(state.equals("sent"))state=live==null?"unknown":live.contains(a.uid)?"running":"absent";
   }catch(Exception ex){state="unknown";}
   rows.put(new JSONObject().put("id",id).put("name",name).put("state",state));
  }
  return rows;
 }
 static void restartRunning(Context c,Set<String> verified,Set<String> selected,JSONObject result,boolean recovery)throws Exception{
  JSONObject log=new JSONObject();
  for(String id:selected)log.put(id,"skip");
  prefs(c).edit().putString("restartLog",log.toString()).commit();
  Map<String,Integer> live=candidates(c);
  verified.retainAll(live.keySet());
  boolean launched=false;
  try{
   for(String id:verified){
    if(!unlocked(c)||(!recovery&&!ScaleSwitch.enabled(c)))break;
    try{
     Intent intent=c.getPackageManager().getLaunchIntentForPackage(id);
     ComponentName component=intent==null?null:intent.getComponent();
     if(component==null||!id.equals(component.getPackageName())||!component.flattenToString().matches("[A-Za-z0-9_.$/]+"))continue;
     if(!RenderScale.valid(c,id)||!running().contains(live.get(id))||ScaleSwitch.keyboards(c).contains(id)
         ||c.getPackageManager().getApplicationInfo(id,0).uid!=live.get(id)
         ||!"0".equals(RenderScale.run("am get-current-user").trim()))continue;
     log.put(id,"unknown");
     prefs(c).edit().putString("restartLog",log.toString()).commit();
     launched=true;
     String response=RenderScale.run("am force-stop --user 0 "+id+" && am start --user 0 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n '"+component.flattenToString()+"'");
     log.put(id,response.contains("Error:")||response.contains("Exception")?"failed":"sent");
     android.os.SystemClock.sleep(450);
    }catch(Exception e){log.put(id,"failed");}
    prefs(c).edit().putString("restartLog",log.toString()).apply();
   }
  }finally{
   prefs(c).edit().putString("restartLog",log.toString()).commit();
   if(launched&&unlocked(c)){
    try{RenderScale.run("am start --user 0 --activity-reorder-to-front --activity-single-top -n "+c.getPackageName()+"/.MainActivity");}catch(Exception ignored){}
    android.os.SystemClock.sleep(1500);
   }
  }
  result.put("report",report(c));
 }
 static String batch(Context c,int n,boolean automatic,Set<String> selected)throws Exception{
  synchronized(RenderScale.class){
   ScaleSwitch.recover(c);
   SharedPreferences p=prefs(c);
   if(!ScaleSwitch.enabled(c))throw new IOException();
   if(automatic)n=level(c);
   final int goal=n;
   if(!Arrays.stream(RenderScale.levels).anyMatch(v->v==goal)||DarkService.prefs(c).getBoolean("paused",false))throw new IOException();
   Set<String> all=packages(c),targets=new TreeSet<>(all);
   if(automatic){
    Set<String> known=p.getStringSet("known",Collections.emptySet());
    targets.removeAll(known);
    if(targets.isEmpty()||n==100){if(!known.equals(all))p.edit().putStringSet("known",all).apply();return "";}
   }
   String supported=RenderScale.run("dumpsys platform_compat | grep 'name=DOWNSCALE' | cut -d';' -f2");
   if(!supported.contains("name=DOWNSCALED\n")||!supported.contains("name=DOWNSCALE_"+(n==100?55:n)+"\n"))throw new IOException();
   Map<String,Set<String>> old=snapshot();
   targets.removeAll(ScaleSwitch.keyboards(c));
   Set<String> want=new HashSet<>();
   if(n!=100){want.add("DOWNSCALED");want.add("DOWNSCALE_"+n);}
   StringBuilder sh=new StringBuilder();
   Set<String> skipped=new TreeSet<>();
   Set<String> changed=new TreeSet<>();
   for(String id:targets){
    Set<String> prior=old.getOrDefault(id,Collections.emptySet());
    if(!prior.equals(want)&&!prior.contains("DOWNSCALED_INVERSE")&&(!automatic||prior.isEmpty()))changed.add(id);
   }
   if(!"0".equals(RenderScale.run("am get-current-user").trim()))throw new IOException();
   ScaleSwitch.remember(c,changed);
   ScaleSwitch.begin(c,old,changed,n);
   for(String id:targets){
    Set<String> have=old.getOrDefault(id,Collections.emptySet());
    if(have.contains("DOWNSCALED_INVERSE")||(automatic&&!have.isEmpty())){skipped.add(id);continue;}
    if(have.equals(want))continue;
    if(!DarkLists.thirdParty(c,id)){skipped.add(id);continue;}
    for(String k:want)if(!have.contains(k))sh.append("am compat enable --no-kill "+k+" "+id+" >/dev/null || true\n");
    for(String k:have)if(!want.contains(k))sh.append("am compat reset --no-kill "+k+" "+id+" >/dev/null || true\n");
    if(sh.length()>16000){RenderScale.run(sh.toString());sh.setLength(0);}
   }
   if(sh.length()>0)RenderScale.run(sh.toString());
   Map<String,Set<String>> after=snapshot();
   JSONArray failed=new JSONArray();
   for(String id:targets)if(!after.getOrDefault(id,Collections.emptySet()).equals(want)&&!(automatic&&skipped.contains(id)))failed.put(id);
   Set<String> applied=new HashSet<>(changed);
   for(int i=0;i<failed.length();i++)applied.remove(failed.getString(i));
   if(failed.length()>0)ScaleSwitch.recover(c);
   else{
    ScaleSwitch.track(c,applied,n);
    if(!p.edit().remove("scaleTxn").commit())throw new IOException();
   }
   Set<String> owned=new HashSet<>(p.getStringSet("owned202",Collections.emptySet()));
   for(String id:targets)if(after.getOrDefault(id,Collections.emptySet()).isEmpty())owned.remove(id);
   SharedPreferences.Editor updated=p.edit().putStringSet("owned202",owned).putStringSet("known",all);
   if(!automatic){
    if(failed.length()==0)updated.putInt("level",goal);
    updated.putBoolean("auto202",failed.length()==0&&goal!=100);
   }
   updated.apply();
   JSONObject result=new JSONObject().put("total",targets.size()).put("failed",failed).put("level",level(c));
   if(!automatic&&!selected.isEmpty()){
    Set<String> verified=new TreeSet<>(targets);
    verified.retainAll(changed);verified.retainAll(selected);verified.removeAll(skipped);
    for(int i=0;i<failed.length();i++)verified.remove(failed.getString(i));
    try{restartRunning(c,verified,selected,result,false);}catch(Exception ex){result.put("report",report(c));}
   }
   return result.toString();
  }
 }
 static void sync(Context c){
  if(android.os.Build.VERSION.SDK_INT<33)return;
  if(!prefs(c).getBoolean("auto202",false)||!ScaleSwitch.enabled(c))return;
  try{batch(c,100,true,Collections.emptySet());}catch(Exception e){android.util.Log.w("EcoScale","Default unavailable",e);}
 }
}
