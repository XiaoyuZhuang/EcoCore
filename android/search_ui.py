def search_ui(h):
    js="""
const spellings=new Map();
async function indexNames(names){
 const missing=[...new Set(names)].filter(n=>n&&!spellings.has(n));
 if(!missing.length)return;
 for(const n of missing)spellings.set(n,'');
 try{
  const data=JSON.parse(await request('spellings',JSON.stringify(missing)));
  missing.forEach((n,i)=>spellings.set(n,data[i]||''));
  if(chooser.open&&$('appQuery').value)$('appQuery').oninput();
  if($('q').value&&$('power').hidden&&!textMode)render()
 }catch{for(const n of missing)spellings.delete(n)}
}
function searchName(n){return n+' '+(spellings.get(n)||'')}
"""
    h=h.replace('const compareName=',js+'const compareName=',1)
    h=h.replace("const terms=a.n+' '+a.p","const terms=searchName(a.n)+' '+a.p")
    h=h.replace("a.n.toLowerCase().includes(q)","searchName(a.n).toLowerCase().includes(q)")
    h=h.replace("scaleOptions();rules=","indexNames(apps.map(a=>a.n));scaleOptions();rules=")
    h=h.replace("darkChoices=choices;","darkChoices=choices;indexNames(choices.map(a=>a.name));")
    h=h.replace("(a.name+' '+a.pkg).toLowerCase()","(searchName(a.name)+' '+a.pkg).toLowerCase()")
    return h.replace("搜索应用名或包名","搜索应用名、拼音或包名").replace("查找应用名或包名","查找应用名、拼音或包名")
