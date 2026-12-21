from pathlib import Path
import re, math,itertools
d=Path(__file__).resolve().parents[1]
files=list(d.glob('*.ipf'))
code={p.name:p.read_text(encoding='utf-8-sig') for p in files}
assert len(files)==60
seen=set()
def visit(n):
 if n in seen:return
 seen.add(n)
 for child in re.findall(r'(?im)^#include\s+":([^"]+)"',code[n]):
  visit(child+'.ipf')
visit('xrd_main.ipf')
assert seen==set(code)
allcode='\n'.join(code.values())
assert 'XRD_RestorePanelState' not in allcode
assert 'scale<1)' not in code['xrd_ui110.ipf']
assert 'sizeLimit={0,0,inf,inf}' in code['xrd_ui123.ipf']
for name in set(re.findall(r'XRD151_\w+',allcode)):
 assert len(re.findall(r'(?mi)^Function(?:/S)? '+name+r'\(',allcode))==1,name
expr=re.search(r'Function XRD151_Scale\(w,h\)\s+Variable w,h\s+return (.*)',allcode)[1]
assert expr=='min(w/858,h/520)'
count=0
for w,h in itertools.product([515,600,720,858,1024,1280,1366,1536,1920,2560,3840],[312,360,440,480,520,600,720,768,864,1080,1440,2160]):
 s=min(w/858,h/520)
 for tab in range(1,5):
  left=210*s if tab<=2 else min(320*s,w*.35)+12*s
  top=(80 if tab<=3 else 60)*s
  half=(h-120*s)/2
  table=top+10*s+half
  width=w-left-18*s
  assert w-128*s>0 and w-310*s>0 and width>0
  assert 0<top<top+half<table and table+half-20*s<=h-35*s
  assert h-48*s>302*s and width*.54-5*s>0
  if tab==3:
   assert half-53*s>0 and 94*s+2*half-30*s<=h-35*s
  count+=1
print('PASS',len(seen),'IPF,',count,'tab geometry cases; numerical model only')
