package io.github.xyzhuang.ecocore;

import android.content.*;
import android.content.pm.ApplicationInfo;
import android.view.inputmethod.*;
import java.util.*;
import java.io.IOException;
import org.json.*;

final class ScaleSwitch {
 static SharedPreferences prefs(Context c){return ScaleBatch.prefs(c);}
 static void init(Context c)throws Exception{
  synchronized(RenderScale.class){
   SharedPreferences p=prefs(c);
   if(p.contains("owned202"))return;
   Set<String> owned=new HashSet<>();
   if(p.contains("known")&&ScaleBatch.level(c)!=100&&android.os.Build.VERSION.SDK_INT>=33){
    Map<String,Set<String>> old=ScaleBatch.snapshot();
    for(String id:p.getStringSet("known",Collections.emptySet())){
     Set<String> rules=old.get(id);
     if(rules!=null&&rules.size()==2&&rules.contains("DOWNSCALED")&&rules.contains("DOWNSCALE_"+ScaleBatch.level(c)))owned.add(id);
    }
   }
   JSONObject saved=new JSONObject(p.getString("suspended","{}"));
   for(Iterator<String> it=saved.keys();it.hasNext();)owned.add(it.next());
   SharedPreferences.Editor e=p.edit().putStringSet("owned202",owned);
   if(!p.contains("off")&&!p.contains("suspended")&&owned.isEmpty())e.putBoolean("off",true);
   if(!e.commit())throw new IOException();
  }
 }
 // Caller holds RenderScale.class. Commit before the first compat command.
 static void begin(Context c,Map<String,Set<String>> before,Collection<String> ids,int n)throws Exception{
  if(ids.isEmpty())return;
  SharedPreferences p=prefs(c);
  if(p.contains("scaleTxn"))throw new IOException();
  JSONObject entries=new JSONObject();
  for(String id:ids)entries.put(id,new JSONObject().put("uid",c.getPackageManager().getApplicationInfo(id,0).uid)
    .put("before",new JSONArray(before.getOrDefault(id,Collections.emptySet()))));
  if(!p.edit().putString("scaleTxn",new JSONObject().put("level",n).put("apps",entries).toString()).commit())throw new IOException();
 }
 static void recover(Context c)throws Exception{
  synchronized(RenderScale.class){
   SharedPreferences p=prefs(c);
   if(!p.contains("scaleTxn"))return;
   if(!"0".equals(RenderScale.run("am get-current-user").trim()))throw new IOException();
   JSONObject txn=new JSONObject(p.getString("scaleTxn","{}")),entries=txn.getJSONObject("apps");
   int n=txn.getInt("level");
   Set<String> goal=new HashSet<>(),done=new HashSet<>(),keys=keyboards(c);
   if(n!=100){goal.add("DOWNSCALED");goal.add("DOWNSCALE_"+n);}
   Map<String,Set<String>> current=ScaleBatch.snapshot();
   boolean retry=false;
   for(Iterator<String> it=entries.keys();it.hasNext();){
    String id=it.next();
    try{
     JSONObject item=entries.getJSONObject(id);
     if(!RenderScale.valid(c,id)||item.getInt("uid")!=c.getPackageManager().getApplicationInfo(id,0).uid){it.remove();continue;}
     Set<String> have=current.getOrDefault(id,Collections.emptySet()),before=new HashSet<>();
     JSONArray arr=item.getJSONArray("before");
     for(int j=0;j<arr.length();j++)before.add(arr.getString(j));
     ScalePolicy.Action action=ScalePolicy.decide(before,goal,have,keys.contains(id));
     if(action==ScalePolicy.Action.KEEP){it.remove();continue;}
     if(action==ScalePolicy.Action.COMMIT){done.add(id);it.remove();continue;}
     if(action==ScalePolicy.Action.RESET_IME)before.clear();
     remember(c,Collections.singleton(id));
     StringBuilder script=new StringBuilder("set -e\n");
     append(script,id,have,before);
     RenderScale.run(script.toString());
     if(!before.equals(ScaleBatch.snapshot().getOrDefault(id,Collections.emptySet())))throw new IOException();
     it.remove();
    }catch(Exception failure){retry=true;}
   }
   track(c,done,n);
   SharedPreferences.Editor e=p.edit();
   if(retry)e.putString("scaleTxn",txn.toString());else e.remove("scaleTxn");
   if(!e.commit()||retry)throw new IOException();
  }
 }
 static void append(StringBuilder b,String id,Set<String> have,Set<String> want)throws Exception{
  if(!id.matches("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+"))throw new IOException();
  for(String k:want)if(!k.matches("DOWNSCALED|DOWNSCALE_[0-9]+"))throw new IOException();
  for(String k:have)if(!want.contains(k))b.append("am compat reset --no-kill "+k+" "+id+" || echo failed\n");
  for(String k:want)if(!have.contains(k))b.append("am compat enable --no-kill "+k+" "+id+" || echo failed\n");
 }
 static void track(Context c,Collection<String> ids,int level)throws Exception{
  SharedPreferences p=prefs(c);
  Set<String> owned=new HashSet<>(p.getStringSet("owned202",Collections.emptySet()));
  SharedPreferences.Editor e=p.edit();
  for(String id:ids){
   if(level==100){owned.remove(id);e.remove("last."+id);}
   else{owned.add(id);e.putInt("last."+id,level);}
  }
  if(!e.putStringSet("owned202",owned).commit())throw new IOException();
 }
 static boolean enabled(Context c){
  return !prefs(c).contains("switchTxn")&&!prefs(c).getBoolean("off",false)&&!prefs(c).contains("suspended")&&!DarkService.prefs(c).getBoolean("paused",false);
 }
 static Set<String> keyboards(Context c){
  Set<String> ids=new HashSet<>();
  ids.add(ScaleBatch.INPUT);
  for(InputMethodInfo info:c.getSystemService(InputMethodManager.class).getInputMethodList())ids.add(info.getPackageName());
  for(android.content.pm.ResolveInfo r:c.getPackageManager().queryIntentServices(new Intent("android.view.InputMethod"),android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS))
   if(r.serviceInfo!=null)ids.add(r.serviceInfo.packageName);
  String ime=android.provider.Settings.Secure.getString(c.getContentResolver(),"default_input_method");
  if(ime!=null)ids.add(ime.split("/")[0]);
  return ids;
 }
 static Map<Integer,Set<String>> live()throws Exception{
  Map<Integer,Set<String>> out=new HashMap<>();
  for(String row:RenderScale.run("ps -A -o UID,PID").split("\n")){
   String[] v=row.trim().split("\\s+");
   if(v.length==2&&v[0].matches("[0-9]+")&&v[1].matches("[0-9]+"))
    out.computeIfAbsent(Integer.valueOf(v[0]),k->new HashSet<>()).add(v[1]);
  }
  if(!out.containsKey(android.os.Process.myUid()))throw new IOException();
  return out;
 }
 static void remember(Context c,Collection<String> ids)throws Exception{
  if(ids.isEmpty())return;
  SharedPreferences p=prefs(c);
  Map<Integer,Set<String>> procs=live();
  JSONObject pending=new JSONObject(p.getString("pending","{}"));
  JSONObject uids=new JSONObject(p.getString("pendingUids","{}"));
  for(String id:ids){
   int uid=c.getPackageManager().getApplicationInfo(id,0).uid;
   if(procs.containsKey(uid)){
    pending.put(id,new JSONArray(procs.get(uid)));
    uids.put(id,uid);
   }
  }
  if(!p.edit().putString("pendingUids",uids.toString()).putString("pending",pending.toString()).commit())throw new IOException();
 }
 static JSONArray pending(Context c,boolean restart)throws Exception{
  synchronized(RenderScale.class){
   SharedPreferences p=prefs(c);
   JSONObject pending=new JSONObject(p.getString("pending","{}"));
  JSONObject uids=new JSONObject(p.getString("pendingUids","{}"));
   JSONArray rows=new JSONArray();
   if(pending.length()==0)return rows;
   Set<String> keys=keyboards(c),safe=ScaleBatch.candidates(c).keySet(),targets=new TreeSet<>();
   Map<Integer,Set<String>> procs=live();
   for(Iterator<String> it=pending.keys();it.hasNext();){
    String id=it.next();
    if(!RenderScale.valid(c,id)){it.remove();continue;}
    ApplicationInfo app=c.getPackageManager().getApplicationInfo(id,0);
    Set<String> now=procs.getOrDefault(app.uid,Collections.emptySet());
    JSONArray before=pending.getJSONArray(id);
    boolean stale=false;
    for(int i=0;i<before.length();i++)if(now.contains(before.getString(i)))stale=true;
    if(!stale){it.remove();continue;}
    boolean auto=safe.contains(id)&&!keys.contains(id)&&uids.optInt(id,-1)==app.uid;
    if(auto)targets.add(id);
    rows.put(new JSONObject().put("name",app.loadLabel(c.getPackageManager()).toString()).put("auto",auto).put("ime",keys.contains(id)));
   }
   for(Iterator<String> it=uids.keys();it.hasNext();)if(!pending.has(it.next()))it.remove();
   p.edit().putString("pendingUids",uids.toString()).putString("pending",pending.toString()).apply();
   if(restart&&!targets.isEmpty()){
    ScaleBatch.restartRunning(c,targets,new TreeSet<>(targets),new JSONObject(),true);
    return pending(c,false);
   }
   return rows;
  }
 }
 static void change(Context c,boolean on,boolean global)throws Exception{
  if(android.os.Build.VERSION.SDK_INT<33)return;
  synchronized(RenderScale.class){
   SharedPreferences p=prefs(c);
   recover(c);
   if(global&&p.getBoolean("off",false)&&!p.contains("switchTxn"))return;
   if(!on&&!p.contains("suspended")&&p.getStringSet("owned202",Collections.emptySet()).isEmpty()){
    if(!global)p.edit().putBoolean("off",true).remove("switchTxn").apply();
    return;
   }
   if(!on&&global&&p.getBoolean("restored",false)&&!p.contains("switchTxn"))return;
   if(on&&!p.contains("suspended")){p.edit().putBoolean("off",false).remove("switchTxn").apply();return;}
   if(!"0".equals(RenderScale.run("am get-current-user").trim()))throw new IOException();
   Map<String,Set<String>> current=ScaleBatch.snapshot();
   JSONObject saved=new JSONObject(p.getString("suspended","{}"));
   Set<String> apps=ScaleBatch.packages(c),keys=keyboards(c);
   if(!on){
    if(!global&&!p.edit().putString("switchTxn","00").commit())throw new IOException();
    for(String id:p.getStringSet("owned202",Collections.emptySet())){
     if(!apps.contains(id))continue;
     Set<String> have=current.get(id);
     if(have==null||!have.contains("DOWNSCALED")||have.contains("DOWNSCALED_INVERSE"))continue;
     int last=p.getInt("last."+id,ScaleBatch.level(c));
     if(!ScalePolicy.owned(have,last))continue;
     if(!saved.has(id))saved.put(id,new JSONArray(have));
    }
    if(!p.edit().putString("suspended",saved.toString()).putBoolean("restored",false).commit())throw new IOException();
   }
   Map<String,Set<String>> goals=new HashMap<>();
   for(Iterator<String> it=saved.keys();it.hasNext();){
    String id=it.next();
    if(!apps.contains(id))continue;
    Set<String> want=new TreeSet<>();
    if(on&&!keys.contains(id)){
     JSONArray a=saved.getJSONArray(id);
     for(int i=0;i<a.length();i++){
      String k=a.getString(i);
      if(!k.matches("DOWNSCALED|DOWNSCALE_[0-9]+"))throw new IOException();
      want.add(k);
     }
    }
    Set<String> have=current.getOrDefault(id,Collections.emptySet());
    if(!on&&!have.isEmpty()){
     JSONArray original=saved.getJSONArray(id);
     Set<String> expected=new HashSet<>();
     for(int i=0;i<original.length();i++)expected.add(original.getString(i));
     if(!expected.containsAll(have))continue;
    }
    if(on&&!have.isEmpty()&&(!p.contains("switchTxn")||!want.containsAll(have)))continue;
    if(!have.equals(want)&&!have.contains("DOWNSCALED_INVERSE"))goals.put(id,want);
   }
   if(!p.edit().putString("switchTxn",(on?"1":"0")+(global?"1":"0")).commit())throw new IOException();
   remember(c,goals.keySet());
   StringBuilder sh=new StringBuilder("set -e\n");
   for(String id:goals.keySet()){
    Set<String> want=goals.get(id),have=current.getOrDefault(id,Collections.emptySet());
    append(sh,id,have,want);
    if(sh.length()>14000){RenderScale.run(sh.toString());sh=new StringBuilder("set -e\n");}
   }
   if(sh.length()>7)RenderScale.run(sh.toString());
   Map<String,Set<String>> after=ScaleBatch.snapshot();
   for(String id:goals.keySet())if(!goals.get(id).equals(after.getOrDefault(id,Collections.emptySet())))throw new IOException();
   SharedPreferences.Editor e=p.edit();
   e.remove("switchTxn").putBoolean("restored",!on);
   if(on)e.remove("suspended");
   if(!global)e.putBoolean("off",!on);
   if(!e.commit())throw new IOException();
  }
 }
}
