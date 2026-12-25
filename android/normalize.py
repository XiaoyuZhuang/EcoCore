from pathlib import Path
import sys, zipfile
a=Path(sys.argv[1])
b=a.with_suffix('.fixed')
with zipfile.ZipFile(a) as src,zipfile.ZipFile(b,'w') as dest:
 for item in src.infolist():
  data=src.read(item)
  item.filename=item.filename.replace('\\','/')
  dest.writestr(item,data)
with zipfile.ZipFile(b) as z:
 assert z.testzip()==None
 assert z.read('assets/engine/AppOpt')==Path('assets/engine/AppOpt').read_bytes()
 assert z.read('assets/home.html')==Path('assets/home.html').read_bytes()
b.replace(a)

