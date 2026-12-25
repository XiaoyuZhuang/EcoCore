#include <assert.h>
#include <stdio.h>
#include "pressure_policy.h"
int main(void){
    int f[]={998400,1113600,1228800,1324800,1440000,1555200,1670400,1785600,1900800,1996800,2112000,2227200};
    for(int n=1;n<=12;n++)for(int m=1;m<=3;m++)for(int v=0;v<=100;v++){
        int a=chooseCap(f,n,m,v,0),b=chooseCap(f,n,m,v,2);
        assert(a>=f[0]&&a<=b&&b<=f[n-1]);
        if(v>0)assert(a>=chooseCap(f,n,m,v-1,0));
    }
    Learning l={0};
    for(int i=1;i<=60;i++)learn(&l,2,83,83,1400000,1900800,2227200,i*200);
    assert(!l.margin);
    for(int i=61;i<=120;i++)learn(&l,2,83,83,1900800,1900800,2227200,i*200);
    assert(l.margin==1);
    for(int i=121;i<=180;i++)assert(learn(&l,2,30,30,0,998400,2227200,i*200)==0);
    assert(!l.margin);
    for(int i=181;i<=240;i++)learn(&l,2,83,83,1900800,1900800,2227200,i*200);
    assert(!l.margin);
    for(int i=241;i<=300;i++)learn(&l,2,83,83,1900800,1900800,2227200,i*200);
    assert(l.margin==1);
    puts("bounds, monotonicity, saturation, idle, cooldown OK");
}
