// EcoCore native health monitor. No alarms, wake locks or continuous shell polling.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <errno.h>
#include <time.h>
#include <dirent.h>
#include <poll.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/inotify.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <stdarg.h>
#define ROOT "/data/adb/ecocore-apk"
#define P "/data/adb/ecocore-power-v1/"
#define MOD "/data/adb/modules/AppOpt"
#define PANEL "/sys/class/drm/card0-DSI-1/dpms"
typedef long long ms;
static ms now(void){struct timespec t;clock_gettime(CLOCK_BOOTTIME,&t);return (ms)t.tv_sec*1000+t.tv_nsec/1000000;}
static volatile sig_atomic_t stop;
static void finish(int sig){(void)sig;stop=1;}
static char boot[64];
static const char *apk;
static int exists(const char *s){return access(s,F_OK)==0;}
static int valid(void){
 return !stop&&!exists("disable")&&exists(apk)&&exists("/data/user/0/io.github.xyzhuang.ecocore")
 &&(!exists(MOD)||exists(MOD "/disable")||exists(MOD "/remove"));
}
static int scan(const char *path,const char *fmt,...){
 FILE *f=fopen(path,"re");if(!f)return 0;
 va_list a;va_start(a,fmt);int r=vfscanf(f,fmt,a);va_end(a);fclose(f);return r;
}
static void note(const char *name,int rc){
 struct stat s;if(!stat("health.log",&s)&&s.st_size>16384)rename("health.log","health.old");
 FILE *f=fopen("health.log","ae");if(f){fprintf(f,"%lld native %s %d\n",(long long)time(NULL),name,rc);fclose(f);}
}
static int screen(void){
 char v[24];return scan(PANEL,"%23s",v)!=1||!strcmp(v,"On");
}
static int unlocked(const char *name){
 int fd=open(name,O_RDONLY|O_CLOEXEC);
 if(fd<0)return errno==ENOENT;
 int free=flock(fd,LOCK_EX|LOCK_NB)==0;close(fd);return free;
}
enum {GUARD,PRESSURE,DISPLAY,DOZE,SUPER,AOD,BRIGHT,OPT,ROLLBACK,TOUCH,THREADSTOP,N};
static const struct Task {const char *name,*lock,*script,*action,*pid;} task[N]={
 {"guard",P "guard.lock","health.power","recover",P "guard.pid"},
 {"pressure",P "pressure.lock","health.power","recover",P "pressure.pid"},
 {"adaptive","adaptive.lock","adaptive.sh","read","adaptive.pid"},
 {"doze","doze.lock","doze.sh","revive","doze.pid"},
 {"super","super.lock","super.sh","revive","super.pid"},
 {"aod","aod.native.lock","aod.sh","resume",NULL},
 {"brightness","brightness.lock","brightness.sh","revive",NULL},
 {"appopt",NULL,"service.sh","",NULL},
 {"rollback",P "control.lock","health.power","recover",NULL},
 {"touch","input.lock","adaptive.sh","recover-input",NULL},
 {"thread-stop","thread.lock","master.sh","recover-thread",NULL}
};
static struct pollfd fds[N+2];
static int pidfdOK=1, retries[N];
static ms attempted[N],nextCheck;
static int pidfd(int pid){
 if(pid<=1||!pidfdOK)return -1;
 int fd=syscall(SYS_pidfd_open,pid,0);
 if(fd<0&&(errno==ENOSYS||errno==EPERM||errno==EINVAL))pidfdOK=0;
 return fd;
}
static int enabled(int i){
 int a=0,b=0,c=0;char tag[64];
 switch(i){
 case TOUCH:return exists("input.txn");
 case THREADSTOP:return exists("thread.pending")&&exists("thread.off");
 case ROLLBACK:return exists(P "rollback203")||exists(P "changing");
 case GUARD:return !exists(P "changing")&&scan(P "applied","%63s %*d %*d %*d %*d %*d %d %d",tag,&a,&b)==3&&!strcmp(tag,boot)&&a>0&&b>0;
 case PRESSURE:return enabled(GUARD)&&scan(P "pressure.cfg","%63s %d",tag,&a)==2&&!strcmp(tag,boot)&&a>0;
 case DISPLAY:return exists("hz.owned")||exists("low.hz")||exists("low.a")||exists("low.b")||exists("low.g")||(scan("adaptive.cfg","%63s %d %d %d",tag,&a,&b,&c)==4&&!strcmp(tag,boot)&&(a||b||c));
 case DOZE:return exists("doze.own")||(scan("doze.cfg","%63s %d",tag,&a)==2&&!strcmp(tag,boot)&&a==2);
 case SUPER:return exists("super.owned")||scan("super.frozen","%d",&a)==1||(scan("super.cfg","%63s %d",tag,&a)==2&&!strcmp(tag,boot)&&a>0);
 case AOD:return exists("aod.enabled")||(scan("aod.applied","%d",&a)==1&&a>0&&a<=3);
 case BRIGHT:return exists("curve.owned")||exists("rgb.owned")||(scan("curve.cfg","%d",&a)==1&&a==1);
 default:return !exists("thread.off")&&!access("AppOpt",X_OK);
 }
}
static void drop(int i){if(fds[i].fd>=0)close(fds[i].fd);fds[i].fd=-1;}
static void sooner(ms at){if(at<nextCheck)nextCheck=at;}
static void recover(int i){
 ms t=now();
 if(t-attempted[i]>=300000)retries[i]=0;
 if(retries[i]>=3|| (retries[i]&&t-attempted[i]<5000)){
  sooner(attempted[i]+(retries[i]>=3?300000:5000));return;
 }
 if(!valid()||!enabled(i)||(task[i].lock&&!unlocked(task[i].lock)))return;
 retries[i]++;attempted[i]=t;
 pid_t p=fork();
 if(p==0){execl("/system/bin/sh","sh",task[i].script,task[i].action,(char*)0);_exit(127);}
 int rc=-1;if(p>0)while(waitpid(p,&rc,0)<0&&errno==EINTR){}
 note(task[i].name,rc==0?0:-1);
 sooner(now()+1500);
}
// Discover workers without pid files only on startup or after a loss.
static int discover(int needAod,int needBright){
 int opt=fds[OPT].fd>=0;
 if(opt&&!needAod&&!needBright)return 1;
 DIR *d=opendir("/proc");if(!d)return 1;
 struct dirent *e;
 while((e=readdir(d))){
  int pid=atoi(e->d_name);if(pid<=1)continue;
  char path[64],name[48];
  snprintf(path,sizeof path,"/proc/%d/comm",pid);
  if(scan(path,"%47s",name)!=1)continue;
  int i=!strcmp(name,"AppOpt")?OPT:needAod&&!strcmp(name,"eco-aod")?AOD:needBright&&!strcmp(name,"main")?BRIGHT:-1;
  if(i<0||fds[i].fd>=0)continue;
  char cmd[200]={0};snprintf(path,sizeof path,"/proc/%d/cmdline",pid);
  int fd=open(path,O_RDONLY|O_CLOEXEC);if(fd<0)continue;
  ssize_t n=read(fd,cmd,sizeof(cmd)-1);close(fd);if(n<=0)continue;
  if(i==OPT){
   snprintf(path,sizeof path,"/proc/%d/exe",pid);
   char exe[256]={0};if(readlink(path,exe,sizeof exe-1)<0||strcmp(exe,ROOT "/AppOpt"))continue;
   opt=1;
  }else if(i==AOD?strcmp(cmd,ROOT "/eco-monitor"):strncmp(cmd,"eco-brightness",14))continue;
  fds[i].fd=pidfd(pid);
  if(opt&&(!needAod||fds[AOD].fd>=0)&&(!needBright||fds[BRIGHT].fd>=0))break;
 }
 closedir(d);return opt;
}
static void check(void){
 int want[N];
 for(int i=0;i<N;i++){
  want[i]=enabled(i);
  if(!want[i]){drop(i);continue;}
  if(task[i].pid&&fds[i].fd<0){
   int p;if(scan(task[i].pid,"%d",&p)==1)fds[i].fd=pidfd(p);
  }
 }
 int opt=discover(pidfdOK&&want[AOD]&&fds[AOD].fd<0,pidfdOK&&want[BRIGHT]&&fds[BRIGHT].fd<0);
 for(int i=0;i<N&&valid();i++){
  if(!want[i])continue;
  if(i==ROLLBACK&&!unlocked(task[i].lock)){sooner(now()+5000);continue;}
  if(i==OPT?!opt:unlocked(task[i].lock)){
   drop(i);
   if(i==PRESSURE&&(exists(P "guard.pause")||unlocked(task[GUARD].lock)))continue;
   recover(i);
  }
 }
}
static int events(void){
 _Alignas(struct inotify_event) char buf[8192];int flags=0;
 ssize_t n;
 while((n=read(fds[N].fd,buf,sizeof buf))>0){
  for(ssize_t pos=0;pos<n;){
   struct inotify_event *ev=(void*)(buf+pos);pos+=sizeof(*ev)+ev->len;
   if(!ev->len){flags|=2;continue;}
   const char *s=ev->name;
   if(!strcmp(s,"phase")||!strcmp(s,"curve.status"))flags|=1;
   else if(!strcmp(s,"input.txn")||!strcmp(s,"thread.pending")||!strcmp(s,"rollback203")||!strcmp(s,"changing")||!strcmp(s,"thread.off")||!strcmp(s,"disable")||!strcmp(s,"applied")||!strcmp(s,"guard.pause")||
    !strcmp(s,"aod.enabled")||strstr(s,".cfg"))flags|=2;
  }
 }
 return flags;
}
int main(void){
 if(getuid()!=0||chdir(ROOT)||!(apk=getenv("apk"))||!valid())return 1;
 umask(077);
 int lock=open("health.lock",O_CREAT|O_RDWR|O_CLOEXEC,0600);
 if(lock<0||flock(lock,LOCK_EX|LOCK_NB))return 2;
 if(scan("/proc/sys/kernel/random/boot_id","%63s",boot)!=1)return 3;
 signal(SIGTERM,finish);signal(SIGINT,finish);signal(SIGHUP,SIG_IGN);
 for(int i=0;i<N+2;i++)fds[i]=(struct pollfd){-1,POLLIN,0};
 fds[N].fd=inotify_init1(IN_NONBLOCK|IN_CLOEXEC);
 unsigned mask=IN_MOVED_TO|IN_CLOSE_WRITE|IN_DELETE|IN_CREATE;
 inotify_add_watch(fds[N].fd,".",mask);inotify_add_watch(fds[N].fd,P,mask);
 inotify_add_watch(fds[N].fd,apk,IN_DELETE_SELF|IN_MOVE_SELF|IN_ATTRIB);
 fds[N+1]=(struct pollfd){open(PANEL,O_RDONLY|O_CLOEXEC),POLLPRI,0};
 char buf[48];if(fds[N+1].fd>=0)read(fds[N+1].fd,buf,sizeof buf);
 FILE *f=fopen("health.pid","we");if(f){fprintf(f,"%d\n",getpid());fclose(f);}
 note("start",getpid());
 int on=screen(),lastCount=-1;ms lastPanel=-1000;
 while(valid()){
  ms t=now();
  if(t>=nextCheck){
   on=screen();nextCheck=t+(on?60000:300000);check();
   int count=0;for(int i=0;i<N;i++)count+=fds[i].fd>=0;
   if(lastCount!=count){note("pidfds",count);lastCount=count;}
  }
  ms delay=nextCheck-now();
  int r=poll(fds,N+2,delay>0?(int)delay:0);
  if(r<0){if(errno==EINTR)continue;break;}
  if(!r)continue;
  t=now();
  for(int i=0;i<N;i++)if(fds[i].revents){drop(i);sooner(t+900);}
  int flags=0;
  if(fds[N].revents&POLLIN)flags=events();
  if(fds[N].revents&(POLLERR|POLLHUP|POLLNVAL))drop(N);
  if(fds[N+1].revents){
   if(t-lastPanel<100||pread(fds[N+1].fd,buf,sizeof buf,0)<=0)drop(N+1);
   lastPanel=t;flags|=1;
  }
  if(flags&1){
   int active=screen();
   if(active!=on){on=active;if(on)sooner(t+150);else if(nextCheck>t+2000)nextCheck=t+300000;}
  }
  if(flags&2)sooner(t+1600);
 }
 unlink("health.pid");note("stop",getpid());return 0;
}
