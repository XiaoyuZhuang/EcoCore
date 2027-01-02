#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <string.h>
#include <errno.h>
#include <stdarg.h>
#include <dirent.h>
#include <signal.h>
#include <fcntl.h>
#include <time.h>
#include <poll.h>
#include <sys/stat.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <sys/inotify.h>
#include <sys/timerfd.h>
#include <linux/input.h>
#include <sys/ioctl.h>

#define ROOT "/data/adb/ecocore-apk"
#define APP "/data/user/0/io.github.xyzhuang.ecocore"
#define POWER "/data/adb/ecocore-power-v1/"
#define CPU "/sys/devices/system/cpu/cpufreq/policy"
#define GPU "/sys/class/kgsl/kgsl-3d0/max_pwrlevel"
typedef long long ms;
static volatile sig_atomic_t stopped;
static char boot[64];
static int changes=-1,timer=-1;
static void stop(int s){(void)s; stopped=1;}
static ms now(void){
    struct timespec t;
    clock_gettime(CLOCK_BOOTTIME,&t);
    return (ms)t.tv_sec*1000+t.tv_nsec/1000000;
}
static ms earlier(ms a,ms b){return a<b?a:b;}
static int exists(const char *p){return access(p,F_OK)==0;}
static int scan(const char *p,const char *fmt,...){
    FILE *f=fopen(p,"re"); if(!f)return 0;
    va_list ap;va_start(ap,fmt);int n=vfscanf(f,fmt,ap);va_end(ap);fclose(f);return n;
}
static int number(const char *p){
    int n;return scan(p,"%d",&n)==1?n:-1;
}
static int save(const char *p,const char *fmt,...){
    char tmp[160];snprintf(tmp,sizeof(tmp),"%s.native",p);
    FILE *f=fopen(tmp,"we");if(!f)return -1;
    va_list ap;va_start(ap,fmt);int n=vfprintf(f,fmt,ap);va_end(ap);
    if(fclose(f)||n<0||rename(tmp,p)){unlink(tmp);return -1;}
    return 0;
}
static int run(const char *script,const char *action,int arg){
    char num[32];snprintf(num,sizeof(num),"%d",arg);
    pid_t pid=fork();if(pid<0)return -1;
    if(pid==0){
        execl("/system/bin/sh","sh",script,action,num,(char*)0);_exit(127);
    }
    int r;while(waitpid(pid,&r,0)<0)if(errno!=EINTR)return -1;
    return r==0?0:-1;
}
// Read only filtered Android events. No touch positions or log contents are retained.
typedef struct {pid_t pid;int fd,control;char line[512];size_t len;} Feed;
static Feed screen={.fd=-1},uids={.fd=-1};
static void closeFeed(Feed *s){
    if(s->pid>0){
        close(s->control);close(s->fd);
        kill(s->pid,SIGTERM);while(waitpid(s->pid,NULL,0)<0&&errno==EINTR){}
    }
    *s=(Feed){.fd=-1};
}
static int startFeed(Feed *s){
    int out[2],in[2];
    if(pipe2(out,O_CLOEXEC))return -1;
    if(pipe2(in,O_CLOEXEC)){close(out[0]);close(out[1]);return -1;}
    pid_t parent=getpid(),p=fork();
    if(p==0){
        prctl(PR_SET_PDEATHSIG,SIGTERM);if(getppid()!=parent)_exit(1);
        dup2(out[1],1);dup2(in[0],0);
        if(s==&uids)execl("/system/bin/cmd","cmd","activity","watch-uids",(char*)0);
        else execl("/system/bin/logcat","logcat","-b","events","-T","1","-v","raw","-s","power_screen_state:I",(char*)0);
        _exit(127);
    }
    close(out[1]);close(in[0]);
    if(p<0){close(out[0]);close(in[1]);return -1;}
    *s=(Feed){.pid=p,.fd=out[0],.control=in[1]};
    fcntl(s->fd,F_SETFL,O_NONBLOCK);return 0;
}
static int lines(Feed *s,void (*handle)(char *)){
    char buf[4096];ssize_t n=read(s->fd,buf,sizeof(buf));
    if(n<0&&(errno==EINTR||errno==EAGAIN))return 0;
    if(n<=0)return -1;
    for(int i=0;i<n;i++){
        if(buf[i]=='\n'){s->line[s->len]=0;handle(s->line);s->len=0;}
        else if(s->len<sizeof(s->line)-1)s->line[s->len++]=buf[i];
    }
    return 0;
}
static ms checkScreen;
static int on=-1;
static void screenEvent(char *line){
    if(strchr(line,'['))checkScreen=now()+80;
}
static int screenOn(void){
    if(now()>=checkScreen){
        char value[16]={0};
        FILE *f=popen("/system/bin/cmd deviceidle get screen","r");
        if(f){if(fscanf(f,"%15s",value)!=1)value[0]=0;pclose(f);}
        on=!strcmp(value,"true")?1:!strcmp(value,"false")?0:-1;
        checkScreen=now()+(screen.fd<0||on<0?2000:20000);
    }
    return on;
}
// BOOTTIME includes suspend but cannot wake the phone.
static int waitEvent(int fd,ms deadline,const char *prefix){
    struct itimerspec t={0};
    if(deadline<=now())deadline=now()+1;
    t.it_value.tv_sec=deadline/1000;t.it_value.tv_nsec=deadline%1000*1000000;
    if(timerfd_settime(timer,TFD_TIMER_ABSTIME,&t,NULL))return -1;
    struct pollfd f[]={{timer,POLLIN,0},{changes,POLLIN,0},{screen.fd,POLLIN,0},{fd,POLLIN,0}};
    int r=poll(f,4,-1),flags=0;
    if(r<0)return errno==EINTR?0:-1;
    if(f[1].revents){
        _Alignas(struct inotify_event) char b[8192];ssize_t n=read(changes,b,sizeof(b));
        for(ssize_t i=0;i<n;){
            struct inotify_event *e=(void*)(b+i);
            if((e->mask&IN_Q_OVERFLOW)||(e->len&&(!strcmp(e->name,"disable")||
                !strcmp(e->name,prefix)||!strcmp(e->name,"adaptive.cfg")||
                !strcmp(e->name,"display.cfg")||!strcmp(e->name,"tuning")||
                !strcmp(e->name,"super.cfg")||!strcmp(e->name,"super.method")||
                !strcmp(e->name,"aod.enabled")||!strcmp(e->name,"applied")||
                !strcmp(e->name,"changing"))))flags|=1;
            i+=sizeof(*e)+e->len;
        }
    }
    if(f[2].revents&&lines(&screen,screenEvent)){closeFeed(&screen);checkScreen=0;}
    if(f[3].revents&(POLLERR|POLLHUP|POLLNVAL))return -1;
    if(f[3].revents&POLLIN)flags|=2;
    return flags;
}
static int touchDevice(void){
    char p[128],name[80];
    for(int i=0;i<128;i++){
        snprintf(p,sizeof(p),"/sys/class/input/event%d/device/name",i);
        if(scan(p,"%79s",name)!=1||strcmp(name,"input_mt_wrapper"))continue;
        snprintf(p,sizeof(p),"/dev/input/event%d",i);
        return open(p,O_RDONLY|O_NONBLOCK|O_CLOEXEC);
    }
    return -1;
}
static int pressed(int fd){
    unsigned char bits[KEY_MAX/8+1]={0};
    return ioctl(fd,EVIOCGKEY(sizeof(bits)),bits)>=0&&(bits[BTN_TOUCH/8]&(1<<(BTN_TOUCH%8)));
}
static int drift(void){
    int a,b;
    int ca,cb;
    if(scan("adaptive.cfg","%*s %*d %d %d",&ca,&cb)==2&&ca){
        int ta=1324800,tb=1497600;
        scan("tuning","%*s %d %d",&ta,&tb);
        if(number(CPU "0/scaling_max_freq")>ta||number(CPU "6/scaling_max_freq")>tb)return 1;
    }
    if(scan("low.a","%*s %d",&a)==1&&number(CPU "0/scaling_max_freq")>a)return 1;
    if(scan("low.b","%*s %d",&b)==1&&number(CPU "6/scaling_max_freq")>b)return 1;
    if(exists("low.g")){
        int slot;
        if(scan("low.g","%*s %d",&slot)==1 && slot>=0 && slot<64 && number(GPU)<slot)return 1;
    }
    return 0;
}
static int validHz(int hz){return hz==60||hz==90||hz==120||hz==185;}
static int display(void){
    int fd=-1,held=0,dirty=1,prev=-1,applied=-1,state=-1,rr=0,cpu=0,gpu=0,hi=0,lo=60;
    ms released=now(),delay=200,check=0,hzRetry=0,capRetry=0;
    startFeed(&screen);
    inotify_add_watch(changes,POWER,IN_MOVED_TO|IN_DELETE|IN_CLOSE_WRITE);
    while(!stopped){
        ms t=now();
        if(dirty||t>=check){
            char id[64];double d;
            if(!exists(APP)||exists("disable")||scan("adaptive.cfg","%63s%d%d%d",id,&rr,&cpu,&gpu)!=4||
               strcmp(id,boot)||!(rr||cpu||gpu))break;
            if(scan("display.cfg","%lf%d%d",&d,&hi,&lo)!=3||!(d>=.05&&d<=300)||
               !validHz(lo)||(hi&&!validHz(hi))){
                if(rr)save("display.warning","刷新率配置无效，已暂停接管\n");
                rr=0;hi=0;lo=60;d=.2;
            }else if(!rr){
                unlink("display.warning");
            }
            delay=(ms)(d*1000+.5);
            if(dirty&&applied)applied=-1;   /* re-pin after a config change */
        }
        int active=screenOn(),off=active==0;
        /* A failed CPU/GPU restore must never strand a display override. */
        if(dirty||prev!=off){capRetry=0;hzRetry=0;}
        if((rr!=1||off)&&applied!=0&&t>=hzRetry){
            if(run("adaptive.sh","native-hz",0)){
                save("hz.warning","刷新率释放未确认，将重试\n");hzRetry=t+15000;
            }else {applied=0;hzRetry=0;unlink("hz.warning");}
        }
        if(prev!=off||dirty||(capRetry?t>=capRetry:(off&&t>=check&&drift()))){
            capRetry=run("adaptive.sh","native-caps",off)?now()+30000:0;
            if(prev!=off)check=0;
            prev=off;
        }
        dirty=0;
        /* Periodic drift check, only while a rate is actually pinned: with
           target 0 the vendor's own adaptive behaviour must stay untouched. */
        int recheck=t>=check;
        if(recheck)check=t+(off?1500:15000);
        if(rr!=1||off||t<hzRetry){
            if(fd>=0){close(fd);fd=-1;}held=0;
        }else if(fd<0){
            fd=touchDevice();
            if(fd<0){
                save("display.warning","触摸设备不可用，已暂停刷新率接管\n");
                hzRetry=t+30000;
                if(run("adaptive.sh","native-hz",0))save("hz.warning","刷新率释放未确认，将重试\n");
                applied=-1;
            }else {held=pressed(fd);released=now();hzRetry=0;applied=-1;}
        }
        int idle=fd>=0&&!held&&now()>=released+delay;
        int target=fd<0?0:idle?lo:hi;
        if(recheck&&target)applied=-1;   /* vendor may have pushed the mode back */
        if(target!=applied&&t>=hzRetry){
            if(run("adaptive.sh","native-hz",target)){
                save("display.warning","刷新率未通过校验，已暂停接管\n");
                if(run("adaptive.sh","native-hz",0))save("hz.warning","刷新率释放未确认，将重试\n");
                applied=-1;hzRetry=t+30000;
                if(fd>=0){close(fd);fd=-1;}held=0;
            }else {
                applied=target;hzRetry=0;
                if(rr&&!off)unlink("display.warning");
                if(!target)unlink("hz.warning");
            }
        }
        int next=off?2:idle?1:0;
        if(state!=next){save("phase","%s\n",off?"off":idle?"idle":"active");state=next;}
        ms wake=earlier(check,checkScreen);
        if(capRetry)wake=earlier(wake,capRetry);
        if(hzRetry>t)wake=earlier(wake,hzRetry);
        if(fd>=0&&!idle&&!held)wake=earlier(wake,released+delay);
        int ev=waitEvent(fd,wake,"adaptive.cfg");
        if(ev<0)return 1;
        dirty=ev&1;
        if(ev&2){
            struct input_event data[64];ssize_t n=read(fd,data,sizeof(data));
            if(n<=0){if(n<0&&(errno==EAGAIN||errno==EINTR))continue;return 1;}
            for(size_t i=0;i<(size_t)n/sizeof(*data);i++){
                if(data[i].type==EV_KEY&&data[i].code==BTN_TOUCH)held=data[i].value!=0;
                else if(data[i].type==EV_SYN&&data[i].code==SYN_DROPPED)held=pressed(fd);
                else continue;
                if(!held)released=now();
            }
        }
    }
    if(fd>=0)close(fd);
    return 0;
}

// Only unique, non-system application UIDs on user 0 enter this table.
#define MAXUID 20000
static unsigned char candidate[MAXUID],cached[MAXUID],owned[MAXUID],skip[MAXUID],pending[MAXUID];
static int valid(int u){return u>=10000&&u<MAXUID;}
static ms nextScan,refreshAt,deadline;
static int hold,watchReady,failed,ownedCount;
static int isCached(const char *s){
    return !strcmp(s,"CAC")||!strcmp(s,"CACC")||!strcmp(s,"CRE")||!strcmp(s,"CEM");
}
static void status(void){
    save("super.status","%s %lld %d\n",hold?"hold":"open",deadline/1000,ownedCount);
}
static int journal(void){
    int u,p;unsigned long long stamp;
    memset(owned,0,sizeof(owned));ownedCount=0;
    FILE *f=fopen("super.frozen","re");
    if(!f)return errno==ENOENT?0:-1;
    while(fscanf(f,"%d%d%llu",&u,&p,&stamp)==3){
        if(!valid(u)||p<=1){fclose(f);return -1;}
        owned[u]=1;ownedCount++;
    }
    int ok=feof(f);fclose(f);return ok?0:-1;
}
static int release(int u){
    if(u&&!owned[u])return 0;
    if(run("super.sh","native-thaw",u)||journal())return -1;
    if(u)status();
    return 0;
}
static void uidLine(char *s){
    int u;char op[32],st[32];
    if(strstr(s,"Watching uid states")){watchReady=1;return;}
    int n=sscanf(s,"%d%31s%31s",&u,op,st);
    if(n<2||!valid(u)||!candidate[u])return;
    if(strcmp(op,"procstate")&&strcmp(op,"active")&&strcmp(op,"gone"))return;
    cached[u]=!strcmp(op,"procstate")&&n==3&&isCached(st);
    if(!hold)return;
    if(!cached[u]){if(release(u))failed=1;}
    else nextScan=earlier(nextScan,now()+1000);
}
static int indexApps(void){
    if(run("super.sh","native-index",0))return -1;
    memset(candidate,0,sizeof(candidate));memset(cached,0,sizeof(cached));
    FILE *f=fopen("super.uids","re");if(!f)return -1;
    int u;char st[32];
    while(fscanf(f,"%d",&u)==1)if(valid(u))candidate[u]=1;
    fclose(f);f=fopen("super.states","re");if(!f)return -1;
    while(fscanf(f,"%d%31s",&u,st)==2)if(valid(u))cached[u]=isCached(st);
    fclose(f);refreshAt=now()+60000;return 0;
}
// Non-invasive prefilter. Final checks (PID start time, UID, AMS state,
// whitelist, audio and location) still run immediately before the operation.
static int runnable(int u){
    char path[144];snprintf(path,sizeof(path),"/sys/fs/cgroup/apps/uid_%d",u);
    DIR *d=opendir(path);if(!d)return 0;
    struct dirent *e;int found=0,p;
    while((e=readdir(d))){
        if(sscanf(e->d_name,"pid_%d",&p)!=1||p<=1)continue;
        snprintf(path,sizeof(path),"/sys/fs/cgroup/apps/uid_%d/pid_%d/cgroup.freeze",u,p);
        if(number(path)==0){
            snprintf(path,sizeof(path),"/proc/%d",p);
            struct stat st;if(!stat(path,&st)&&st.st_uid==(uid_t)u){found=1;break;}
        }
    }
    closedir(d);return found;
}
static int checkExemptions(void){
    memset(skip,0,sizeof(skip));
    const char *commands[]={"/system/bin/cmd deviceidle whitelist",
        "/system/bin/dumpsys -t 3 audio","/system/bin/dumpsys -t 3 location"};
    const char *marker[]={"system,","players:","Location Providers:"};
    for(int i=0;i<3;i++){
        FILE *f=popen(commands[i],"r");if(!f)return -1;
        char *s=NULL;size_t size=0;int ok=0,u;
        while(getline(&s,&size,f)>0){
            if(strstr(s,marker[i]))ok=1;
            char *a;
            if(!i){
                a=strrchr(s,',');if(a&&valid(u=atoi(a+1)))skip[u]=1;
            }else if(i==1){
                if(strstr(s,"AudioPlaybackConfiguration")&&strstr(s,"state:started")&&
                   (a=strstr(s,"u/pid:"))&&valid(u=atoi(a+6)))skip[u]=1;
            }else if(strstr(s," Request[")){
                int consumed=0;
                if(sscanf(s," %d/%n",&u,&consumed)==1&&consumed&&valid(u))skip[u]=1;
                if((a=strstr(s,"WorkSource{"))&&valid(u=atoi(a+11)))skip[u]=1;
            }
        }
        free(s);int err=ferror(f);
        if(pclose(f)||!ok||err)return -1;
    }
    return 0;
}
static int reconcile(void){
    if(now()>=refreshAt&&indexApps())return -1;
    int any=0;
    memset(pending,0,sizeof(pending));
    for(int u=10000;u<MAXUID;u++){
        if(candidate[u]&&cached[u]&&runnable(u))any=pending[u]=1;
    }
    if(!any&&!ownedCount)return 0;
    if(checkExemptions())return -1;
    FILE *f=NULL;
    for(int u=10000;u<MAXUID;u++){
        if(owned[u]&&(!candidate[u]||!cached[u]||skip[u])){
            if(release(u)){if(f)fclose(f);return -1;}
        }
        if(pending[u]&&!skip[u]){
            if(!f){f=fopen("super.pending","we");if(!f)return -1;}
            fprintf(f,"%d\n",u);
        }
    }
    if(f){
        if(fclose(f))return -1;
        if(!stopped&&now()<deadline&&!exists("super.reload")&&run("super.sh","native-freeze",(int)(deadline/1000)))return -1;
        if(journal())return -1;
    }
    status();return 0;
}
static int freezeLoop(void){
    char tag[64],period[16],key[128],last[128]="",saved[128];
    int scope,span,side=0;
    if(startFeed(&uids))return 76;
    ms waitUntil=now()+4000;
    while(!watchReady){
        if(stopped)return 0;
        if(now()>=waitUntil)return 76;
        int ev=waitEvent(uids.fd,waitUntil,"super.reload");
        if(ev<0||((ev&2)&&lines(&uids,uidLine)))return 76;
    }
    if(journal()||release(0))return 76;
    int first=1,dirty=1;ms verify=0;
    while(!stopped&&!failed){
        ms t=now();
        if(dirty||t>=verify){
            if(exists("disable")||!exists(APP))break;
            if(scan("super.cfg","%63s%d%15s%d",tag,&scope,period,&span)!=4||strcmp(tag,boot)||!scope)break;
            if(number("super.method")!=1)return 42;
            if(scope<1||scope>3)return 76;
            snprintf(key,sizeof(key),"%s/%d/%s/%d/1",boot,scope,period,span);
            if(scope!=3&&screen.fd<0)startFeed(&screen);
            if(scope==3&&screen.fd>=0)closeFeed(&screen);
            verify=t+5000;dirty=0;
        }
        char *tail;long cycle=strtol(period,&tail,10);
        if(!*tail)cycle*=60;else if(strcmp(tail,"s"))return 76;
        if(cycle<10||cycle>86400||span<1||span>=cycle)return 76;
        int active=scope==3?1:screenOn();
        int enabled=active>=0&&(scope&(active?1:2));
        int reload=unlink("super.reload")==0;
        if(reload||strcmp(last,key)||side!=enabled){
            if(ownedCount&&release(0))return 76;
            strcpy(last,key);side=enabled;deadline=0;hold=0;refreshAt=0;
            if(!enabled)save("super.status","sleep 0 0\n");
            ms until,openEnd;
            if(first&&!reload&&enabled&&scope==3&&
               scan("super.deadline","%127s%lld%lld",saved,&until,&openEnd)==3&&!strcmp(saved,key)&&
               openEnd*1000>t&&openEnd-until==span&&openEnd*1000-t<=cycle*1000){
                hold=until*1000>t;deadline=(hold?until:openEnd)*1000;nextScan=0;status();
            }
            first=0;
        }
        if(enabled&&now()>=deadline){
            if(hold&&release(0))return 76;
            hold=!hold;
            deadline=(now()/1000+(hold?cycle-span:span))*1000;
            ms limit=deadline/1000-(hold?0:span);
            if(save("super.deadline","%s %lld %lld\n",key,limit,limit+span))return 76;
            nextScan=0;refreshAt=0;status();
        }
        if(hold&&now()>=nextScan){
            if(reconcile())return 76;
            nextScan=now()+5000;
        }
        ms wake=verify;
        if(scope!=3)wake=earlier(wake,checkScreen);
        if(enabled)wake=earlier(wake,deadline);
        if(hold)wake=earlier(wake,nextScan);
        int ev=waitEvent(uids.fd,wake,"super.reload");
        if(ev<0||((ev&2)&&lines(&uids,uidLine)))return 76;
        dirty=ev&1;
    }
    return failed?76:0;
}

// Seconds until the next boundary of aod.conf's daily window, or -1 when the
// file is missing or invalid. Local civil time comes from /system/bin/date.
static int aodnext(void){
    FILE *f=fopen("aod.conf","r");
    if(!f)return -1;
    char a[16]={0},b[16]={0};int mask=0,n=fscanf(f,"%15s %15s %d",a,b,&mask);
    fclose(f);
    int sh=0,sm=0,eh=0,em=0;
    if(n!=3||mask<1||mask>3||b[0]==0||sscanf(a,"%d:%d",&sh,&sm)!=2||sscanf(b,"%d:%d",&eh,&em)!=2)return -1;
    if(sh<0||sh>23||sm<0||sm>59||eh<0||eh>23||em<0||em>59)return -1;
    int s=sh*60+sm,e=eh*60+em;if(s==e)return -1;
    int h=0,m=0,sec=0;
    f=popen("/system/bin/date '+%H %M %S'","r");
    if(!f)return -1;
    if(fscanf(f,"%d%d%d",&h,&m,&sec)!=3){pclose(f);return -1;}
    pclose(f);
    int now=h*3600+m*60+sec,best=86400*2;
    int cand[2]={s*60,e*60};
    for(int i=0;i<2;i++){
        int diff=cand[i]-now;
        if(diff<=0)diff+=86400;
        if(diff<best)best=diff;
    }
    return best;
}

// Sample local civil time using Android's timezone rules. The realtime
// timer expires across suspend but never programs a wakeup alarm.
static int aod(void){
    int fd=timerfd_create(CLOCK_REALTIME,TFD_CLOEXEC);
    if(fd<0)return 1;
    while(!stopped&&exists("aod.enabled")&&!exists("disable")&&exists(APP)){
        int rc=run("aod.sh","native-tick",0);
        int seconds=rc?-1:aodnext();
        if(seconds<0)seconds=60;
        if(seconds<2)seconds=2;
        if(seconds>1800)seconds=1800;
        struct itimerspec spec={0};spec.it_value.tv_sec=time(NULL)+seconds;
        if(timerfd_settime(fd,TFD_TIMER_ABSTIME|TFD_TIMER_CANCEL_ON_SET,&spec,NULL))return 1;
        struct pollfd p[]={{fd,POLLIN,0},{changes,POLLIN,0}};
        for(;;){
            if(stopped||!exists("aod.enabled")||exists("disable"))return 0;
            if(poll(p,2,-1)<0){if(errno==EINTR)continue;return 1;}
            if(p[0].revents)break;
            if(p[1].revents){
                char buf[8192];ssize_t n=read(changes,buf,sizeof(buf));
                if(n<0&&errno!=EAGAIN)return 1;
                /* Config or state changed: re-tick and recompute the next boundary. */
                break;
            }
        }
    }
    return 0;
}

int main(int argc,char **argv){
    umask(077);
    if(argc!=2||getuid()!=0||chdir(ROOT)||scan("/proc/sys/kernel/random/boot_id","%63s",boot)!=1)return 1;
    if(!strcmp(argv[1],"version")){puts("eco-monitor-203");return 0;}
    setenv("PATH","/system/bin:/system/xbin",1);
    signal(SIGPIPE,SIG_IGN);signal(SIGTERM,stop);signal(SIGINT,stop);
    timer=timerfd_create(CLOCK_BOOTTIME,TFD_CLOEXEC);
    changes=inotify_init1(IN_NONBLOCK|IN_CLOEXEC);
    if(timer<0||changes<0||inotify_add_watch(changes,".",IN_MOVED_TO|IN_DELETE|IN_CLOSE_WRITE|IN_CREATE)<0)return 76;
    int result=1;
    if(!strcmp(argv[1],"aod")){prctl(PR_SET_NAME,"eco-aod");return aod();}
    if(!strcmp(argv[1],"display")){
        prctl(PR_SET_NAME,"eco-display");
        save("display.native","%d\n",getpid());
        result=display();unlink("display.native");
    }else if(!strcmp(argv[1],"freeze")){
        prctl(PR_SET_NAME,"eco-freeze");
        save("super.pid","%d\n",getpid());
        save("super.v122","native\n");
        result=freezeLoop();
        closeFeed(&uids);
        if(run("super.sh","native-thaw",0))result=76;
        unlink("super.pid");unlink("super.pending");
    }
    closeFeed(&screen);return result;
}

