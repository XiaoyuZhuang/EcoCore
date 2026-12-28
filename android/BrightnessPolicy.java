package io.github.xyzhuang.ecocore;

// Percentages refer to the system slider, not raw panel codes or measured nits.
final class BrightnessPolicy {
    final int amount,threshold;
    private boolean released;
    BrightnessPolicy(String config){
        if(!config.matches("1 3 (0|[1-9][0-9]?|100) 1 ([1-9][0-9]|100)"))
            throw new IllegalArgumentException("Invalid RGB policy");
        String[] parts=config.split(" ");
        amount=Integer.parseInt(parts[2]);
        threshold=Integer.parseInt(parts[4]);
    }

    static float slider(float linear) {
        if (!(linear>=0 && linear<=1)) return Float.NaN;
        double x=12.0*linear;
        return (float)(100*(x<=1 ? Math.sqrt(x)*.5 : .17883277*Math.log(x-.28466892)+.55991073));
    }

    int colorGain(float brightness,boolean sunlight) {
        float percent=slider(brightness);
        if(sunlight || percent>=threshold-.001f) released=true;
        else if(percent<=threshold-2) released=false;
        return released?16384:Math.round(amount*16384f/100);
    }

}
