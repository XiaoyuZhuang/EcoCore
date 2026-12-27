package io.github.xyzhuang.ecocore;
import android.app.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.*;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.Toast;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

public final class DarkService extends Service {
    static volatile String status="";
    static SharedPreferences prefs(Context c){return c.getSharedPreferences("forceDark",0);}
    static void sync(Context c){
        Intent i=new Intent(c,DarkService.class);
        if(prefs(c).getBoolean("on",false)||prefs(c).getBoolean("restore",false)){
            try{c.startForegroundService(i);}catch(Exception e){status="无法启动，请回到屏幕页重新开启";}
        }else c.stopService(i);
    }
    final Handler ui=new Handler(Looper.getMainLooper());
    final ScheduledExecutorService jobs=Executors.newSingleThreadScheduledExecutor();
    SharedPreferences p;
    WindowManager wm;
    WindowManager.LayoutParams lp;
    Orb strip;
    String home="",active="",previous="";
    volatile boolean closed,busy;
    String failed="";
    volatile String visible="";
    java.lang.Process proc;
    BlockingQueue<String> replies;
    final java.util.concurrent.atomic.AtomicBoolean queued=new java.util.concurrent.atomic.AtomicBoolean();
    volatile boolean watching;
    String lastPage="",dormant="";
    void wake(){
        if(closed||!queued.compareAndSet(false,true))return;
        try{jobs.execute(()->{queued.set(false);tick(false,"");});}
        catch(RejectedExecutionException ignored){}
    }
    void receive(BufferedReader r,BlockingQueue<String> out){
        try(BufferedReader source=r){
            String l;
            while((l=source.readLine())!=null){
                if(l.equals("eco:event"))wake();
                else if(l.equals("eco:watch"))watching=true;
                else if(l.startsWith("eco:"))out.offer(l.substring(4));
            }
        }catch(IOException ignored){}finally{out.offer("EOF");}
    }
    PrintWriter writer;
    int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
    public IBinder onBind(Intent i){return null;}
boolean enhanced(){return p.getBoolean("expanded",true);}
    volatile boolean managed;
    ScheduledFuture<?> poll;
    void polling(boolean needed){
        if(!needed&&poll!=null){poll.cancel(false);poll=null;}
        if(needed&&poll==null&&!closed)poll=jobs.scheduleWithFixedDelay(()->tick(false,""),550,550,TimeUnit.MILLISECONDS);
    }
    final BroadcastReceiver packages=new BroadcastReceiver(){
        public void onReceive(Context c,Intent i){
            if(!closed&&managed&&(!i.getBooleanExtra(Intent.EXTRA_REPLACING,false)||Intent.ACTION_PACKAGE_ADDED.equals(i.getAction())))jobs.execute(()->configure(0));
        }
    };
    boolean applyList(Set<String> names)throws Exception{
        return "ok".equals(ask("lists:"+String.join(",",new TreeSet<>(names))));
    }
    void configure(int start){
        if(closed)return;
        try{
            boolean enabled=p.getBoolean("on",false)&&!p.getBoolean("paused",false);
            boolean use=enabled&&enhanced();
            if(!active.isEmpty()||!dormant.isEmpty())reset();
            previous=failed=lastPage="";
            if(use){
                if(!applyList(p.getStringSet("excluded",Collections.emptySet())))throw new IOException();
                status="增强深色 · 仅第三方应用默认开启";
            }else{
                if(!ask("restore").equals("ok"))throw new IOException();
                status=enabled?"标准深色 · 跟随前台应用":"已恢复系统配置";
            }
            managed=use;
            polling(enabled&&(!use||p.getBoolean("bar",true)));
            if(!enabled){
                p.edit().remove("restore").apply();
                ui.post(()->{display("");if(start>0)stopSelf(start);});
                return;
            }
            if(use&&!p.getBoolean("bar",true)){
                ui.post(()->display(""));
                disconnect();
            }else tick(false,"");
        }catch(Exception e){
            status="系统名单同步失败，请检查 Root 后重试";
            android.util.Log.e("EcoDark","sync",e);toast(status);
        }
    }
    void enhancedTick(boolean click,String expected)throws Exception{
        if(!p.getBoolean("bar",true)||!Settings.canDrawOverlays(this)||!awake()){
            if(!visible.isEmpty())ui.post(()->display(""));
            return;
        }
        String id=ask("?").split("\\|",2)[0];
        String show=allowed(id)&&DarkLists.thirdParty(this,id)?id:"";
        if(!visible.equals(show))ui.post(()->display(show));
        if(!click)return;
        if(show.isEmpty()||!show.equals(expected)){toast("前台应用已变化，请重试");return;}
        Set<String> names=new HashSet<>(p.getStringSet("excluded",Collections.emptySet()));
        if(!names.remove(id))names.add(id);
        if(!applyList(names)){
            toast("系统名单未更新，请检查设置");
            ui.post(()->{if(strip!=null)strip.warn();});return;
        }
        p.edit().putStringSet("excluded",names).apply();
        ui.post(()->{if(strip!=null&&visible.equals(id))strip.acknowledge();});
    }

    public void onCreate(){
        super.onCreate();
        p=prefs(this);wm=getSystemService(WindowManager.class);
        Intent h=new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME);
        android.content.pm.ResolveInfo ri=getPackageManager().resolveActivity(h,android.content.pm.PackageManager.MATCH_DEFAULT_ONLY);
        if(ri!=null&&ri.activityInfo!=null)home=ri.activityInfo.packageName;
        NotificationManager nm=getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("forceDark","强制深色",NotificationManager.IMPORTANCE_LOW));
        PendingIntent launch=PendingIntent.getActivity(this,0,new Intent(this,MainActivity.class),PendingIntent.FLAG_IMMUTABLE);
        startForeground(317,new Notification.Builder(this,"forceDark").setSmallIcon(android.R.drawable.ic_menu_view)
            .setContentTitle("EcoCore · 强制深色").setContentText("按应用管理配色 · 点按打开 EcoCore").setContentIntent(launch).setOngoing(true).build());
        status="正在连接…";
        IntentFilter f=new IntentFilter(Intent.ACTION_PACKAGE_ADDED);
        f.addAction(Intent.ACTION_PACKAGE_REMOVED);f.addDataScheme("package");
        if(Build.VERSION.SDK_INT>=33)registerReceiver(packages,f,Context.RECEIVER_NOT_EXPORTED);
        else registerReceiver(packages,f);

    }
    public int onStartCommand(Intent i,int flags,int start){
        jobs.execute(()->configure(start));
        return START_STICKY;
    }
    String ask(String q)throws Exception{
        if(proc==null){
            String path=getApplicationInfo().sourceDir;
            if(!path.matches("/[A-Za-z0-9_./=~+-]+"))throw new IOException();
            proc=new ProcessBuilder("su","-c","export CLASSPATH='"+path+"'; exec app_process /system/bin io.github.xyzhuang.ecocore.DarkWorker").redirectErrorStream(true).start();
            BufferedReader source=new BufferedReader(new InputStreamReader(proc.getInputStream()));
            BlockingQueue<String> channel=new LinkedBlockingQueue<>();
            replies=channel;
            new Thread(()->receive(source,channel),"DarkEvents").start();
            writer=new PrintWriter(proc.getOutputStream(),true);
        }
        writer.println(q);
        String result=replies.poll(8,TimeUnit.SECONDS);
        if(result==null||result.equals("EOF"))throw new IOException();
        return result;
    }
    void disconnect(){
        if(writer!=null)writer.close();
        proc=null;writer=null;
    }
    boolean awake(){
        return getSystemService(PowerManager.class).isInteractive()&&!getSystemService(KeyguardManager.class).isKeyguardLocked();
    }
    boolean allowed(String id){
        return id.contains(".")&&!id.equals(home)&&!id.equals(getPackageName())&&!id.equals("com.android.systemui")
            &&!id.endsWith(".permissioncontroller")&&!id.endsWith(".launcher")&&!id.equals("com.android.settings")
            &&!id.endsWith(".packageinstaller");
    }
    void toast(String s){ui.post(()->Toast.makeText(this,s,Toast.LENGTH_SHORT).show());}
    void reset()throws Exception{
        if(!active.isEmpty()||!dormant.isEmpty()){
            if(!"ok".equals(ask("~"+(active.isEmpty()?dormant:active))))throw new IOException();
            active=dormant="";
        }
    }
    void tick(boolean click,String expected){
        try{
            if(closed||!p.getBoolean("on",false)||p.getBoolean("paused",false))return;
            if(enhanced()){if(managed)enhancedTick(click,expected);return;}
            boolean ready=awake();
            boolean night=(getResources().getConfiguration().uiMode&Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES;
            String info=ready&&night?ask("?"):"-";
            int sep=info.indexOf('|');
            String id=sep<0?info:info.substring(0,sep);
            String page=sep<0?"":info.substring(sep+1);
            boolean held=page.startsWith("+");
            if(sep>=0&&!page.isEmpty())page=page.substring(1);
            if("error".equals(id))throw new IOException();
            boolean eligible=allowed(id);
            String show=eligible&&p.getBoolean("bar",true)&&Settings.canDrawOverlays(this)?id:"";
            if(!show.equals(visible))ui.post(()->display(show));
            if(click&&(!id.equals(expected)||show.isEmpty())){toast("前台应用已变化，请重试");return;}
            if(!eligible){
                previous="";failed="";lastPage="";
                // Do not repaint a cached dark task white on the way to Home.
                if((id.equals(home)||id.endsWith(".launcher"))&&night&&ready){
                    if(!active.isEmpty()){
                        if(!"ok".equals(ask("release")))throw new IOException();
                        dormant=active;active="";
                    }
                }else reset();
                status=!night?"请先开启系统深色模式":id.equals("paused")?"总控已暂停":"已开启 · 跟随前台应用";
                return;
            }
            Set<String> names=new HashSet<>(p.getStringSet("apps",Collections.emptySet()));
            boolean desired=names.contains(id)^click;
            boolean pageChanged=desired&&(!page.equals(lastPage)||(!held&&id.equals(active)&&!failed.equals(id)));
            lastPage=page;
            if(!click&&!pageChanged&&previous.equals(id)&&(desired==id.equals(active)||failed.equals(id)))return;
            failed="";
            if(desired||!active.isEmpty()||!dormant.isEmpty()||click){
                String answer=ask((desired?"+":"-")+id);
                if(!answer.equals("ok")){
                    if(answer.equals("stale")){previous="";wake();if(click)toast("前台应用已变化，请重试");return;}
                    switch(answer){
                        case "conflict":status="系统已有强制深色设置，未覆盖";break;
                        case "invert":status="系统增强反色已启用或无法读取，请检查系统设置";break;
                        case "list":status="系统已有颜色适配名单，未覆盖";break;
                        case "unsupported":status="当前系统不支持窗口刷新";break;
                        default:status="窗口刷新失败，请核对 Root";
                    }
                    if(click||!id.equals(previous))toast(status);
                    if(click)ui.post(()->{if(strip!=null&&visible.equals(id))strip.warn();});
                    previous=id;failed=id;
                    return;
                }
                active=desired?id:"";dormant="";
                if(click){
                    if(desired)names.add(id);else names.remove(id);
                    p.edit().putStringSet("apps",names).apply();
                    ui.post(()->{if(strip!=null&&visible.equals(id))strip.acknowledge();});
                }
            }
            previous=id;status=watching?"已开启 · 监听窗口切换":"已开启 · 跟随前台应用";
        }catch(Exception e){
            status="无法连接深色服务，请检查 Root";
            android.util.Log.e("EcoDark","service",e);
            if(click)toast(status);
            disconnect();ui.post(()->{display("");stopSelf();});
        }finally{if(!expected.isEmpty()){busy=false;ui.post(()->{if(strip!=null)strip.state();});}}
    }
final class Orb extends View {
        final Paint ink=new Paint(Paint.ANTI_ALIAS_FLAG);
        boolean compact,moon,right,warning;
        void warn(){
            warning=true;invalidate();
            postDelayed(()->{warning=false;invalidate();},2200);
        }
        Orb(){super(DarkService.this);setForceDarkAllowed(false);}
        void state(){
            moon=enhanced()?!p.getStringSet("excluded",Collections.emptySet()).contains(visible):
                    p.getStringSet("apps",Collections.emptySet()).contains(visible);
            setContentDescription((moon?"已选强制深色":"应用默认")+"，点按切换");
            invalidate();
        }
        void fill(int color){ink.setStyle(Paint.Style.FILL);ink.setColor(color);}
        void rim(int color,float w){ink.setStyle(Paint.Style.STROKE);ink.setColor(color);ink.setStrokeWidth(w);}
        @Override protected void onDraw(Canvas c){
            float d=getResources().getDisplayMetrics().density;
            c.save();c.scale(d,d);
            int base=moon?0xff202c52:0xfffff7de, accent=moon?0xffb4d6ff:0xffce6700;
            if(compact){
                float x=right?11:3;
                fill(0xff24334b);c.drawRoundRect(x,3,x+8,43,4,4,ink);
                rim(0xeaffffff,1);c.drawRoundRect(x,3,x+8,43,4,4,ink);
                fill(moon?0xff93c8ff:0xffffbf49);c.drawRoundRect(x+2,9,x+6,37,2,2,ink);
            }else{
                fill(0x45081126);c.drawCircle(23,24,22,ink);
                fill(base);c.drawCircle(23,23,20,ink);
                rim(moon?0xffd9e9ff:0xff805421,1.3f);c.drawCircle(23,23,19.5f,ink);
                fill(accent);
                if(moon){
                    c.drawCircle(22,23,11,ink);fill(base);c.drawCircle(27,19,10,ink);
                    fill(accent);c.drawCircle(30,16,1.7f,ink);c.drawCircle(26,21,1.1f,ink);
                }else{
                    c.drawCircle(23,23,6.4f,ink);rim(accent,2.3f);ink.setStrokeCap(Paint.Cap.ROUND);
                    for(int i=0;i<8;i++){c.drawLine(23,10,23,13.1f,ink);c.rotate(45,23,23);}
                }
                if(warning){
                    fill(0xffca3232);c.drawCircle(37,10,8,ink);
                    fill(Color.WHITE);ink.setTextSize(13);ink.setFakeBoldText(true);c.drawText("!",35,14,ink);
                }
                if(busy){rim(0xff16b894,3);c.drawCircle(23,23,21,ink);}
            }
            c.restore();
        }
        void acknowledge(){
            state();performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
            setScaleX(.83f);setScaleY(.83f);animate().scaleX(1).scaleY(1).setDuration(180).start();
        }
    }
    void display(String pkg){
        if(closed||!awake())pkg="";
        visible=pkg;
        if(pkg.isEmpty()){
            if(strip!=null){strip.removeCallbacks(dock);wm.removeViewImmediate(strip);strip=null;}
            return;
        }
        if(strip!=null){layoutOrb(false);return;}
        strip=new Orb();
        lp=new WindowManager.LayoutParams(dp(46),dp(46),WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE|WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT);
        lp.gravity=Gravity.TOP|Gravity.LEFT;
        lp.setTitle("EcoDark");
        strip.setOnClickListener(v->{
            if(busy||closed||visible.isEmpty())return;
            busy=true;strip.warning=false;String target=visible;
            layoutOrb(false);
            jobs.execute(()->tick(true,target));
        });
        strip.setOnTouchListener(new View.OnTouchListener(){
            float x,y;int left,top;boolean drag;
            String target;
            public boolean onTouch(View v,MotionEvent e){
                float dx=e.getRawX()-x,dy=e.getRawY()-y;
                switch(e.getActionMasked()){
                    case MotionEvent.ACTION_DOWN:
                        x=e.getRawX();y=e.getRawY();left=lp.x;top=lp.y;drag=false;target=visible;
                        v.removeCallbacks(dock);v.setAlpha(.76f);break;
                    case MotionEvent.ACTION_MOVE:
                        if(!drag&&Math.hypot(dx,dy)>ViewConfiguration.get(v.getContext()).getScaledTouchSlop()){
                            drag=true;
                            if(strip.compact){
                                strip.compact=false;lp.width=dp(46);left=(int)x-lp.width/2;strip.invalidate();
                            }
                        }
                        if(drag){lp.x=clamp(left+(int)dx,width());lp.y=clamp(top+(int)dy,height());wm.updateViewLayout(v,lp);}
                        break;
                    case MotionEvent.ACTION_UP:
                    case MotionEvent.ACTION_CANCEL:
                        v.setAlpha(1);
                        if(drag){
                            p.edit().putBoolean("right",lp.x>width()/2).putFloat("y",Math.min(1f,(float)lp.y/height())).apply();
                            layoutOrb(false);
                        }else if(e.getEventTime()-e.getDownTime()<ViewConfiguration.getLongPressTimeout()&&target.equals(visible)&&e.getActionMasked()==MotionEvent.ACTION_UP)v.performClick();
                        else layoutOrb(false);
                        break;
                }
                return true;
            }
        });
        try{layoutOrb(false);wm.addView(strip,lp);}
        catch(Exception e){strip.removeCallbacks(dock);strip=null;visible="";status="请允许显示在其他应用上层";android.util.Log.e("EcoDark","overlay",e);}
    }
    int clamp(int n,int max){return Math.max(0,Math.min(n,max));}
    int width(){return Math.max(1,getResources().getDisplayMetrics().widthPixels-lp.width);}
    int height(){return Math.max(1,getResources().getDisplayMetrics().heightPixels-lp.height-dp(72));}
    void layoutOrb(boolean small){
        if(strip==null)return;
        strip.removeCallbacks(dock);
        strip.compact=small;strip.right=p.getBoolean("right",true);
        lp.width=dp(small?22:46);
        int margin=small?0:dp(10);
        lp.x=strip.right?width()-margin:margin;
        lp.y=Math.round(p.getFloat("y",.31f)*height());
        strip.state();strip.setAlpha(1f);
        if(strip.isAttachedToWindow())wm.updateViewLayout(strip,lp);
        if(!small)strip.postDelayed(dock,6000);
    }
    final Runnable dock=()->layoutOrb(true);
    public void onConfigurationChanged(Configuration c){
        super.onConfigurationChanged(c);
        layoutOrb(false);
    }

    public void onDestroy(){
        unregisterReceiver(packages);closed=true;polling(false);display("");status="";
        jobs.execute(()->{try{reset();}catch(Exception ignored){}finally{disconnect();}});
        jobs.shutdown();super.onDestroy();
    }
}
