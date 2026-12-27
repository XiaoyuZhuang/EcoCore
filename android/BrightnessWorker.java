package io.github.xyzhuang.ecocore;

import android.content.ContentResolver;
import android.content.Context;
import android.database.ContentObserver;
import android.os.Bundle;
import android.graphics.PointF;
import android.hardware.Sensor;
import android.hardware.SensorManager;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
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

// Standalone app_process entry point. Never writes brightness settings or backlight nodes.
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
    private final ContentResolver resolver;
    private final Temporary control=new Temporary();
    private final SensorManager sensors;
    private final PointF[] curve=backupCurve();
    private final File customFile=new File(DIR,"curve.user.csv");
    private BrightnessPolicy.Smooth edited;
    private float wakeTarget=Float.NaN;
    private long sleepAt;
    private boolean lastOn;
    private final Runnable validateWake=()->{
        if(!this.listening || Float.isFinite(this.lux)) return;
        try { apply(Float.NaN,"waiting"); } catch(Exception e) { stop(); }
    };
    private boolean listening;
    private float lux=Float.NaN, anchor=Float.NaN;
    private final Runnable noSample=()->{
        if(listening && Float.isNaN(lux)) { android.util.Log.e("EcoCoreDim","Sensor timeout");stop(); }
    };
    private final SensorEventListener light=new SensorEventListener(){
        public void onAccuracyChanged(Sensor sensor,int accuracy) {}
        public void onSensorChanged(SensorEvent event){
            float sample=event.values[0];
            if(!listening || !Float.isFinite(sample) || sample<0) return;
            if(Float.isFinite(lux) && Math.abs(lux-sample)<Math.max(1f,lux*.035f)) return;
            boolean first=!Float.isFinite(lux);
            lux=sample;
            if(first){
                handler.removeCallbacks(validateWake);
                handler.removeCallbacks(pending);
                handler.post(pending);
                return;
            }
            if(!handler.hasCallbacks(pending)) handler.postDelayed(pending,180);
        }
    };
    private FileObserver configWatch, apkWatch;
    private BrightnessPolicy policy;
    private boolean automatic;
    private String config, lastStatus;

    public static void main(String[] args) {
        if(android.os.Process.myUid()!=0) return;
        try {
            if(args.length==1 && "export".equals(args[0])) {
                Looper.prepareMainLooper();
                backupCurve();
                return;
            }
            if(args.length==1 && "restore".equals(args[0])) {
                Looper.prepareMainLooper();
                new Temporary().release();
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
        Context context=(Context)thread.getMethod("getSystemContext").invoke(system);
        resolver=context.getContentResolver();
        sensors=context.getSystemService(SensorManager.class);
    }

    private void start() throws Exception {
        configWatch=new FileObserver(DIR, FileObserver.MOVED_TO|FileObserver.CREATE|FileObserver.DELETE|FileObserver.DELETE_SELF) {
            public void onEvent(int event,String name) {
                if(name==null || name.equals("disable") || name.equals("curve.cfg") || name.equals("curve.user.csv"))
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
        resolver.registerContentObserver(Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS_MODE),
            false,new ContentObserver(handler) {
                @Override public void onChange(boolean self) { readMode(); refresh(); }
            });
        long mask=global.getField("INTERNAL_EVENT_FLAG_DISPLAY_BRIGHTNESS_CHANGED").getLong(null)
                | global.getField("INTERNAL_EVENT_FLAG_DISPLAY_STATE").getLong(null);
        global.getMethod("registerDisplayListener",DisplayManager.DisplayListener.class,
                         Handler.class,long.class,String.class)
                .invoke(displays,this,handler,mask,"android");
        control.release();
        readMode();
        reload();
    }

    private void readMode() {
        // app_process has no registered application thread for Settings' content provider.
        // Read once per mode notification, never on each brightness change.
        automatic=false;
        Process query=null;
        try {
            query=new ProcessBuilder("/system/bin/settings","--user","0","get","system",
                    Settings.System.SCREEN_BRIGHTNESS_MODE).redirectErrorStream(true).start();
            if(!query.waitFor(3,java.util.concurrent.TimeUnit.SECONDS) || query.exitValue()!=0)
                throw new java.io.IOException("Cannot read brightness mode");
            try(java.io.BufferedReader reader=new java.io.BufferedReader(
                    new java.io.InputStreamReader(query.getInputStream()))) {
                String mode=reader.readLine();
                if(!"0".equals(mode) && !"1".equals(mode))
                    throw new java.io.IOException("Invalid brightness mode");
                automatic="1".equals(mode);
            }
        } catch(Exception failure) {
            android.util.Log.e("EcoCoreDim","Mode query failed",failure);
            stop();
        } finally {
            if(query!=null) query.destroy();
        }
    }

    private void reload() {
        try {
            if(DISABLE.exists() || !apk.isFile() || !CONFIG.isFile()) { stop(); return; }
            String line=Files.readAllLines(CONFIG.toPath()).get(0);
            if(!line.startsWith("1 ")) { stop(); return; }
            if(!line.equals(config)) {
                BrightnessPolicy next=new BrightnessPolicy(line);
                if(policy!=null && policy.custom!=next.custom) anchor=Float.NaN;
                policy=next;
                config=line;
            }
            wakeTarget=Float.NaN;
            edited=null;
            if(policy.custom && customFile.isFile()){
                float[][] rows=BrightnessPolicy.points(new String(Files.readAllBytes(customFile.toPath()),StandardCharsets.UTF_8));
                edited=new BrightnessPolicy.Smooth(rows);
            }
            if(policy.custom && edited==null) {
                float[][] rows=new float[curve.length][2];
                for(int i=0;i<rows.length;i++){rows[i][0]=curve[i].x;rows[i][1]=curve[i].y;}
                edited=new BrightnessPolicy.Smooth(rows);
            }
            refresh();
        } catch(Exception failure) { android.util.Log.e("EcoCoreDim","Update failed",failure); stop(); }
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

    // HONOR returns lux and 0..255 brightness codes. Keep the system database intact.
    private static PointF[] backupCurve() throws Exception {
        Bundle data=new Bundle();
        Class<?> pm=Class.forName("com.hihonor.android.os.HwPowerManager");
        int rc=(Integer)pm.getMethod("getHwBrightnessData",String.class,Bundle.class)
                .invoke(null,"PersonalizedBrightness",data);
        List<?> points=(List<?>)data.get("DefaultCurve");
        if(rc!=0 || points==null || points.size()!=35) throw new IllegalStateException("Missing HONOR curve");
        PointF[] result=new PointF[points.size()];
        float x=-1, y=0;
        StringBuilder csv=new StringBuilder("lux,brightness255\n");
        for(int i=0;i<points.size();i++){
            PointF p=(PointF)points.get(i);
            if(!(p.x>x && Float.isFinite(p.x) && p.y>=y && p.y>0 && p.y<=255) || (i==0 && p.x!=0))
                throw new IllegalArgumentException("Invalid curve");
            result[i]=new PointF(p.x,p.y);
            x=p.x; y=p.y;
            csv.append(x).append(',').append(y).append('\n');
        }
        File tmp=new File(DIR,"curve.tmp"), backup=new File(DIR,"curve.original.csv");
        Files.write(tmp.toPath(),csv.toString().getBytes(StandardCharsets.UTF_8));
        Files.move(tmp.toPath(),backup.toPath(),StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
        return result;
    }

    private static float interpolate(PointF[] curve,float value) {
        for(int i=1;i<curve.length;i++){
            PointF a=curve[i-1], b=curve[i];
            if(value<=b.x) return (a.y+(b.y-a.y)*(value-a.x)/(b.x-a.x))/255f;
        }
        return curve[curve.length-1].y/255f;
    }

    private void listen(boolean enable) {
        if(listening==enable) return;
        if(enable) {
            Sensor sensor=sensors.getDefaultSensor(Sensor.TYPE_LIGHT);
            if(sensor==null || !sensors.registerListener(light,sensor,500000,handler))
                throw new IllegalStateException("Light sensor unavailable");
            handler.postDelayed(noSample,6000);
        } else {
            sensors.unregisterListener(light);
            handler.removeCallbacks(noSample);
            handler.removeCallbacks(validateWake);
            lux=anchor=wakeBase=Float.NaN;
        }
        listening=enable;
    }

    private void refresh() {
        if(policy==null) return;
        try {
            Object d=display.invoke(displays,0);
            boolean on=d!=null && d.getClass().getField("state").getInt(d)==Display.STATE_ON;
            boolean waking=on && !lastOn;
            if(!automatic) wakeTarget=Float.NaN;
            if(lastOn && !on) {
                wakeTarget=automatic?control.last:Float.NaN;
                sleepAt=android.os.SystemClock.elapsedRealtime();
            }
            lastOn=on;
            listen(automatic && on);
            if(!listening) { apply(Float.NaN,automatic?"sleep":"manual"); return; }
            Object b=info.invoke(displays,0);
            if(b==null) { apply(Float.NaN,"waiting"); return; }
            if(!Float.isFinite(lux) && !waking && control.owned())return;
            float system=b.getClass().getField("brightness").getFloat(b);
            if(!(system>0 && system<=1)) { apply(Float.NaN,"waiting"); return; }
            int hbm=b.getClass().getField("highBrightnessMode").getInt(b);
            boolean sun=hbm==b.getClass().getField("HIGH_BRIGHTNESS_MODE_SUNLIGHT").getInt(null);
            if(!Float.isFinite(lux)) {
                // Bridge only the gap until the first fresh light sample. Never write in DOZE.
                float amount=policy.reduction(BrightnessPolicy.slider(system),sun);
                boolean recent=Float.isFinite(wakeTarget) && android.os.SystemClock.elapsedRealtime()-sleepAt<120000;
                if(waking && amount>0 && (recent || !policy.custom)){
                    float target=recent?wakeTarget:system*(1-amount);
                    if(!recent && policy.fixed){
                        float pos=BrightnessPolicy.slider(system);
                        target=BrightnessPolicy.linear(Math.max(pos*.4f,pos-policy.amount));
                    }
                    // Preserve a clean baseline for the incoming sample.
                    wakeBase=system;
                    handler.postDelayed(validateWake,750);
                    apply(Math.min(system,Math.max(4f/255f,target)),"waiting");
                }else apply(Float.NaN,"waiting");
                return;
            }
            if(Float.isFinite(wakeBase)) { system=wakeBase;wakeBase=Float.NaN; }
            float base=interpolate(curve,lux);
            // Preserve a pre-existing dim user preference at activation. Never feed our own
            // temporary output back into the curve or the sunlight threshold.
            if(!Float.isFinite(anchor)) { anchor=Math.min(1f,system/base);startLux=lux; }
            float level=BrightnessPolicy.slider(base);
            if(!policy.custom || !control.owned()) level=Math.max(level,BrightnessPolicy.slider(system));
            float reduction=policy.reduction(level,sun);
            if(reduction==0) { anchor=Float.NaN;apply(Float.NaN,"high"); return; }
            if(policy.custom) {
                // The custom curve is an absolute target, independent of the two reduction modes.
                apply(Math.max(4f/255f,edited.at(lux)/255f),"active");
                return;
            }
            // Fade out the initial offset in stronger ambient light.
            float reference=base*(anchor+(1-anchor)*Math.min(1f,Math.max(0f,(lux-startLux)/3000f)));
            float target=reference*(1-reduction);
            if(policy.fixed) {
                float slider=BrightnessPolicy.slider(reference);
                target=BrightnessPolicy.linear(Math.max(slider*.4f,slider-policy.amount));
            }
            float floor=Math.min(reference,4f/255f);
            target=Math.max(floor,Math.min(reference,target));
            if(!control.owned()) target=Math.min(system,target);
            apply(target,"active");
        } catch(Exception failure) { android.util.Log.e("EcoCoreDim","Curve failed",failure); stop(); }
    }

    private float startLux,wakeBase=Float.NaN;
    private void apply(float target,String state) throws Exception {
        if(Float.isNaN(target)) control.release();
        else {
            boolean early="waiting".equals(state);
            control.set(target,early);
            if(early) handler.postDelayed(this::checkWake,240);
        }
        String line=config+" "+state;
        if(!Objects.equals(lastStatus,line)) {
            File tmp=new File(DIR,"brightness.tmp");
            Files.write(tmp.toPath(),(line+"\n").getBytes(java.nio.charset.StandardCharsets.UTF_8));
            Files.move(tmp.toPath(),STATUS.toPath(),StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
            lastStatus=line;
        }
    }

    private void checkWake() {
        if(!lastOn || !automatic || !control.owned())return;
        try {
            if(control.cleared()) {
                float value=control.last;
                control.last=Float.NaN;
                control.set(value,false);
            }
        } catch(Exception failure) { android.util.Log.e("EcoCoreDim","Wake failed",failure);stop(); }
    }

    private void stop() {
        try { control.release(); } catch(Exception failure) { android.util.Log.e("EcoCoreDim","Restore pending",failure); }
        System.exit(0);
    }

    private static final class Temporary {
        private final File marker=new File(DIR,"curve.owned");
        private final Class<?> api=Class.forName("android.hardware.display.DisplayManagerGlobal");
        private final Object manager=api.getMethod("getInstance").invoke(null);
        private final Method write=api.getMethod("setTemporaryBrightness",int.class,float.class);
        private final Method mode=api.getMethod("setTemporaryBrightnessMode",int.class,int.class);
        private float last=Float.NaN;
        private static int setting() throws Exception {
            Process p=new ProcessBuilder("/system/bin/settings","--user","0","get","system","screen_brightness_mode").start();
            try(java.io.BufferedReader in=new java.io.BufferedReader(new java.io.InputStreamReader(p.getInputStream()))) {
                String value=in.readLine();
                if("0".equals(value)) return 0;
                if("1".equals(value)) return 1;
                throw new IllegalStateException("Mode unknown");
            } finally { p.destroy(); }
        }
        Temporary() throws Exception {}
        boolean owned(){return Float.isFinite(last);}
        void set(float value,boolean deferCheck) throws Exception {
            if(!(value>0 && value<=1)) throw new IllegalArgumentException();
            if(owned() && Math.abs(value-last)<Math.max(.0005f,last*.015f)) return;
            boolean first=!owned();
            if(first) {
                if(setting()!=1) throw new IllegalStateException("Auto mode changed");
                marker.createNewFile();
                // MagicOS clears temporary values while its automatic strategy owns display 0.
                // This overrides only the in-memory strategy, not the saved brightness mode.
                if(!Boolean.TRUE.equals(mode.invoke(manager,0,0)))
                    throw new IllegalStateException("Display mode unavailable");
            }
            write.invoke(manager,0,value);
            if(first) {
                // Give the display service a chance to apply the request, without holding
                // the sensor callback queue while the screen is coming on.
                if(deferCheck) return;
                Thread.sleep(160);
                if(cleared()) {
                    write.invoke(manager,0,value);
                    Thread.sleep(160);
                    if(cleared()) throw new IllegalStateException("Temporary value rejected");
                }
            }
            last=value;
        }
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
            if(!owned() && !marker.exists()) return;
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
            last=Float.NaN;
            Files.deleteIfExists(marker.toPath());
        }
    }
}
