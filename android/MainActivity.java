package io.github.xyzhuang.ecocore;

import android.app.Activity;
import android.os.*;
import android.content.pm.*;
import android.graphics.*;
import android.graphics.drawable.Drawable;
import android.view.*;
import android.webkit.*;
import android.util.LruCache;
import java.io.*;
import java.util.concurrent.*;
import java.nio.charset.StandardCharsets;
import org.json.*;

public final class MainActivity extends Activity {
    static final String SITE="https://eco.invalid/", MODULE="/data/adb/modules/AppOpt", OWN="/data/adb/ecocore-apk";
    final ExecutorService localIO=Executors.newSingleThreadExecutor();
    static final ExecutorService worker=Executors.newSingleThreadExecutor();
    final LruCache<String,byte[]> icons=new LruCache<>(512);
    File iconDir;
    WebView view;
    String root;
    android.widget.FrameLayout frame;
    android.content.SharedPreferences prefs;
    boolean isNight(){
        String mode=prefs.getString("theme","black");
        return mode.equals("black") || (mode.equals("system") && (getResources().getConfiguration().uiMode & 48)==32);
    }
    void appearance(){
        boolean dark=isNight();
        int bg=dark?Color.BLACK:0xffdbf6e8;
        Window win=getWindow();
        frame.setBackgroundColor(bg);view.setBackgroundColor(bg);
        win.setStatusBarColor(bg);win.setNavigationBarColor(dark?Color.BLACK:0xfff3f5f9);
        win.setNavigationBarContrastEnforced(false);
        if(Build.VERSION.SDK_INT>=30){
            WindowInsetsController c=win.getInsetsController();
            int light=WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS|WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            if(c!=null)c.setSystemBarsAppearance(dark?0:light,light);
        }else win.getDecorView().setSystemUiVisibility(dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
    }
    static byte[] bytes(InputStream input) throws IOException{
        try(InputStream in=input;ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] b=new byte[8192];int n;
            while((n=in.read(b))!=-1){out.write(b,0,n);if(out.size()>2097152)throw new IOException();}
            return out.toByteArray();
        }
    }
    String asset(String path)throws IOException{return new String(bytes(getAssets().open(path)),StandardCharsets.UTF_8);}
    byte[] icon(String pkg)throws Exception{
        byte[] data=icons.get(pkg);if(data!=null)return data;
        long stamp=-1;
        try{stamp=getPackageManager().getPackageInfo(pkg,0).lastUpdateTime;}catch(Exception ignored){}
        if(iconDir!=null&&stamp>0){
            File file=new File(iconDir,pkg+".png");
            if(file.isFile()&&file.length()>0&&file.lastModified()>=stamp){
                try{byte[] hit=bytes(new FileInputStream(file));if(hit.length>0){icons.put(pkg,hit);return hit;}}catch(IOException ignored){}
            }
        }
        Drawable img=getPackageManager().getApplicationIcon(pkg);
        Bitmap bitmap=Bitmap.createBitmap(120,120,Bitmap.Config.ARGB_8888);
        img.setBounds(0,0,120,120);img.draw(new Canvas(bitmap));
        ByteArrayOutputStream stream=new ByteArrayOutputStream();
        bitmap.compress(Bitmap.CompressFormat.PNG,100,stream);bitmap.recycle();
        data=stream.toByteArray();icons.put(pkg,data);
        if(iconDir!=null&&stamp>0){
            try{
                File tmp=new File(iconDir,pkg+".tmp"),file=new File(iconDir,pkg+".png");
                try(FileOutputStream out=new FileOutputStream(tmp)){out.write(data);}
                tmp.setLastModified(stamp);
                if(!tmp.renameTo(file))tmp.delete();
            }catch(IOException ignored){}
        }
        return data;
    }
    @Override public void onCreate(Bundle state){
        super.onCreate(state);
        updates=new UpdateCheck(this);
        iconDir=new File(getCacheDir(),"icons");iconDir.mkdirs();
        view=new WebView(this);view.setForceDarkAllowed(false);getWindow().getDecorView().setForceDarkAllowed(false);
        prefs=getSharedPreferences("display",MODE_PRIVATE);
        frame=new android.widget.FrameLayout(this);
        frame.addView(view,new android.widget.FrameLayout.LayoutParams(-1,-1));
        if(Build.VERSION.SDK_INT>=30){
            getWindow().setDecorFitsSystemWindows(false);
            frame.setOnApplyWindowInsetsListener((v,i)->{
                android.graphics.Insets a=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
                v.setPadding(a.left,a.top,a.right,a.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        setContentView(frame);
        frame.requestApplyInsets();
        appearance();
        WebSettings opts=view.getSettings();
        opts.setAllowFileAccess(false);opts.setAllowContentAccess(false);opts.setJavaScriptEnabled(true);
        opts.setCacheMode(WebSettings.LOAD_NO_CACHE);
        view.setWebChromeClient(new WebChromeClient());
        view.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
            @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){
                String url=r.getUrl().toString();
                try{
                    if(url.equals(SITE)&&r.isForMainFrame())return new WebResourceResponse("text/html","UTF-8",getAssets().open("home.html"));
                    if(url.startsWith(SITE+"icons/")){
                        String pkg=r.getUrl().getLastPathSegment();
                        if(pkg!=null&&pkg.matches("[A-Za-z][A-Za-z0-9._]+"))return new WebResourceResponse("image/png",null,new ByteArrayInputStream(icon(pkg)));
                    }
                }catch(Exception ignored){}
                return new WebResourceResponse("text/plain","UTF-8",new ByteArrayInputStream(new byte[0]));
            }
        });
        view.addJavascriptInterface(new Bridge(),"Eco");
        view.loadUrl(SITE);
    }
    static String quote(String s){return "'"+s.replace("'","'\"'\"'")+"'";}
    static class Failure extends Exception{int code;Failure(int c){code=c;}}
    String su(String command,String input)throws Exception{
        java.lang.Process proc=new ProcessBuilder("su","-c",command).redirectErrorStream(true).start();
        try{
            try(OutputStream out=proc.getOutputStream()){if(input!=null)out.write(input.getBytes(StandardCharsets.UTF_8));}
            String s=new String(bytes(proc.getInputStream()),StandardCharsets.UTF_8);
            int code=proc.waitFor();if(code!=0)throw new Failure(code);
            return s;
        }finally{proc.destroy();}
    }
    void startHealth(){
        try{
            su("cd "+OWN+" || exit 60\numask 077\nexport apk="+quote(getApplicationInfo().sourceDir)+"\n"+
                "/data/adb/ksu/bin/busybox unzip -p \"$apk\" assets/health.sh >health.new && [ -s health.new ] && mv health.new health.sh && sh health.sh start",null);
        }catch(Exception e){android.util.Log.e("EcoCore","Health start failed",e);}
    }
    String brightnessCommand(String action)throws Exception{
        return su("cd "+OWN+" || exit 60\numask 077\nexport apk="+quote(getApplicationInfo().sourceDir)+"\n"+
            "/data/adb/ksu/bin/busybox unzip -p \"$apk\" assets/brightness.sh >brightness.new && [ -s brightness.new ] && mv brightness.new brightness.sh || exit 65\n"+
            "exec sh brightness.sh "+action,null);
    }
    String aodCommand(String action)throws Exception{
        String apk=quote(getApplicationInfo().sourceDir);
        return su("cd "+OWN+" || exit 60\numask 077\n"+
            "/data/adb/ksu/bin/busybox unzip -p "+apk+" assets/aod.sh >aod.new && [ -s aod.new ] && mv aod.new aod.sh || exit 65\n"+
            "exec sh aod.sh "+action,null);
    }
    String screenPreset(String result){
        if(!result.contains("ECO_SCREEN_PRESET"))return result;
        if(Build.VERSION.SDK_INT>=37){
            DarkService.prefs(this).edit().putBoolean("expanded",true).putBoolean("on",true)
                .putBoolean("bar",false).putBoolean("paused",false).putBoolean("restore",false).apply();
        }
        return result.replace("ECO_SCREEN_PRESET\n","").replace("ECO_SCREEN_PRESET","").trim();
    }
    String call(String op,String content,String hash)throws Exception{
        boolean powerCache=op.equals("powerCacheRead")||op.equals("powerCacheWrite");
        boolean paneCache=op.equals("paneCacheRead")||op.equals("paneCacheWrite");
        if(powerCache||paneCache||op.equals("cacheRead")||op.equals("cacheWrite")){
            android.util.AtomicFile file=new android.util.AtomicFile(new File(getCacheDir(),powerCache?"limits-v1.txt":paneCache?"panes-v1.json":"thread-list-v1.json"));
            if(op.equals("cacheRead")||op.equals("powerCacheRead")||op.equals("paneCacheRead")){
                try{return new String(file.readFully(),StandardCharsets.UTF_8);}catch(IOException e){return "";}
            }
            if(content.isEmpty()){file.delete();return "";}
            if(content.length()>1048576)throw new Failure(66);
            FileOutputStream stream=file.startWrite();
            try{stream.write(content.getBytes(StandardCharsets.UTF_8));file.finishWrite(stream);}
            catch(IOException e){file.failWrite(stream);throw e;}
            return "";
        }
        if(op.equals("connect")){
            root=null;
            String mode=su("apk="+quote(getApplicationInfo().sourceDir)+"\n"+asset("connect.sh"),null).trim();
            String result=screenPreset(mode);mode=result.split("\n",2)[0];
            if(mode.equals("standalone")||mode.equals("off")||mode.equals("incomplete"))root=OWN;
            else throw new Failure(60);
            if(mode.equals("incomplete")){
                try{call("master","off","");mode="off";result="off";}
                catch(Exception ex){result="incomplete\n部分设置仍未恢复，请重试关闭";}
            }
            if(root!=null)try{
                ScaleSwitch.init(this);
                if(android.os.Build.VERSION.SDK_INT>=33){
                    ScaleSwitch.recover(this);
                    String txn=ScaleBatch.prefs(this).getString("switchTxn","");
                    if(!txn.isEmpty()){
                        boolean resume=txn.startsWith("1")&&mode.equals("standalone");
                        ScaleSwitch.change(this,resume,txn.endsWith("1"));
                    }
                    ScaleBatch.protectSelf(this);
                }
            }catch(Exception ex){
                android.util.Log.w("EcoScale","self reset",ex);
                result+="\n部分应用或输入法缩放未能恢复，请刷新重试";
            }
            boolean active=mode.equals("standalone");
            DarkService.prefs(this).edit().putBoolean("paused",!active).apply();
            if(!active){
                DarkService.sync(this);
                try{ScaleSwitch.change(this,false,true);}
                catch(Exception ex){result="incomplete\n分辨率尚未完全恢复，请重试关闭";}
            }
            if(mode.equals("standalone")){
                startHealth();
                try { aodCommand("resume"); } catch(Exception failure) { result+="\n息屏显示恢复未确认，请检查屏幕页"; }
                DarkService.sync(this);
                new Thread(()->ScaleBatch.sync(getApplicationContext()),"ScaleDefaults").start();
                try { brightnessCommand("resume"); }
                catch(Exception failure) { result+="\n自动亮度调暗未恢复，请检查屏幕页"; }
            }
            return result;
        }
        if(root==null)throw new Failure(60);
        if(op.equals("scaleCatalog"))return ScaleBatch.catalog(this);
        if(op.equals("scaleReport"))return ScaleBatch.report(this).toString();
        if(op.equals("scalePreview"))return ScaleBatch.preview(this);
        if(op.equals("scaleLaunch")){
            if(!RenderScale.valid(this,content))throw new Failure(91);
            android.content.Intent launch=getPackageManager().getLaunchIntentForPackage(content);
            if(launch==null)throw new Failure(91);
            startActivity(launch);return "ok";
        }
        if(op.equals("scaleBatch")){
            JSONObject req=new JSONObject(content);
            JSONArray ids=req.getJSONArray("restart");
            java.util.Set<String> selected=new java.util.HashSet<>();
            for(int i=0;i<ids.length();i++)selected.add(ids.getString(i));
            return ScaleBatch.batch(this,req.getInt("level"),false,selected);
        }
        if(op.equals("renderScale")){
            JSONObject req=new JSONObject(content);
            String action=req.getString("action"),id=req.optString("id","");
            android.content.SharedPreferences p=DarkService.prefs(this);
            boolean overlay=android.provider.Settings.canDrawOverlays(this);
            if(action.equals("bar")){
                p.edit().putBoolean("scaleBar",req.getBoolean("bar")).apply();
                DarkService.sync(this);
            }else if(action.equals("save"))RenderScale.apply(this,id,req.getInt("n"),false);
            else if(!action.equals("read")&&!action.equals("select"))throw new Failure(66);
            int n=id.isEmpty()?100:RenderScale.read(this,id).value();
            return new JSONObject().put("level",ScaleBatch.level(this)).put("bar",p.getBoolean("scaleBar",false)).put("overlay",overlay).put("n",n).toString();
        }
        if(op.equals("dark"))return dark(content);
        if(op.equals("brightness") && content.matches("read|set [01] 3 (0|[1-9][0-9]?|100) 1 ([1-9][0-9]|100)"))
            return brightnessCommand(content);

        if(op.equals("stopRuoqing")){
            String cleanup="D=/data/user_de/0/com.ruoqing.freqcap/files/root\n"+
                "M=/data/adb/modules/elite_freq_cap\n"+
                "if [ -d \"$M\" ] && [ ! -e \"$M/disable\" ] && [ ! -e \"$M/remove\" ];then exit 82;fi\n"+
                "[ ! -L \"$D/cleanup.sh\" ] && [ ! -L \"$D/elite-freq\" ] || exit 83\n"+
                "set -- $(sha256sum \"$D/cleanup.sh\"); [ \"$1\" = 283b03150855abd7daf91cdd28f784d0b8d9aa12da0c63d9d93a9d6614ffb94e ] || exit 83\n"+
                "set -- $(sha256sum \"$D/elite-freq\"); [ \"$1\" = bc44aec444a4944f5512257d6d1b096508f9a760a31e15057929252679a1ea5d ] || exit 83\n"+
                "sh \"$D/cleanup.sh\" force \"$D\" /data/user_de/0/com.ruoqing.freqcap/files/runtime || exit 84";
            return su("exec /data/adb/ksu/bin/busybox nsenter -t 1 -m -- /system/bin/sh -c "+quote(cleanup),null);
        }
        if(op.equals("inspect"))return su(asset("inspect.sh"),null);
        if(op.equals("hzInfo"))return su("cd "+OWN+" || exit 60\nfor f in hz.warning display.warning;do if [ -s \"$f\" ];then cat \"$f\";fi;done; echo @caps; for f in cap.warning cpu.warning gpu.warning;do if [ -s \"$f\" ];then cat \"$f\";fi;done",null);
        if(op.equals("features")){
            String flags=su("cd "+OWN+" || exit 60\nfor k in caps touch thread refresh idle sleep;do if [ -e $k.off ];then echo $k;cat $k.off;echo end;fi;done\necho done",null);
            boolean reference="AAP-AN00".equals(Build.MODEL)&&Build.VERSION.SDK_INT>=31&&"SM8850".equals(Build.SOC_MODEL);
            return (reference?"":"experimental\n")+flags+(!ScaleSwitch.enabled(this)?"\nscale\nend\n":"");
        }
        if(op.equals("scalePending"))return ScaleSwitch.pending(this,content.equals("restart")).toString();
        if(op.equals("feature")&&content.matches("scale [01]")){
            if(Build.VERSION.SDK_INT<33)throw new Failure(94);
            if(DarkService.prefs(this).getBoolean("paused",false))throw new Failure(78);
            if(content.endsWith("1")&&!RenderScale.run("dumpsys platform_compat | grep 'name=DOWNSCALED;'").contains("name=DOWNSCALED;"))throw new Failure(94);
            ScaleSwitch.change(this,content.endsWith("1"),false);
            DarkService.sync(this);

            return "";
        }
        boolean feature=op.equals("feature")&&content.matches("(thread|caps|sleep|idle|refresh|touch) [01]");
        if(feature||op.equals("master")&&content.matches("on|off")){
            StringBuilder names=new StringBuilder();
            for(String k:prefs.getAll().keySet())if(k.matches("ecoAllow\\.[A-Za-z0-9_.]+")&&prefs.getBoolean(k,false))names.append(k.substring(9)).append("\n");
            String prep="cd "+OWN+" || exit 60\numask 077\napk="+quote(getApplicationInfo().sourceDir)+"\n"+
                "for f in master.sh brightness.sh aod.sh doze.sh adaptive.sh super.sh guard.sh power.sh;do /data/adb/ksu/bin/busybox unzip -p \"$apk\" assets/$f > \"$f.part\" && [ -s \"$f.part\" ] && mv \"$f.part\" \"$f\" || exit 65;done\n"+
                "awk '/^#__ECO_GUARD__/{while ((getline s < \"guard.sh\")>0) print s;next}{print}' power.sh >masterpower.sh || exit 65\n"+
                "cat >master.allow <<'ECO_END'\n"+names+"ECO_END\nexport apk\nexec sh master.sh "+(feature?"feature ":"")+content;
            if(feature)return su(prep,null);
            boolean on=content.equals("on");
            if(!on)DarkService.prefs(this).edit().putBoolean("paused",true).commit();
            String result;
            try{result=su(prep,null);}
            finally{
                if(!on){
                    DarkService.sync(this);
                    try{ScaleSwitch.change(this,false,true);}
                    catch(Exception ex){throw new Failure(95);}
                }
            }
            if(on)try{ScaleSwitch.change(this,true,true);}
            catch(Exception ex){result="partial";}
            if(content.equals("on"))startHealth();
            DarkService.prefs(this).edit().putBoolean("paused",content.equals("off")).apply();
            DarkService.sync(this);
            return result;
        }
        if(op.equals("aod")&&content.matches("read|on|off|restore|preset|save ([01][0-9]|2[0-3]):[0-5][0-9] ([01][0-9]|2[0-3]):[0-5][0-9] [1-3]"))return aodCommand(content);
        if(op.equals("sleepMode")&&content.matches("read|set [012] [0-9]{2,4}")){
            String body=asset("doze.sh");
            return su("cd "+OWN+" || exit 60\numask 077\ncat >doze.new <<'ECO_END'\n"+body+"\nECO_END\nmv doze.new doze.sh || exit 73\nexec sh doze.sh "+content,null);
        }
        if(op.equals("doze"))return su("cmd deviceidle get deep;cmd deviceidle get light;cmd deviceidle get charging",null);
        if(op.equals("super")&&content.matches("read|stop|set [0-3] [1-9][0-9]{0,4}s? [1-9][0-9]{0,4}( [01])?")){
            String body=asset("super.sh");
            return su("cd "+OWN+" || exit 60\numask 077\ncat >super.new <<'ECO_END'\n"+body+"\nECO_END\nmv super.new super.sh || exit 73\nexec sh super.sh "+content,null);
        }
        if(op.equals("device")&&content.matches("read|display (0|[1-9][0-9]{0,2})([.][0-9]{1,3})? (0|60|90|120|185) (60|90|120|185)|tune [0-9]{6,7} [0-9]{6,7} [0-9]{2,4}|locks|(rr|cpu|gpu) [01]|input (0|[1-9][0-9]{0,5}|reset)")){
            String body=asset("adaptive.sh");
            return su("cd "+OWN+" || exit 60\numask 077\ncat >adaptive.new <<'ECO_END'\n"+body+"\nECO_END\nmv adaptive.new adaptive.sh || exit 73\nexec sh adaptive.sh "+content,null);
        }
if(op.equals("freqExcept")){
            String base="cd "+OWN+" || exit 64\numask 077\nP=/data/adb/ecocore-power-v1\n";
            if(!content.equals("read")){
                String[] args=content.split(" ",2);
                if(args.length!=2||!args[0].matches("add|remove")||!args[1].matches("[a-zA-Z0-9_]+(\\.[a-zA-Z0-9_]+)+"))throw new Failure(72);
                boolean add=args[0].equals("add");
                if(add&&!RenderScale.valid(this,args[1]))throw new Failure(72);
                startHealth();
                base+="[ ! -e disable ] || exit 62\n"+
                    "touch freq.exempt || exit 73\n"+
                    "awk -v pkg='"+args[1]+"' '$0!=pkg && NF {print}' freq.exempt >freq.next || exit 73\n"+
                    (add?"echo '"+args[1]+"' >>freq.next || exit 73\n":"")+
                    "mv freq.next freq.exempt || exit 73\n"+
                    "export apk="+quote(getApplicationInfo().sourceDir)+"\n"+
                    "if [ -s $P/guard.pid ];then\n"+
                    " read -r gp <$P/guard.pid\n"+
                    " case $gp in ''|*[!0-9]*)exit 81;;esac\n"+
                    " if [ -p $P/watch.$gp ] && grep -q 'monitorExceptionsV41' $P/guard.sh;then (exec 6<>$P/watch.$gp;echo freqReload >&6)\n"+
                    " elif [ ! -e $P/changing ] && ps -p $gp -o ARGS | grep -Eq '^(/system/bin/)?sh /data/adb/ecocore-power-v1/guard[.]sh *$';then\n"+
                    "  kill -TERM $gp || exit 81\n"+
                    "  n=0;while kill -0 $gp 2>/dev/null && [ $n -lt 70 ];do sleep .1;n=$((n+1));done\n"+
                    "  kill -0 $gp 2>/dev/null && exit 81\n"+
                    " fi\nfi\n"+
                    "if [ -s $P/applied ];then sh health.power recover || exit 81;fi\n";
            }
            String data=su(base+"if [ -f freq.exempt ];then cat freq.exempt;fi",null);
            JSONArray out=new JSONArray();
            for(String id:data.split("\n")){
                if(!id.matches("[a-zA-Z0-9_]+(\\.[a-zA-Z0-9_]+)+"))continue;
                String label=id;
                try{label=getPackageManager().getApplicationInfo(id,0).loadLabel(getPackageManager()).toString();}catch(Exception ignored){}
                out.put(new JSONObject().put("id",id).put("name",label));
            }
            return out.toString();
        }

        if(op.equals("power")&&content.matches("read|reset|apply [0-9]{6,7} [0-9]{6,7} [0-9]{1,4} (0|1|15|16|1[0-5][0-9]|16[0-3]) [0-3] [0-9]{6,7} [1-9][0-9]{2,4} [01]")){
            return su("apk="+quote(getApplicationInfo().sourceDir)+"\nset -- "+content+"\n"+asset("power.sh").replace("#__ECO_GUARD__",asset("guard.sh")),null);
        }
        String prefix="cd "+root+" || exit 64\n[ ! -e disable ] && [ ! -e remove ] || exit 62\n";
        if(root.equals(OWN))prefix+="[ ! -d "+MODULE+" ] || [ -e "+MODULE+"/disable ] || [ -e "+MODULE+"/remove ] || exit 62\n";
        if(op.equals("listState")){
            String state=su(prefix+
                "if x=$(stat -c '%i:%s:%y' /data/system/packages.list system-policy.conf sync-apps.sh 2>/dev/null);then echo \"$x\" | sha256sum;else echo;fi\n"+
                "sha256sum exceptions.conf && cat exceptions.conf",null);
            return state.startsWith("\n")?state:java.util.Locale.getDefault().toLanguageTag()+":"+state;
        }
        if(op.equals("restorePreset")&&hash.matches("[0-9a-f]{64}")){
            String result=screenPreset(su(prefix+"umask 077\nexport apk="+quote(getApplicationInfo().sourceDir)+"\n"+
                "set -- restore "+hash+"\n"+asset("first-run.sh"),null));
            DarkService.sync(this);
            return result;
        }
        if(op.equals("list"))return su(prefix+"sh sync-apps.sh list",null);
        if(op.equals("read"))return su(prefix+"sha256sum exceptions.conf && cat exceptions.conf",null);
        if(op.equals("save")&&hash.matches("[0-9a-f]{64}")&&content.length()<262144&&content.indexOf(0)==-1)
            return su(prefix+"sh sync-apps.sh save "+hash,content);
        throw new Failure(66);
    }
    void standby(int mode,int delay){
        if(isDestroyed()||isFinishing())return;
        android.app.AlertDialog.Builder b=new android.app.AlertDialog.Builder(this,isNight()?android.R.style.Theme_Material_Dialog_Alert:android.R.style.Theme_Material_Light_Dialog_Alert);
        android.content.Context ctx=b.getContext();
        android.widget.LinearLayout box=new android.widget.LinearLayout(ctx);
        box.setOrientation(1);box.setPadding(px(22),px(6),px(22),px(6));
        android.widget.RadioGroup modes=new android.widget.RadioGroup(ctx);
        for(String label:new String[]{"系统默认","温和 · 两段各 20 秒","激进 · 自定义倒计时"}){
            android.widget.RadioButton r=new android.widget.RadioButton(ctx);
            r.setId(View.generateViewId());r.setText(label);r.setTextSize(15);modes.addView(r,-1,px(45));
        }
        modes.check(modes.getChildAt(mode).getId());box.addView(modes);
        android.widget.EditText timer=new android.widget.EditText(ctx);
        timer.setInputType(android.text.InputType.TYPE_CLASS_NUMBER);timer.setSingleLine();timer.setText(String.valueOf(delay));
        timer.setHint("10–1800 秒");timer.setSelectAllOnFocus(true);timer.setTextSize(16);
        android.widget.LinearLayout line=new android.widget.LinearLayout(ctx);
        android.widget.TextView unit=new android.widget.TextView(ctx);unit.setText("秒   ·   10 至 1800");unit.setTextSize(14);
        line.addView(timer,new android.widget.LinearLayout.LayoutParams(0,-2,1));line.addView(unit);box.addView(line);
        android.widget.TextView hint=new android.widget.TextView(ctx);hint.setTextSize(13);hint.setPadding(0,px(7),0,px(5));box.addView(hint);
        Runnable refresh=()->{
            int i=modes.indexOfChild(modes.findViewById(modes.getCheckedRadioButtonId()));
            line.setVisibility(i==2?View.VISIBLE:View.GONE);
            hint.setText(i==0?"由 Android 管理待机。":i==1?"系统仍会合并计时并检测静止状态，实际进入时间可能超过两分钟。":"断电息屏后计时，到点请求一次深度待机并立即解除强制标记。闹钟保护或系统休眠可能推迟或阻止进入。可能影响通知、音乐和后台同步。");
        };
        modes.setOnCheckedChangeListener((g,id)->refresh.run());refresh.run();
        android.widget.ScrollView scroll=new android.widget.ScrollView(ctx);scroll.addView(box);
        android.app.AlertDialog dlg=b.setTitle("深度待机").setView(scroll).setNegativeButton("取消",null)
            .setNeutralButton("白名单",(d,w)->allowList()).setPositiveButton("保存",null).create();
        dlg.setCanceledOnTouchOutside(true);dlg.show();
        int bg=isNight()?0xff1c211f:0xffffffff,fg=isNight()?0xffedf5f2:0xff152b27;
        int accent=isNight()?0xff78dfac:0xff106549;
        Window win=dlg.getWindow();
        win.setBackgroundDrawable(pill(bg,28));win.setGravity(Gravity.BOTTOM);win.setDimAmount(.58f);
        win.setLayout(getResources().getDisplayMetrics().widthPixels-px(24),-2);
        scroll.setBackgroundColor(bg);box.setBackgroundColor(bg);scroll.setOverScrollMode(View.OVER_SCROLL_NEVER);
        hint.setTextColor(isNight()?0xffb2bfb9:0xff546860);timer.setTextColor(fg);unit.setTextColor(fg);
        for(int i=0;i<modes.getChildCount();i++){
            android.widget.RadioButton r=(android.widget.RadioButton)modes.getChildAt(i);
            r.setTextColor(fg);r.setButtonTintList(android.content.res.ColorStateList.valueOf(accent));
        }
        for(int i=-3;i<=-1;i++)dlg.getButton(i).setTextColor(accent);
        dlg.getButton(-1).setOnClickListener(v->{
            int choice=modes.indexOfChild(modes.findViewById(modes.getCheckedRadioButtonId()));
            int seconds=delay;
            if(choice==2){
                try{seconds=Integer.parseInt(timer.getText().toString());}catch(Exception e){seconds=0;}
                if(seconds<10||seconds>1800){timer.setError("请输入 10 至 1800 的整数");return;}
            }
            view.evaluateJavascript("setDoze("+choice+","+seconds+")",null);dlg.dismiss();
        });
    }

    final class Entry {
        String pkg,title,spell; boolean checked,fixed;
        Entry(String p,String t,boolean c,boolean f){pkg=p;title=t;spell=AppSearch.keys(t);checked=c;fixed=f;}
        public String toString(){return title+(fixed?" · 已有豁免":"")+"\n"+pkg;}
    }
    java.util.Set<String> exemptions() throws Exception {
        java.util.Set<String> all=new java.util.HashSet<>();
        String raw=su("cmd deviceidle whitelist",null);
        for(String row:raw.split("\n")){
            String[] v=row.split(",");
            if(v.length>=2&&(v[0].equals("system")||v[0].equals("user")))all.add(v[1]);
        }
        if(all.isEmpty())throw new IOException();
        return all;
    }
    void toast(String s){if(!isDestroyed())android.widget.Toast.makeText(this,s,android.widget.Toast.LENGTH_SHORT).show();}
    void allowList(){
        worker.execute(()->{
            try{
                java.util.Set<String> all=exemptions();
                java.util.ArrayList<Entry> rows=new java.util.ArrayList<>();
                PackageManager pm=getPackageManager();
                for(ApplicationInfo a:pm.getInstalledApplications(0)){
                    String p=a.packageName;
                    if(!p.matches("[a-zA-Z0-9_]+(\\.[a-zA-Z0-9_]+)*"))continue;
                    boolean c=all.contains(p);
                    rows.add(new Entry(p,pm.getApplicationLabel(a).toString(),c,c&&!prefs.getBoolean("ecoAllow."+p,false)));
                }
                rows.sort((a,b)->a.checked==b.checked?a.title.compareToIgnoreCase(b.title):a.checked?-1:1);
                runOnUiThread(()->showAllow(rows));
            }catch(Exception e){runOnUiThread(()->toast("读取系统白名单失败"));}
        });
    }
    void showAllow(java.util.ArrayList<Entry> rows){
        if(isDestroyed()||isFinishing())return;
        android.app.AlertDialog.Builder builder=new android.app.AlertDialog.Builder(this,isNight()?android.R.style.Theme_Material_Dialog_Alert:android.R.style.Theme_Material_Light_Dialog_Alert);
        android.content.Context ctx=builder.getContext();
        android.widget.LinearLayout layout=new android.widget.LinearLayout(ctx);
        layout.setOrientation(1);
        android.widget.EditText search=new android.widget.EditText(ctx);
        search.setSingleLine();search.setHint("搜索名称、拼音或包名");
        android.widget.ListView list=new android.widget.ListView(ctx);
        layout.addView(search,-1,-2);layout.addView(list,-1,(int)(getResources().getDisplayMetrics().heightPixels*.45));
        java.util.ArrayList<Entry> visible=new java.util.ArrayList<>(rows);
        android.widget.ArrayAdapter<Entry> adapter=new android.widget.ArrayAdapter<Entry>(ctx,android.R.layout.simple_list_item_multiple_choice,visible){
            public boolean areAllItemsEnabled(){return false;}
            public boolean isEnabled(int i){return !getItem(i).fixed;}
            public View getView(int i,View old,ViewGroup parent){
                android.widget.CheckedTextView t=(android.widget.CheckedTextView)super.getView(i,old,parent);
                Entry e=getItem(i);t.setSingleLine(false);t.setTextSize(14);t.setChecked(e.checked);t.setAlpha(e.fixed?.55f:1f);
                return t;
            }
        };
        list.setAdapter(adapter);
        list.setOnItemClickListener((parent,v,i,id)->{
            Entry e=visible.get(i);if(e.fixed)return;
            if(prefs.getBoolean("vibration",true))v.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK);
            list.setEnabled(false);
            worker.execute(()->{
                boolean want=!e.checked;
                try{
                    if(exemptions().contains(e.pkg)!=e.checked)throw new IOException();
                    su("cmd deviceidle whitelist "+(want?"+":"-")+e.pkg,null);
                    if(exemptions().contains(e.pkg)!=want)throw new IOException();
                    su("touch "+OWN+"/super.reload",null);
                    prefs.edit().putBoolean("ecoAllow."+e.pkg,want).apply();
                    runOnUiThread(()->{e.checked=want;adapter.notifyDataSetChanged();toast(want?"已加入白名单":"已撤销豁免");});
                }catch(Exception err){runOnUiThread(()->toast("修改未确认，请重新打开白名单核对"));}
                finally{runOnUiThread(()->list.setEnabled(true));}
            });
        });
        search.addTextChangedListener(new android.text.TextWatcher(){
            public void afterTextChanged(android.text.Editable s){
                String q=s.toString().trim().toLowerCase(java.util.Locale.ROOT);
                visible.clear();
                for(Entry e:rows)if(e.toString().toLowerCase(java.util.Locale.ROOT).contains(q)||e.spell.contains(q))visible.add(e);
                adapter.notifyDataSetChanged();
            }
            public void beforeTextChanged(CharSequence s,int start,int count,int after){}
            public void onTextChanged(CharSequence s,int start,int before,int count){}
        });
        builder.setTitle("Doze 白名单 · 点选即保存").setView(layout).setPositiveButton("完成",null).show();
    }

    int px(int dp){return Math.round(dp*getResources().getDisplayMetrics().density);}
    android.graphics.drawable.GradientDrawable pill(int color,int radius){
        android.graphics.drawable.GradientDrawable d=new android.graphics.drawable.GradientDrawable();
        d.setColor(color);d.setCornerRadius(px(radius));return d;
    }
    // Only duration pickers have a numeric entry. Frequencies remain discrete.
    void durationEntry(String id,JSONObject selected,android.widget.LinearLayout panel,
                       android.app.Dialog dialog,int fg,int muted,int cell){
        boolean decimal=id.equals("delay")||id.equals("pDelay");
        int scale=decimal?1000:1;
        int minimum,maximum;
        String hint,unit=id.equals("input")?"ms":"秒";
        switch(id){
            case "input": minimum=0; maximum=selected.optInt("max",100);hint="0–"+maximum;break;
            case "pDelay": minimum=200;maximum=60000;hint="0.2–60";break;
            case "delay": minimum=50;maximum=300000;hint="0.05–300";break;
            case "period": minimum=10;maximum=86400;hint="10–86400";break;
            case "windowS": minimum=1;maximum=86399;hint="1–86399";break;
            default:return;
        }
        String value=selected.optString("value","");
        if(value.matches("[0-9]+s?([.][0-9]+)?")){
            if(id.equals("period"))value=value.endsWith("s")?value.substring(0,value.length()-1):String.valueOf(Integer.parseInt(value)*60);
            if(id.equals("pDelay"))value=new java.math.BigDecimal(value).movePointLeft(3).stripTrailingZeros().toPlainString();
        }else value="";
        android.widget.TextView desc=new android.widget.TextView(this);
        desc.setTextColor(muted);desc.setTextSize(12);desc.setPadding(px(6),px(14),0,px(7));
        desc.setText("自定义  ·  "+hint+" "+unit+(decimal?"，最多三位小数":"，整数"));
        panel.addView(desc);
        android.widget.LinearLayout row=new android.widget.LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.EditText field=new android.widget.EditText(this);
        field.setSingleLine();field.setTextSize(16);field.setTextColor(fg);
        field.setInputType(android.text.InputType.TYPE_CLASS_NUMBER|(decimal?android.text.InputType.TYPE_NUMBER_FLAG_DECIMAL:0));
        field.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_DONE);
        field.setText(value);field.setSelectAllOnFocus(true);
        field.setBackground(pill(cell,16));field.setPadding(px(13),0,px(10),0);
        field.setContentDescription("自定义时长，单位"+unit);
        row.addView(field,new android.widget.LinearLayout.LayoutParams(0,px(46),1));
        android.widget.TextView suffix=new android.widget.TextView(this);
        suffix.setText(unit);suffix.setTextSize(14);suffix.setTextColor(muted);suffix.setGravity(Gravity.CENTER);
        row.addView(suffix,px(42),px(46));
        android.widget.TextView use=new android.widget.TextView(this);
        use.setText(id.equals("input")?"应用":"选用");use.setTextSize(15);
        use.setTypeface(Typeface.DEFAULT_BOLD);use.setGravity(Gravity.CENTER);
        use.setTextColor(0xff092e24);use.setBackground(pill(0xff78dfac,18));
        row.addView(use,px(76),px(46));panel.addView(row);
        use.setOnClickListener(v->{
            String raw=field.getText().toString().trim().replace(',','.');
            int n;
            try{
                if(!raw.matches(decimal?"[0-9]{0,6}([.][0-9]{1,3})?":"[0-9]{1,6}"))throw new NumberFormatException();
                n=new java.math.BigDecimal(raw).multiply(java.math.BigDecimal.valueOf(scale)).intValueExact();
                if(n<minimum||n>maximum)throw new NumberFormatException();
            }catch(ArithmeticException|NumberFormatException ex){
                field.requestFocus();field.setError("请输入 "+hint+" "+unit+(decimal?"，最多三位小数":"的整数"));return;
            }
            view.evaluateJavascript("customDuration("+JSONObject.quote(id)+","+n+")",null);
            dialog.dismiss();
        });
        field.setOnEditorActionListener((v,action,event)->{
            if(action!=android.view.inputmethod.EditorInfo.IME_ACTION_DONE)return false;
            use.performClick();return true;
        });
    }


    void choices(String id,String name,String raw,int selected){
        if(isFinishing()||isDestroyed()||!id.matches("pStyle|pFloor|pDelay|capA|capB|capG|idle|highHz|lowHz|delay|offA|offB|idleG|input|theme|period|windowS|superMethod"))return;
        try{
            JSONArray items=new JSONArray(raw);
            if(items.length()>60||items.length()==0)return;
            boolean dark=isNight();
            int bg=dark?0xff1c211f:0xffffffff,fg=dark?0xffedf5f2:0xff152b27;
            int muted=dark?0xffb2bfb9:0xff546860,cell=dark?0xff303934:0xfff1f5f4;
            android.app.Dialog dialog=new android.app.Dialog(this,android.R.style.Theme_Material_Dialog_NoActionBar);
            android.widget.LinearLayout panel=new android.widget.LinearLayout(this);
            panel.setOrientation(1);panel.setPadding(px(14),px(12),px(14),px(17));panel.setBackground(pill(bg,28));
            android.widget.LinearLayout row=new android.widget.LinearLayout(this);
            row.setGravity(Gravity.CENTER_VERTICAL);
            android.widget.TextView title=new android.widget.TextView(this),done=new android.widget.TextView(this);
            boolean freq=id.matches("pFloor|capA|capB|capG|idle|offA|offB|idleG");
            title.setText(name+(freq?"   ·   MHz":""));title.setTextColor(fg);title.setTextSize(16);title.setTypeface(Typeface.DEFAULT_BOLD);
            title.setPadding(px(4),0,0,0);
            done.setText("取消");done.setTextSize(13);done.setTextColor(muted);done.setGravity(Gravity.CENTER);
            done.setOnClickListener(v->dialog.dismiss());
            row.addView(title,new android.widget.LinearLayout.LayoutParams(0,-2,1));row.addView(done,px(52),px(44));panel.addView(row);
            android.widget.ScrollView scroll=new android.widget.ScrollView(this);
            android.widget.GridLayout grid=new android.widget.GridLayout(this);
            int cols=freq?3:2;grid.setColumnCount(cols);
            int rows=0;
            for(int i=0;i<items.length();i++){
                JSONObject o=items.getJSONObject(i);
                if(o.optBoolean("skip"))continue;
                final int index=i;
                android.widget.TextView t=new android.widget.TextView(this);
                t.setText(o.getString("label").replace(" MHz",""));t.setTextSize(13);t.setGravity(Gravity.CENTER);
                t.setSingleLine();t.setAutoSizeTextTypeUniformWithConfiguration(10,13,1,android.util.TypedValue.COMPLEX_UNIT_SP);
                t.setTextColor(i==selected?0xff092e24:fg);t.setBackground(pill(i==selected?0xff78dfac:cell,17));
                t.setSelected(i==selected);
                t.setOnClickListener(v->{
                    if(prefs.getBoolean("vibration",true))v.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK);
                    view.evaluateJavascript("chooseEco("+JSONObject.quote(id)+","+index+")",null);dialog.dismiss();
                });
                android.widget.GridLayout.LayoutParams lp=new android.widget.GridLayout.LayoutParams(android.widget.GridLayout.spec(rows/cols),android.widget.GridLayout.spec(rows%cols,1f));
                lp.width=0;lp.height=px(42);lp.setMargins(px(3),px(3),px(3),px(3));grid.addView(t,lp);rows++;
            }
            boolean timed=id.matches("input|delay|pDelay|period|windowS");
            scroll.addView(grid,-1,-2);panel.addView(scroll,-1,Math.min(px(48*((rows+cols-1)/cols)),(int)(getResources().getDisplayMetrics().heightPixels*(timed?.33:.61))));
            if(timed){
                JSONObject opt=items.optJSONObject(selected);
                durationEntry(id,opt==null?new JSONObject():opt,panel,dialog,fg,muted,cell);
                panel.setFocusableInTouchMode(true);panel.requestFocus();
                dialog.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE|WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN);
            }
            dialog.setContentView(panel);dialog.setCanceledOnTouchOutside(true);
            Window w=dialog.getWindow();w.setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(Color.TRANSPARENT));
            w.setGravity(Gravity.BOTTOM);w.setDimAmount(.58f);
            WindowManager.LayoutParams attr=w.getAttributes();attr.y=px(10);w.setAttributes(attr);
            dialog.show();w.setLayout(Math.min(px(470),getResources().getDisplayMetrics().widthPixels-px(20)),-2);
        }catch(Exception e){toast("无法读取选项，请刷新");}
    }

    volatile boolean awaitingOverlay;
    String dark(String cmd)throws Exception{
        android.content.SharedPreferences p=DarkService.prefs(this);
        String listKey=p.getBoolean("expanded",true)?"excluded":"apps";
        if(cmd.matches("(on|bar|expanded) [01]")){
            String key=cmd.split(" ")[0];
            boolean flag=cmd.endsWith("1");
            if(key.equals("on"))p.edit().putBoolean("restore",!flag).putBoolean("paused",false).apply();
            p.edit().putBoolean(key,flag).apply();
            if(key.equals("expanded"))listKey=flag?"excluded":"apps";
            DarkService.sync(this);
        }else if(cmd.matches("(add|remove) [a-zA-Z0-9_.]+")&&cmd.substring(cmd.indexOf(" ")+1).matches("[a-zA-Z0-9_.]+")){
            java.util.Set<String> saved=new java.util.HashSet<>(p.getStringSet(listKey,java.util.Collections.emptySet()));
            if(cmd.substring(cmd.indexOf(" ")+1).equals(getPackageName()))throw new Failure(66);
            if(cmd.startsWith("add ")&&listKey.equals("excluded")&&!DarkLists.thirdParty(this,cmd.substring(4)))throw new Failure(66);
            if(cmd.startsWith("add "))saved.add(cmd.substring(4));else saved.remove(cmd.substring(7));
            p.edit().putStringSet(listKey,saved).apply();DarkService.sync(this);
        }else if(cmd.equals("permission")){
            awaitingOverlay=true;
            runOnUiThread(()->{
                try{startActivity(new android.content.Intent(android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,android.net.Uri.parse("package:"+getPackageName())));}
                catch(Exception e){toast("请在系统设置中允许 EcoCore 显示在其他应用上层");}
            });
        }else if(!cmd.equals("read"))throw new Failure(66);
        JSONObject result=new JSONObject();
        result.put("expanded",p.getBoolean("expanded",true));
        result.put("on",p.getBoolean("on",false)).put("bar",p.getBoolean("bar",true))
              .put("overlay",android.provider.Settings.canDrawOverlays(this)).put("state",DarkService.status)
              .put("night",(getResources().getConfiguration().uiMode&48)==32).put("supported",Build.VERSION.SDK_INT>=37);
        JSONArray apps=new JSONArray();
        for(String pkg:new java.util.TreeSet<>(p.getStringSet(listKey,java.util.Collections.emptySet()))){
            if(pkg.equals(getPackageName())||listKey.equals("excluded")&&!DarkLists.thirdParty(this,pkg))continue;
            String name=pkg;
            try{name=getPackageManager().getApplicationLabel(getPackageManager().getApplicationInfo(pkg,0)).toString();}catch(Exception ignored){}
            apps.put(new JSONObject().put("pkg",pkg).put("name",name));
        }
        JSONArray choices=new JSONArray();
        android.content.Intent intent=new android.content.Intent(android.content.Intent.ACTION_MAIN).addCategory(android.content.Intent.CATEGORY_LAUNCHER);
        java.util.Set<String> seen=new java.util.HashSet<>(p.getStringSet(listKey,java.util.Collections.emptySet()));
        for(ResolveInfo item:getPackageManager().queryIntentActivities(intent,0)){
            String id=item.activityInfo.packageName;
            if(!id.equals(getPackageName())&&(listKey.equals("excluded")?(item.activityInfo.applicationInfo.flags&ApplicationInfo.FLAG_SYSTEM)==0:!id.equals(getPackageName()))&&seen.add(id))choices.put(new JSONObject().put("name",item.loadLabel(getPackageManager()).toString()).put("pkg",id));
        }
        if(listKey.equals("excluded")){
            for(ApplicationInfo app:getPackageManager().getInstalledApplications(0)){
                if(!app.packageName.equals(getPackageName())&&(app.flags&ApplicationInfo.FLAG_SYSTEM)==0&&seen.add(app.packageName))choices.put(new JSONObject().put("name",app.loadLabel(getPackageManager()).toString()).put("pkg",app.packageName));
            }
        }
        return result.put("choices",choices).put("apps",apps).toString();
    }
    private UpdateCheck updates;
    @Override protected void onResume(){super.onResume();updates.resume();
        if(awaitingOverlay){
            awaitingOverlay=false;
            if(android.provider.Settings.canDrawOverlays(this))DarkService.sync(this);
        }
        if(view!=null)view.evaluateJavascript("if(typeof loadDark==='function' && document.getElementById('darkCard')?.offsetWidth)loadDark()",null);}
    @Override protected void onPause(){updates.pause();super.onPause();}
    final class Bridge {
        @JavascriptInterface public void checkUpdates(){runOnUiThread(()->updates.check(true));}
        @JavascriptInterface public void pick(String id,String name,String choicesJson,int i){runOnUiThread(()->choices(id,name,choicesJson,i));}
        @JavascriptInterface public void sharedList(){runOnUiThread(()->allowList());}

        @JavascriptInterface public void standbyPage(int mode,int delay){if(mode>=0&&mode<=2&&delay>=10&&delay<=1800)runOnUiThread(()->standby(mode,delay));}
        @JavascriptInterface public String theme(){return prefs.getString("theme","black");}
        @JavascriptInterface public boolean dark(){return isNight();}
        @JavascriptInterface public boolean vibration(){return prefs.getBoolean("vibration",true);}
        @JavascriptInterface public void configure(String t,boolean h){
            if(!t.matches("black|light|system"))return;
            prefs.edit().putString("theme",t).putBoolean("vibration",h).apply();
            runOnUiThread(()->appearance());
        }
        @JavascriptInterface public void tap(int type){
            if(!vibration())return;
            runOnUiThread(()->{
                if(isDestroyed())return;
                int k=type==2&&Build.VERSION.SDK_INT>=30?HapticFeedbackConstants.CONFIRM:
                    type==1?HapticFeedbackConstants.CONTEXT_CLICK:HapticFeedbackConstants.KEYBOARD_TAP;
                if(!frame.performHapticFeedback(k))frame.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
            });
        }
        @JavascriptInterface public String labels(String value){
            JSONObject labels=new JSONObject();
            try{
                PackageManager pm=getPackageManager();JSONArray pkgs=new JSONArray(value);
                for(int i=0;i<Math.min(pkgs.length(),100);i++){
                    String pkg=pkgs.getString(i);
                    try{labels.put(pkg,pm.getApplicationLabel(pm.getApplicationInfo(pkg,0)).toString());}catch(Exception ignored){}
                }
            }catch(Exception ignored){}
            return labels.toString();
        }
        @JavascriptInterface public void request(int id,String op,String data,String hash){
            boolean local=op.equals("spellings")||op.equals("threadLabels")||op.equals("cacheRead")||op.equals("cacheWrite")
                    ||op.equals("paneCacheRead")||op.equals("paneCacheWrite")
                    ||op.equals("powerCacheRead")||op.equals("powerCacheWrite");
            (local?localIO:worker).execute(()->{
                int status=0;String out="";
                try{out=op.equals("spellings")?AppSearch.index(data):op.equals("threadLabels")?labels(data):call(op,data,hash);}catch(Failure e){status=e.code;}catch(Exception e){
                    android.util.Log.e("EcoBridge","Failed operation "+op,e);
                    status=op.equals("master")||op.equals("feature")?78:op.equals("freqExcept")?81:op.startsWith("scale")?91:op.equals("renderScale")?92:60;
                }
                String code="ecoReply("+id+","+status+","+JSONObject.quote(out)+")";
                runOnUiThread(()->{if(!isDestroyed())view.evaluateJavascript(code,null);});
            });
        }
    }
    @Override public void onBackPressed(){
        view.evaluateJavascript("(()=>{if(document.getElementById('batchConfirm')?.open){document.getElementById('batchConfirm').close('cancel');return true}if(document.getElementById('chooseApps')?.open){document.getElementById('chooseApps').close();return true}if(typeof restoring!=='undefined'&&restoring)return true;if(document.body.classList.contains('paused'))return false;if($('prefs').open){$('prefs').close();return true}if($('sheet').open){if(!busy)$('sheet').close();return true}if(busy)return true;if(dirty())return !confirm('退出并放弃未保存的修改？');if(!$('power').hidden){page(textMode);return true}if(!$('editor').hidden){page(false);return true}if(multi){$('multi').click();return true}return false})()",v->{if("false".equals(v))finish();});
    }
    @Override protected void onDestroy(){updates.destroy();localIO.shutdown();view.removeJavascriptInterface("Eco");view.destroy();super.onDestroy();}
}
