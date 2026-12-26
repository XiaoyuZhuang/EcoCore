package io.github.xyzhuang.ecocore;

final class ReleaseVersion {
    static String stable(String tag) {
        if(tag==null || !tag.matches("[vV]?[0-9]{1,9}(\\.[0-9]{1,9}){1,2}"))return null;
        return tag.replaceFirst("^[vV]","");
    }
    static boolean newer(String remote,String installed) {
        String left=stable(remote),right=stable(installed);
        if(left==null||right==null)return false;
        String[] a=left.split("\\."),b=right.split("\\.");
        for(int i=0;i<3;i++){
            int x=i<a.length?Integer.parseInt(a[i]):0;
            int y=i<b.length?Integer.parseInt(b[i]):0;
            if(x!=y)return x>y;
        }
        return false;
    }
}
