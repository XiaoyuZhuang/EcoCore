package io.github.xyzhuang.ecocore;

import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import javax.net.ssl.HttpsURLConnection;
import org.json.JSONObject;

// Independent of the privileged shell worker. Network responses never reach WebView or su.
final class UpdateCheck {
    private static final String API="https://api.github.com/repos/XiaoyuZhuang/EcoCore/releases/latest";
    private static final String PAGE="https://github.com/XiaoyuZhuang/EcoCore/releases/latest";
    private static final int TIMEOUT=20000;
    private final MainActivity host;
    private final Handler ui=new Handler(Looper.getMainLooper());
    private final SharedPreferences prefs;
    private boolean visible,manual;
    private String pending;
    private Attempt current;
    private AlertDialog dialog;
    private final class Attempt {
        final long deadline=SystemClock.elapsedRealtime()+TIMEOUT;
        volatile HttpsURLConnection connection;
        volatile boolean cancelled;
        final Runnable expire=()->finish(this,null);
        void cancel(){
            cancelled=true;
            ui.removeCallbacks(expire);
            HttpsURLConnection c=connection;
            if(c!=null)new Thread(c::disconnect,"eco-cancel").start();
        }
        void fetch(){
            String tag=null;
            try{
                HttpsURLConnection c=(HttpsURLConnection)new URL(API).openConnection();
                connection=c;
                if(cancelled)return;
                c.setUseCaches(false);
                c.setInstanceFollowRedirects(false);
                c.setConnectTimeout(TIMEOUT);
                c.setReadTimeout(TIMEOUT);
                c.setRequestProperty("User-Agent","EcoCore-Android");
                c.setRequestProperty("Accept","application/vnd.github+json");
                if(c.getResponseCode()==200&&!cancelled){
                    JSONObject data=new JSONObject(new String(MainActivity.bytes(c.getInputStream()),StandardCharsets.UTF_8));
                    if(!data.getBoolean("draft")&&!data.getBoolean("prerelease"))
                        tag=ReleaseVersion.stable(data.getString("tag_name"));
                }
            }catch(Exception ignored){
                // A failed automatic attempt consumes today's slot.
            }finally{
                final String result=tag;
                if(!cancelled)ui.post(()->finish(this,result));
                HttpsURLConnection c=connection;connection=null;
                if(c!=null)c.disconnect();
            }
        }
    }
    UpdateCheck(MainActivity host){
        this.host=host;
        prefs=host.getSharedPreferences("updates",0);
    }
    void resume(){
        visible=true;
        if(current!=null&&SystemClock.elapsedRealtime()>=current.deadline)finish(current,null);
        showPending();
        check(false);
    }
    void pause(){visible=false;}
    void destroy(){
        visible=false;
        if(current!=null)current.cancel();
        current=null;
        if(dialog!=null)dialog.dismiss();
    }
    void check(boolean user){
        if(!visible||host.isFinishing()||host.isDestroyed())return;
        String day=LocalDate.now().toString();
        if(!user&&day.equals(prefs.getString("attemptDay","")))return;
        if(current!=null){
            if(user){manual=true;host.toast("正在检查更新…");}
            return;
        }
        prefs.edit().putString("attemptDay",day).apply();
        manual=user;
        if(user)host.toast("正在检查更新…");
        Attempt a=new Attempt();current=a;
        ui.postDelayed(a.expire,TIMEOUT);
        new Thread(a::fetch,"eco-updates").start();
    }
    private void finish(Attempt a,String tag){
        if(a!=current)return;
        current=null;
        ui.removeCallbacks(a.expire);
        if(SystemClock.elapsedRealtime()>=a.deadline||tag==null){
            a.cancel();
            if(visible&&manual)host.toast("检查更新失败或超时，请稍后重试");
            return;
        }
        try{
            String local=host.getPackageManager().getPackageInfo(host.getPackageName(),0).versionName;
            if(ReleaseVersion.newer(tag,local)){
                pending=tag;showPending();
            }else if(visible&&manual)host.toast("已是最新版本");
        }catch(Exception e){if(visible&&manual)host.toast("无法读取当前版本");}
    }
    private void showPending(){
        if(!visible||pending==null||host.isFinishing()||host.isDestroyed())return;
        String tag=pending;pending=null;
        if(dialog!=null&&dialog.isShowing())return;
        dialog=new AlertDialog.Builder(host,host.isNight()?android.R.style.Theme_Material_Dialog_Alert:android.R.style.Theme_Material_Light_Dialog_Alert)
            .setTitle("发现新版本 v"+tag)
            .setMessage("是否前往 EcoCore 的 GitHub 发布页查看更新？")
            .setNegativeButton("取消",null)
            .setPositiveButton("确定",(d,w)->{
                try{host.startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(PAGE)));}
                catch(Exception e){host.toast("未找到可打开链接的应用");}
            }).show();
    }
}
