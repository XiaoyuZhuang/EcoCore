package io.github.xyzhuang.ecocore;

import android.os.Bundle;
import java.util.List;
import java.nio.charset.StandardCharsets;
import android.hardware.display.DisplayManager;
import android.os.FileObserver;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.Display;


import java.io.File;
import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.Objects;

// Standalone app_process entry point. No direct writes to settings or backlight nodes.
public final class BrightnessWorker implements DisplayManager.DisplayListener {
    private static final File DIR=new File("/data/adb/ecocore-apk");
    private static final File CONFIG=new File(DIR,"curve.cfg");
    private static final File DISABLE=new File(DIR,"disable");
    private static final File STATUS=new File(DIR,"curve.status");
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final File apk=new File(System.getenv("CLASSPATH"));
    private final Class<?> global=Class.forName("android.hardware.display.DisplayManagerGlobal");
    private final Object displays=global.getMethod("getInstance").invoke(null);
    private final Method info=global.getMethod("getBrightnessInfo",int.class);
    private final Method display=global.getMethod("getDisplayInfo",int.class);
    private final ColorMatrix matrix=new ColorMatrix();
    private FileObserver configWatch,apkWatch;
    private BrightnessPolicy policy;
    private String config,lastStatus;
    private boolean lastOn;

    public static void main(String[] args) {
        if(android.os.Process.myUid()!=0) return;
        try {
            if(args.length==1 && "restore".equals(args[0])) {
                Looper.prepareMainLooper();
                restoreLegacy();
                new ColorMatrix().restore();
                return;
            }
            Looper.prepareMainLooper();
            BrightnessWorker worker=new BrightnessWorker();
            worker.start();
            Looper.loop();
        } catch(Throwable failure) {
            android.util.Log.e("EcoCoreDim","Startup failed",failure);
            System.exit(1);
        }
    }

    private BrightnessWorker() throws Exception {
        Class<?> thread=Class.forName("android.app.ActivityThread");
        Object system=thread.getMethod("systemMain").invoke(null);
    }

    private void start() throws Exception {
        configWatch=new FileObserver(DIR, FileObserver.MOVED_TO|FileObserver.CREATE|FileObserver.DELETE|FileObserver.DELETE_SELF) {
            public void onEvent(int event,String name) {
                if(name==null || name.equals("disable") || name.equals("curve.cfg"))
                    handler.post(BrightnessWorker.this::reload);
            }
        };
        apkWatch=new FileObserver(apk, FileObserver.DELETE_SELF|FileObserver.MOVE_SELF|FileObserver.ATTRIB) {
            public void onEvent(int event,String name) {
                if(!apk.isFile() || event!=FileObserver.ATTRIB) handler.post(BrightnessWorker.this::stop);
            }
        };
        configWatch.startWatching();
        apkWatch.startWatching();
        long mask=global.getField("INTERNAL_EVENT_FLAG_DISPLAY_BRIGHTNESS_CHANGED").getLong(null)
                | global.getField("INTERNAL_EVENT_FLAG_DISPLAY_STATE").getLong(null);
        global.getMethod("registerDisplayListener",DisplayManager.DisplayListener.class,
                         Handler.class,long.class,String.class)
                .invoke(displays,this,handler,mask,"android");
        restoreLegacy();
        reload();
    }

    private void reload(){
        try{
            if(DISABLE.exists() || !apk.isFile() || !CONFIG.isFile()){stop();return;}
            String line=Files.readAllLines(CONFIG.toPath()).get(0);
            if(!line.startsWith("1 3 ")){stop();return;}
            if(!line.equals(config))policy=new BrightnessPolicy(line);
            config=line;
            matrix.invalidate();
            refresh();
        }catch(Exception failure){android.util.Log.e("EcoCoreDim","RGB configuration",failure);stop();}
    }

    private final Runnable pending=this::refresh;
    @Override public void onDisplayChanged(int id) {
        if(id!=0)return;
        if(!lastOn){
            handler.removeCallbacks(pending);
            refresh();
        } else if(!handler.hasCallbacks(pending)) handler.postDelayed(pending,40);
    }
    @Override public void onDisplayAdded(int id) { onDisplayChanged(id); }
    @Override public void onDisplayRemoved(int id) { if(id==0) stop(); }

    private void refresh() {
        if(policy==null) return;
        try {
            Object d=display.invoke(displays,0);
            boolean on=d!=null && d.getClass().getField("state").getInt(d)==Display.STATE_ON;
            lastOn=on;
            if(!on){
                matrix.invalidate();
                status("rgbSleep");
                return;
            }
            Object reading=info.invoke(displays,0);
            if(reading==null){status("waiting");return;}
            float current=reading.getClass().getField("brightness").getFloat(reading);
            boolean sunlight=reading.getClass().getField("highBrightnessMode").getInt(reading)==
                    reading.getClass().getField("HIGH_BRIGHTNESS_MODE_SUNLIGHT").getInt(null);
            if(!(current>=0 && current<=1) && !sunlight){status("waiting");return;}
            int gain=policy.colorGain(current,sunlight);
            matrix.set(gain);
            status(gain==16384 && policy.amount!=100?"rgbHigh":"rgb");
        }catch(Exception failure){android.util.Log.e("EcoCoreDim","RGB failed",failure);stop();}
    }

    private void status(String state)throws Exception {
        String line=config+" "+state;
        if(!Objects.equals(lastStatus,line)) {
            File tmp=new File(DIR,"brightness.tmp");
            Files.write(tmp.toPath(),(line+"\n").getBytes(java.nio.charset.StandardCharsets.UTF_8));
            Files.move(tmp.toPath(),STATUS.toPath(),StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
            lastStatus=line;
        }
    }

    private void stop() {
        try { matrix.restore(); } catch(Exception e){android.util.Log.e("EcoCoreDim","RGB restore pending",e);}
        System.exit(0);
    }

    // Match Honor's advanced color controls. The secure settings remain the
    // user's baseline. Only the live COLOR_MATRIX is overridden.
    private static final class ColorMatrix {
        final File marker=new File(DIR,"rgb.owned");
        final String[] keys={"R","G","B"};
        int last=-1;
        Object engine;
        Method send;
        void invalidate(){last=-1;}
        void connect() throws Exception {
            if(send!=null)return;
            Class<?> c=Class.forName("com.hihonor.android.displayengine.DisplayEngineInterface");
            engine=c.getConstructor().newInstance();
            Bundle defaults=new Bundle();
            Object rc=c.getMethod("getEffect",String.class,String.class,Bundle.class)
                .invoke(engine,"FEATURE_COLOR_CUSTOM","EFFECT_TYPE_CUSTOM",defaults);
            if(!Integer.valueOf(0).equals(rc) || (defaults.getInt("AdvancedSettingsSwitch")&1)==0)
                throw new IllegalStateException("RGB unavailable");
            for(String k:keys)if(defaults.getInt(k)!=16384)throw new IllegalStateException("Unsupported RGB scale");
            send=c.getMethod("setData",String.class,android.os.PersistableBundle.class);
        }
        void write(int[] values)throws Exception {
            connect();
            android.os.PersistableBundle data=new android.os.PersistableBundle();
            data.putString("Type","COLOR_MATRIX");
            for(int i=0;i<3;i++){
                if(values[i]<0 || values[i]>16384)throw new IllegalArgumentException();
                data.putInt(keys[i],values[i]);
            }
            if(!Integer.valueOf(0).equals(send.invoke(engine,"DATA_TYPE_COLOR_CUSTOM",data)))
                throw new IllegalStateException("RGB rejected");
        }
        void set(int value)throws Exception {
            if(last==value)return;
            connect();
            if(!marker.exists())marker.createNewFile();
            write(new int[]{value,value,value});
            last=value;
        }
        void restore()throws Exception {
            if(!marker.exists())return;
            int[] saved=new int[3];
            for(int i=0;i<3;i++){
                Process q=new ProcessBuilder("/system/bin/settings","--user","0","get","secure",keys[i]).start();
                try(java.io.BufferedReader in=new java.io.BufferedReader(new java.io.InputStreamReader(q.getInputStream()))){
                    String raw=in.readLine();
                    saved[i]="null".equals(raw)?16384:Integer.parseInt(raw);
                }finally{q.destroy();}
            }
            write(saved);
            Files.delete(marker.toPath());
            invalidate();
        }
    }

    // One-time cleanup for upgrades from the old brightness worker.
    private static void restoreLegacy()throws Exception{
        if(new File(DIR,"curve.owned").exists())new Legacy().release();
    }
    private static final class Legacy {
        private final File marker=new File(DIR,"curve.owned");
        private final Class<?> api=Class.forName("android.hardware.display.DisplayManagerGlobal");
        private final Object manager=api.getMethod("getInstance").invoke(null);
        private final Method write=api.getMethod("setTemporaryBrightness",int.class,float.class);
        private final Method mode=api.getMethod("setTemporaryBrightnessMode",int.class,int.class);
        private static int setting() throws Exception {
            Process p=new ProcessBuilder("/system/bin/settings","--user","0","get","system","screen_brightness_mode").start();
            try(java.io.BufferedReader in=new java.io.BufferedReader(new java.io.InputStreamReader(p.getInputStream()))) {
                String value=in.readLine();
                if("0".equals(value)) return 0;
                if("1".equals(value)) return 1;
                throw new IllegalStateException("Mode unknown");
            } finally { p.destroy(); }
        }
        Legacy() throws Exception {}
        private boolean cleared() throws Exception {
            Process p=new ProcessBuilder("/system/bin/dumpsys","-t","2","display").start();
            try(java.io.BufferedReader r=new java.io.BufferedReader(new java.io.InputStreamReader(p.getInputStream()))) {
                String line;
                while((line=r.readLine())!=null) {
                    String value=line.trim();
                    if(!value.startsWith("mTemporaryScreenBrightness:")) continue;
                    float tmp=Float.parseFloat(value.substring(value.indexOf(':')+1).trim());
                    return Float.isNaN(tmp) || tmp<0;
                }
                return false;
            } finally { p.destroy(); }
        }
        void release() throws Exception {
            if(!marker.exists()) return;
            try {
                write.invoke(manager,0,Float.NaN);
            } finally {
                int saved=1;
                try { saved=setting(); } catch(Exception ignored) {}
                // On this firmware auto mode is set before the service waits for fresh lux.
                // While dozing the wait can time out. Reissuing the same mode confirms it.
                if(!Boolean.TRUE.equals(mode.invoke(manager,0,saved)) &&
                   !Boolean.TRUE.equals(mode.invoke(manager,0,setting())))
                    throw new IllegalStateException("Restore mode pending");
            }
            // A binder acknowledgement only confirms delivery. Confirm the override is gone.
            if(!cleared()) {
                Thread.sleep(180);
                if(!cleared()) throw new IllegalStateException("Temporary brightness still present");
            }
            Files.deleteIfExists(marker.toPath());
        }
    }
}
