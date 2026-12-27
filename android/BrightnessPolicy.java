package io.github.xyzhuang.ecocore;

// Percentages refer to the system slider, not raw panel codes or measured nits.
final class BrightnessPolicy {
    final boolean fixed, custom, releaseHigh;
    final int amount, threshold;
    private boolean released;

    BrightnessPolicy(String config) {
        if (!config.matches("1 [012] ([1-9]|[1-5][0-9]|60) [01] ([1-9][0-9]|100)"))
            throw new IllegalArgumentException("Invalid brightness policy");
        String[] parts=config.split(" ");
        custom=parts[1].equals("2");
        fixed=parts[1].equals("1");
        amount=Integer.parseInt(parts[2]);
        releaseHigh=parts[3].equals("1");
        threshold=Integer.parseInt(parts[4]);
    }

    static float[][] points(String csv) {
        String[] rows=csv.split("\n",-1);
        if(rows.length!=35 && rows.length!=18 && rows.length!=9) throw new IllegalArgumentException();
        float[][] out=new float[rows.length][2];
        int x=-1; float y=4;
        for(int i=0;i<rows.length;i++){
            if(!rows[i].matches("[0-9]{1,5},[0-9]{1,3}([.][0-9]{1,6})?"))
                throw new IllegalArgumentException();
            String[] pair=rows[i].split(",");
            int lux=Integer.parseInt(pair[0]);
            float code=Float.parseFloat(pair[1]);
            if((i==0 && lux!=0) || lux<=x || lux>99999 || code<y || code>255)
                throw new IllegalArgumentException();
            out[i][0]=x=lux;
            out[i][1]=y=code;
        }
        return out;
    }

    // Shape-preserving cubic Hermite spline in log(1+lux). Keep in sync with curve_editor.js.
    static final class Smooth {
        final double[] x,y,m;
        Smooth(float[][] points) {
            int n=points.length;
            x=new double[n];y=new double[n];m=new double[n];
            double[] d=new double[n-1];
            for(int i=0;i<n;i++){
                x[i]=Math.log1p(points[i][0]);y[i]=points[i][1];
                if(i>0)d[i-1]=(y[i]-y[i-1])/(x[i]-x[i-1]);
            }
            for(int i=1;i<n-1;i++){
                if(d[i-1]<=0 || d[i]<=0)continue;
                double a=x[i]-x[i-1], b=x[i+1]-x[i];
                m[i]=3*(a+b)/((a+2*b)/d[i-1]+(2*a+b)/d[i]);
            }
            // Flat endpoints join the constant extension without a kink.
        }
        float at(float lux){
            if(lux<=0)return (float)y[0];
            double v=Math.log1p(lux);
            for(int i=1;i<x.length;i++){
                if(v>x[i])continue;
                double h=x[i]-x[i-1], t=(v-x[i-1])/h, u=1-t;
                return (float)(y[i-1]+(y[i]-y[i-1])*t*t*(3-2*t)
                    +h*t*u*(u*m[i-1]-t*m[i]));
            }
            return (float)y[y.length-1];
        }
    }

    static float slider(float linear) {
        if (!(linear>=0 && linear<=1)) return Float.NaN;
        double x=12.0*linear;
        return (float)(100*(x<=1 ? Math.sqrt(x)*.5 : .17883277*Math.log(x-.28466892)+.55991073));
    }

    static float linear(float percent) {
        double g=percent/100.0;
        return (float)((g<=.5 ? 4*g*g : Math.exp((g-.55991073)/.17883277)+.28466892)/12);
    }

    float reduction(float percent, boolean sunlight) {
        if (!(percent>0 && percent<=100.01f)) return 0;
        // Release immediately. Avoid flicker around the threshold on the way down.
        released=releaseHigh && (sunlight || percent>=threshold-.001f ||
                                 (released && percent>threshold-2));
        if (released) return 0;
        // Limit the requested reduction to 60% of the system target.
        return Math.min(.60f, fixed ? amount/percent : amount/100f);
    }
}
