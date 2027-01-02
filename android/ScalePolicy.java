package io.github.xyzhuang.ecocore;
import java.util.*;

final class ScalePolicy {
 enum Action { KEEP, COMMIT, ROLLBACK, RESET_IME }
 static Action decide(Set<String> prior,Set<String> goal,Set<String> current,boolean keyboard){
  Set<String> known=new HashSet<>(prior);known.addAll(goal);
  if(!known.containsAll(current)||current.contains("DOWNSCALED_INVERSE"))return Action.KEEP;
  if(current.equals(prior))return Action.KEEP;
  if(keyboard&&!current.isEmpty())return Action.RESET_IME;
  return current.equals(goal)?Action.COMMIT:Action.ROLLBACK;
 }
 static boolean owned(Set<String> rules,int last){
  return last>0&&last<100&&rules.size()==2&&rules.contains("DOWNSCALED")&&rules.contains("DOWNSCALE_"+last);
 }
}
