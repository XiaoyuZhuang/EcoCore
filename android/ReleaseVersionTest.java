package io.github.xyzhuang.ecocore;

public final class ReleaseVersionTest {
    public static void main(String[] args) {
        String local="1.14.1";
        for(String v:new String[]{"v1.14.2","1.14.10","v1.15","2.0.0"})
            if(!ReleaseVersion.newer(v,local))throw new AssertionError(v);
        for(String v:new String[]{"1.14.1","v1.14.0","v1.9.9","1.14","v1.15.0-beta","invalid","",null})
            if(ReleaseVersion.newer(v,local))throw new AssertionError(v);
        System.out.println("12 version checks passed");
    }
}
