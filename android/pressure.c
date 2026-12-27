// EcoCore: policy0 only. No governor changes, boost requests or wakeup alarms.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/file.h>
#include <sys/prctl.h>
#include <time.h>
#include "pressure_policy.h"
#define CPU "/sys/devices/system/cpu/cpufreq/policy0/"
#define PANEL "/sys/class/drm/card0-DSI-1/dpms"
#define OWN "/data/adb/ecocore-apk/"
static volatile sig_atomic_t stop;
static void finish(int sig){ (void)sig; stop=1; }
static int readstr(const char *path,char *s,int len){
    int fd=open(path,O_RDONLY);
    if(fd<0)return -1;
    int n=read(fd,s,len-1);
    close(fd);
    if(n<=0)return -1;
    s[n]=0;
    return 0;
}
static int number(const char *path){
    char s[48];
    return readstr(path,s,sizeof s)?-1:atoi(s);
}
static int ceiling(int value){
    if(!access("guard.pause",F_OK))return 0;
    int fd=open(CPU "scaling_max_freq",O_WRONLY);
    if(fd<0)return -1;
    char s[32];
    int n=snprintf(s,sizeof s,"%d\n",value);
    int ok=write(fd,s,n)==n;
    close(fd);
    return ok?0:-1;
}
typedef struct {unsigned long long total,idle;} Sample;
static int load(Sample *old){
    char s[2048],*p=s;
    if(readstr("/proc/stat",s,sizeof s))return -1;
    int peak=0,sum=0,valid=1;
    for(int i=0;i<6;i++){
        p=strchr(p,'\n');
        if(!p||strncmp(++p,"cpu",3)||p[3]!='0'+i||p[4]!=' ')return -1;
        p+=5;
        Sample now={0};
        for(int j=0;j<8;j++){
            char *end;
            unsigned long long v=strtoull(p,&end,10);
            if(end==p)return -1;
            now.total+=v;
            if(j==3||j==4)now.idle+=v;
            p=end;
        }
        unsigned long long dt=now.total-old[i].total,di=now.idle-old[i].idle;
        if(!old[i].total||!dt||di>dt)valid=0;
        else{
            int busy=(int)((dt-di)*100/dt);
            if(busy>peak)peak=busy;
            sum+=busy;
        }
        old[i]=now;
    }
    // Account for a busy single thread without treating every burst as saturation.
    return valid?(peak*3+sum/6)/4:-2;
}
static int64_t ms(void){
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC,&t);
    return (int64_t)t.tv_sec*1000+t.tv_nsec/1000000;
}
int main(int argc,char **argv){
    if(argc!=6||chdir("/data/adb/ecocore-power-v1"))return 1;
    int max=atoi(argv[1]),mode=atoi(argv[2]),floor=atoi(argv[3]),delay=atoi(argv[4]),adapt=atoi(argv[5]);
    if(mode<1||mode>3||floor<883200||floor>max||delay<200||delay>60000)return 2;
    int lock=open("pressure.lock",O_CREAT|O_RDWR,0600);
    if(lock<0||flock(lock,LOCK_EX|LOCK_NB))return 3;
    char s[1024];
    if(readstr(CPU "scaling_available_frequencies",s,sizeof s))return 4;
    int table[64],n=0;
    for(char *p=strtok(s," \t\n");p&&n<64;p=strtok(NULL," \t\n")){
        int f=atoi(p);
        if(f>=floor&&f<=max&&(!n||f>table[n-1]))table[n++]=f;
    }
    if(!n||table[0]!=floor||table[n-1]!=max||readstr(PANEL,s,sizeof s))return 5;
    signal(SIGTERM,finish); signal(SIGINT,finish); signal(SIGHUP,SIG_IGN);
    FILE *pid=fopen("pressure.pid","w");
    if(!pid)return 6;
    fprintf(pid,"%d\n",getpid()); fclose(pid);
    Sample prev[6]={0};
    int last=0,smoothed=-1,errors=0,shown=-1,shownMargin=-1;
    Learning learning={0};
    int64_t since=0;
    while(!stop){
        if(access("/data/user/0/io.github.xyzhuang.ecocore",F_OK)==-1||
           !access(OWN "disable",F_OK)||!access("changing",F_OK))break;
        if(!access("guard.pause",F_OK)){
            last=0;smoothed=-1;since=0;memset(prev,0,sizeof prev);
            prctl(PR_SET_NAME,"eco:paused");sleep(2);continue;
        }
        if(readstr(PANEL,s,sizeof s))break;
        if(strncmp(s,"On",2)||!access(OWN "low.a",F_OK)){
            if(last&&access(OWN "low.a",F_OK)&&number(CPU "scaling_max_freq")==last&&ceiling(max))break;
            last=0;smoothed=-1;since=0;
            learning=(Learning){0};shown=-1;
            memset(prev,0,sizeof prev);
            prctl(PR_SET_NAME,"eco:off");
            sleep(1);continue;
        }
        int v=load(prev);
        if(v<0){
            if(v==-1||++errors>4)break;
            usleep(200000);continue;
        }
        errors=0;
        smoothed=smoothed<0?v:(smoothed*2+v+1)/3;
        int cur=number(CPU "scaling_max_freq");
        if(cur<=0)break;
        int64_t now=ms();
        int margin=0;
        if(adapt){
            int khz=needsClock(v,cur,max,now,&learning)?number(CPU "scaling_cur_freq"):0;
            margin=learn(&learning,mode,v,smoothed,khz,cur,max,now);
        }
        int target=chooseCap(table,n,mode,smoothed,margin);
        if(cur<=target)since=0;
        else if(!since)since=now;
        if((cur>target&&now-since>=delay)||(cur<target&&last==cur)){
            if(stop||!access("changing",F_OK))break;
            if(!access(OWN "low.a",F_OK))continue;
            if(ceiling(target))break;
            if(target>cur)learning.lastRaise=now;
            last=target==max?0:target;
            since=0;
        }
        if(shown!=smoothed||shownMargin!=margin){
            snprintf(s,sizeof s,"eco:%d:%d",smoothed,margin);
            prctl(PR_SET_NAME,s);
            shown=smoothed;shownMargin=margin;
        }
        // Keep the 200 ms load sampler; recheck close to the requested deadline.
        int64_t remaining=since?since+delay-ms():200;
        usleep((remaining>0&&remaining<200?remaining:200)*1000);
    }
    if(last&&access(OWN "low.a",F_OK)&&number(CPU "scaling_max_freq")==last)ceiling(max);
    unlink("pressure.pid");
    return 0;
}
