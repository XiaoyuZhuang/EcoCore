package io.github.xyzhuang.ecocore;
import android.app.ActivityManager;
import android.content.Context;
import android.os.Looper;
import java.io.*;
import java.util.*;

// Root helper. Only accepts a fixed protocol on its parent's private pipes.
public final class DarkWorker {
    static final String KEY="accessibility_force_invert_color_override_packages_to_enable";
    static final String PROP="debug.hwui.force_dark";
    static final File DIR=new File("/data/adb/ecocore-apk");
    static final File MARK=new File(DIR,"dark.pending");
    static Context ctx;
    static ActivityManager am;
    static Class<?> props;
    static String page="";
    static String top() throws Exception {
        if(new File(DIR,"disable").exists())return "paused";
        List<ActivityManager.RunningTaskInfo> tasks=am.getRunningTasks(1);
        if(tasks.isEmpty())return "-";
        ActivityManager.RunningTaskInfo t=tasks.get(0);
        if(t.topActivity==null || t.getClass().getField("userId").getInt(t)!=0)return "-";
        page=t.topActivity.getClassName();
        String p=t.topActivity.getPackageName();
        return p.matches("[a-zA-Z0-9_]+(\\.[a-zA-Z0-9_]+)+")?p:"-";
    }
    static String property() throws Exception {
        return (String)props.getMethod("get",String.class).invoke(null,PROP);
    }
    static void set(String value)throws Exception{
        props.getMethod("set",String.class,String.class).invoke(null,PROP,value);
        if(!value.equals(property()))throw new IOException();
    }
    static String settings(String...args)throws Exception{
        List<String> cmd=new ArrayList<>(Arrays.asList("/system/bin/settings","--user","0"));
        Collections.addAll(cmd,args);
        ProcessBuilder b=new ProcessBuilder(cmd).redirectErrorStream(true);
        b.environment().remove("CLASSPATH");
        java.lang.Process p=b.start();
        StringBuilder s=new StringBuilder();
        try(BufferedReader r=new BufferedReader(new InputStreamReader(p.getInputStream()))){
            String l;while((l=r.readLine())!=null)s.append(l);
        }
        if(p.waitFor()!=0)throw new IOException();
        return s.toString().trim();
    }
    static void recover()throws Exception{
        if(!MARK.exists())return;
        try(DataInputStream in=new DataInputStream(new FileInputStream(MARK))){
            String pkg=in.readUTF(), prev=in.readUTF(), written=in.readUTF();
            try{
                if(pkg.equals(settings("get","system",KEY))){
                    settings("delete","system",KEY);
                    if(pkg.equals(settings("get","system",KEY)))throw new IOException();
                }
            }finally{
                if(property().equals(written))set(prev);
            }
        }
        if(!MARK.delete())throw new IOException();
    }
static final File HOLD=new File(DIR,"dark.foreground");
    static void release()throws Exception{
        if(!HOLD.exists())return;
        try(DataInputStream in=new DataInputStream(new FileInputStream(HOLD))){
            String prev=in.readUTF();
            if(property().equals("true"))set(prev);
        }
        if(!HOLD.delete())throw new IOException();
    }
    static void hold(String prev)throws Exception{
        if(!HOLD.exists()){
            File tmp=new File(DIR,"dark.foreground.tmp");
            try(DataOutputStream d=new DataOutputStream(new FileOutputStream(tmp))){d.writeUTF(prev);}
            if(!tmp.renameTo(HOLD))throw new IOException();
        }
        set("true");
    }
    static String pulse(String pkg,boolean dark,boolean reset)throws Exception{
        if(!pkg.matches("[a-zA-Z0-9_]+(\\.[a-zA-Z0-9_]+)+"))return "stale";
        recover();
        if(!reset&&!pkg.equals(top()))return "stale";
        if(!dark)release();
        if(android.os.Build.VERSION.SDK_INT<37)return "unsupported";
        String prev=property();
        if(!prev.isEmpty()&&!prev.equals("false")&&!prev.equals("0")&&
           !(HOLD.exists()&&prev.equals("true")))return "conflict";
        boolean keep=false;
        try{
            // Set early so new windows sample the policy before the redraw of existing ones.
            if(dark)hold(prev);
            String invert=settings("get","secure","accessibility_force_invert_color_enabled");
            if(!"0".equals(invert)&&!"null".equals(invert))return "invert";
            if(!"null".equals(settings("get","system",KEY)))return "list";
            if(!reset&&!pkg.equals(top()))return "stale";
            File tmp=new File(DIR,"dark.pending.tmp");
            try(DataOutputStream d=new DataOutputStream(new FileOutputStream(tmp))){
                d.writeUTF(pkg);d.writeUTF(property());d.writeUTF("notify");
            }
            if(!tmp.renameTo(MARK))throw new IOException();
            try{
                settings("put","system",KEY,pkg);
                if(!pkg.equals(settings("get","system",KEY)))throw new IOException();
                settings("delete","system",KEY);
            }finally{recover();}
            keep=dark;
            return "ok";
        }finally{if(!keep)release();}
    }

    // No activity contents are read. A task event just wakes the foreground check.
static final java.util.concurrent.ArrayBlockingQueue<Boolean> updates=new java.util.concurrent.ArrayBlockingQueue<>(1);
    static boolean frequency;
    static void monitorFrequency(String parent)throws Exception{
        frequency=true;
        watch();
        File rules=new File(DIR,"freq.exempt");
        Set<String> ids=new HashSet<>();
        try(BufferedReader in=new BufferedReader(new FileReader(rules))){
            String id;while((id=in.readLine())!=null)ids.add(id.trim());
        }
        android.os.PowerManager pm=ctx.getSystemService(android.os.PowerManager.class);
        android.app.KeyguardManager kg=ctx.getSystemService(android.app.KeyguardManager.class);
        long sent=0;
        int previous=-1;
        while(new File("/proc/"+parent).exists()&&rules.isFile()){
            int active=0;
            try{
                if(pm.isInteractive()&&!kg.isKeyguardLocked()&&ids.contains(top()))active=1;
            }catch(Exception ignored){}
            long now=android.os.SystemClock.elapsedRealtime();
            if(previous!=active||now-sent>=4000){
                System.out.println("freq:"+android.os.Process.myPid()+":"+active);
                if(System.out.checkError())return;
                previous=active;sent=now;
            }
            if(updates.poll(listener==null?900:4000,java.util.concurrent.TimeUnit.MILLISECONDS)!=null){
                Thread.sleep(70);updates.clear();
            }
        }
    }

    static Object listener;
    static void watch(){
        try{
            Class<?> type=Class.forName("android.app.ITaskStackListener");
            android.os.Binder signal=new android.os.Binder(){
                protected boolean onTransact(int code,android.os.Parcel data,android.os.Parcel reply,int flags)throws android.os.RemoteException{
                    if(code>=FIRST_CALL_TRANSACTION&&code<=LAST_CALL_TRANSACTION){
                        if(frequency)updates.offer(true);else{System.out.println("eco:event");System.out.flush();}
                        return true;
                    }
                    return super.onTransact(code,data,reply,flags);
                }
            };
            listener=java.lang.reflect.Proxy.newProxyInstance(type.getClassLoader(),new Class<?>[]{type},
                (proxy,method,args)->method.getName().equals("asBinder")?signal:null);
            Object manager=Class.forName("android.app.ActivityTaskManager").getMethod("getService").invoke(null);
            Class.forName("android.app.IActivityTaskManager").getMethod("registerTaskStackListener",type).invoke(manager,listener);
            if(!frequency)System.out.println("eco:watch");
        }catch(Exception e){listener=null;android.util.Log.w("EcoDark","Using polling",e);}
    }

    public static void main(String[] args)throws Exception{
        if(android.os.Process.myUid()!=0)return;
        Looper.prepareMainLooper();
        Class<?> at=Class.forName("android.app.ActivityThread");
        ctx=(Context)at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
        am=ctx.getSystemService(ActivityManager.class);
        if(args.length==2&&args[0].equals("freq")){monitorFrequency(args[1]);return;}
        props=Class.forName("android.os.SystemProperties");
        try(RandomAccessFile lock=new RandomAccessFile(new File(DIR,"dark.lock"),"rw");
            java.nio.channels.FileLock guard=lock.getChannel().lock()){
            try{recover();}finally{release();}
            watch();
            try{
            BufferedReader r=new BufferedReader(new InputStreamReader(System.in));
            String line;
            while((line=r.readLine())!=null){
                String result="error";
                try{
                    if(line.equals("restore")||line.startsWith("lists:"))result=DarkLists.run(line);
                    else if(line.equals("?")){page="";result=top()+"|"+(HOLD.exists()&&property().equals("true")?"+":"-")+page;}
                    else if(line.equals("release")){release();result="ok";}
                    else if(line.matches("[+~-][a-zA-Z0-9_.]+"))
                        result=pulse(line.substring(1),line.startsWith("+"),line.startsWith("~"));
                }catch(Exception e){System.out.println("failure "+e.getClass().getSimpleName()+" "+java.util.Arrays.toString(e.getStackTrace()));android.util.Log.e("EcoDark","Refresh failed",e);}
                System.out.println("eco:"+result);
                System.out.flush();
            }
            }finally{release();}
        }
    }
}
