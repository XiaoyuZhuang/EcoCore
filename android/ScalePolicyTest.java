package io.github.xyzhuang.ecocore;
import java.util.*;
import static io.github.xyzhuang.ecocore.ScalePolicy.*;
import static io.github.xyzhuang.ecocore.ScalePolicy.Action.*;
public class ScalePolicyTest {
 static void check(boolean v){if(!v)throw new AssertionError();}
 public static void main(String[] args){
  String base="DOWNSCALED",r="DOWNSCALE_55",other="DOWNSCALE_75";
  Set<String> empty=Set.of(),a=Set.of(base,r),b=Set.of(base,other);
  check(decide(empty,a,a,false)==COMMIT);
  check(decide(empty,a,a,true)==RESET_IME);
  check(decide(empty,a,Set.of(r),true)==RESET_IME);
  check(decide(a,empty,empty,true)==COMMIT);
  check(decide(a,b,Set.of(base,r,other),false)==ROLLBACK);
  check(decide(a,empty,Set.of(base),false)==ROLLBACK);
  check(decide(a,empty,b,true)==KEEP);
  check(decide(a,b,a,false)==KEEP);
  check(decide(empty,a,Set.of("DOWNSCALED_INVERSE"),false)==KEEP);
  check(owned(a,55)&&!owned(a,75)&&!owned(a,100)&&!owned(Set.of(base),55));
  System.out.println("Scale and keyboard recovery PASS");
 }
}
