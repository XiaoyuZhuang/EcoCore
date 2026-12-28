package io.github.xyzhuang.ecocore;
import android.icu.text.Transliterator;
import org.json.JSONArray;
import java.util.Locale;
import java.util.HashMap;

final class AppSearch {
 private static Transliterator han;
 private static final HashMap<Integer,String> cache=new HashMap<>();
 static synchronized String keys(String title){
  StringBuilder full=new StringBuilder(), initials=new StringBuilder();
  for(int i=0;i<title.length();){
   int code=title.codePointAt(i);i+=Character.charCount(code);
   if(!Character.isLetterOrDigit(code))continue;
   String syllable=cache.get(code);
   if(syllable==null){
    String text=new String(Character.toChars(code));
    if(Character.UnicodeScript.of(code)==Character.UnicodeScript.HAN){
     try{
      if(han==null)han=Transliterator.getInstance("Han-Latin; Latin-ASCII");
      text=han.transliterate(text);
     }catch(RuntimeException ignored){}
    }
    syllable=text.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]","");
    cache.put(code,syllable);
   }
   if(!syllable.isEmpty()){full.append(syllable);initials.append(syllable.charAt(0));}
  }
  return full+" "+initials;
 }
 static String index(String input)throws Exception{
  JSONArray a=new JSONArray(input),out=new JSONArray();
  for(int i=0;i<a.length();i++)out.put(keys(a.getString(i)));
  return out.toString();
 }
}
