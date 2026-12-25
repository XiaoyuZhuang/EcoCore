#pragma once
#include <stdint.h>

// Samples are 200 ms apart. Keep learning local to one screen-on session.
typedef struct {
    int samples, starved, spare, margin;
    int64_t lastIncrease, lastRaise;
} Learning;

static int needsClock(int load, int cap, int max, int64_t now, const Learning *l) {
    return load >= 80 && cap > 0 && cap < max && now - l->lastRaise >= 1000;
}

static int learn(Learning *l, int mode, int load, int smooth, int khz, int cap, int max, int64_t now) {
    if (needsClock(load,cap,max,now,l) && khz >= cap*9/10)
        l->starved++;
    if (load <= 55 && smooth <= 55) l->spare++;
    if (++l->samples == 60) {
        int limit = mode == 1 ? 2 : 1;
        // Require sustained pressure in the two economy profiles. A short
        // burst alone should not grant headroom for the next half minute.
        int threshold = mode == 1 ? 6 : mode == 2 ? 18 : 30;
        if (l->starved >= threshold && l->margin < limit &&
            (!l->lastIncrease || now - l->lastIncrease >= 30000)) {
            l->margin++;
            l->lastIncrease = now;
        } else if (l->starved <= 1 && l->spare >= 35 && l->margin) {
            l->margin--;
        }
        l->samples = l->spare = l->starved = 0;
    }
    return smooth > 55 && load > 55 ? l->margin : 0;
}

static int chooseCap(const int *table,int n,int mode,int smooth,int margin) {
    int pct=smooth+(mode==1?22:mode==2?5:0);
    int goal=(int)((int64_t)table[n-1]*pct/100);
    int i=0;
    while(i<n-1 && table[i]<goal)i++;
    // In aggressive mode prefer the lower bin when demand lies between bins.
    if(mode==3 && i && table[i]>goal)i--;
    i+=margin;
    return table[i<n?i:n-1];
}
