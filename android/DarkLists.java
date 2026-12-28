package io.github.xyzhuang.ecocore;
import android.content.*;
import android.os.Build;
import java.util.*;
import java.io.*;
import android.util.AtomicFile;

public final class DarkLists extends BroadcastReceiver {
    static final String E=DarkWorker.KEY,D=E.replace("_enable","_disable"),K="accessibility_force_invert_color_enabled";
    static final File file=new File(DarkWorker.DIR,"dark.lists.original");
    static final AtomicFile snapshot=new AtomicFile(file);
    static String key(int i){return i==0?K:i==1?E:D;}
    static String ns(int i){return i==0?"secure":"system";}
    static String get(int i)throws Exception{
        String v=DarkWorker.settings("get",ns(i),key(i));
        if(!v.matches(i==0?"0|1|null":"[A-Za-z0-9_.,]*"))throw new IOException();
        return v;
    }
    static void put(int i,String v)throws Exception{
        if(v.equals(get(i)))return;
        if(v.equals("null"))DarkWorker.settings("delete",ns(i),key(i));
        else DarkWorker.settings("put",ns(i),key(i),v);
        if(!v.equals(get(i)))throw new IOException("verify "+i);
    }
    static void restore()throws Exception{
        if(!file.exists())return;
        try(DataInputStream in=new DataInputStream(snapshot.openRead())){
            String k=in.readUTF(),e=in.readUTF(),d=in.readUTF();
            if(!k.equals("1"))put(0,k);
            if(get(1).length()>e.length()){put(1,e);put(2,d);}else{put(2,d);put(1,e);}put(0,k);
        }
        snapshot.delete();
    }
    static boolean thirdParty(Context c,String pkg){
        try{return (c.getPackageManager().getApplicationInfo(pkg,0).flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM)==0;}
        catch(android.content.pm.PackageManager.NameNotFoundException ex){return false;}
    }
    static Set<String> packages(String filter)throws Exception{
        Set<String> installed=new TreeSet<>();
        ProcessBuilder b=new ProcessBuilder("/system/bin/pm","list","packages",filter,"--user","0");
        b.environment().remove("CLASSPATH");
        java.lang.Process proc=b.start();
        try(BufferedReader r=new BufferedReader(new InputStreamReader(proc.getInputStream()))){
            String l;while((l=r.readLine())!=null){
                if(l.matches("package:[a-zA-Z0-9_.]+"))installed.add(l.substring(8));
            }
        }
        if(proc.waitFor()!=0||installed.isEmpty())throw new IOException();
        return installed;
    }
    static String run(String cmd)throws Exception{
        if(cmd.equals("restore")){restore();return "ok";}
        if(Build.VERSION.SDK_INT<37||!cmd.matches("lists:[a-zA-Z0-9_.,]*"))return "error";
        Set<String> excluded=new TreeSet<>(Arrays.asList(cmd.substring(6).split(",")));
        Set<String> installed=packages("-3"),system=packages("-s");
        if(!system.contains("android")||!installed.contains("io.github.xyzhuang.ecocore"))throw new IOException();
        excluded.retainAll(installed);
        excluded.add("io.github.xyzhuang.ecocore");
        // Unspecified packages can still be darkened by Android's expanded theme.
        excluded.addAll(system);
        installed.removeAll(excluded);
        String e=String.join(",",installed),d=String.join(",",excluded);
        if(!file.exists()){
            String[] before={get(0),get(1),get(2)};
            FileOutputStream f=snapshot.startWrite();
            try{
                DataOutputStream o=new DataOutputStream(f);
                for(String value:before)o.writeUTF(value);
                o.flush();snapshot.finishWrite(f);
            }catch(Exception ex){snapshot.failWrite(f);throw ex;}
        }
        String[] prev={get(0),get(1),get(2)};
        try{
            if(get(1).length()>e.length()){put(1,e);put(2,d);}else{put(2,d);put(1,e);}put(0,"1");
        }catch(Exception error){
            put(0,prev[0]);if(get(1).length()>prev[1].length()){put(1,prev[1]);put(2,prev[2]);}else{put(2,prev[2]);put(1,prev[1]);}throw error;
        }
        return "ok";
    }
    public void onReceive(Context c,Intent i){
        if(DarkService.prefs(c).getBoolean("on",false))DarkService.sync(c);
    }
}
