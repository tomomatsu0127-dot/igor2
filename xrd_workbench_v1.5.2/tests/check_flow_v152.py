from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]
files=list(root.glob('*.ipf'))
errors=[];blocks=0
for path in files:
 stack=[]
 for i,line in enumerate(path.read_text(encoding='utf-8-sig').splitlines(),1):
  # Remove quoted strings and trailing comments before reading statement keywords.
  line=re.sub(r'"(?:\\.|[^"\\])*"','""',line).split('//')[0].strip()
  # Igor permits semicolon-separated statements. A for header contains semicolons.
  tokens=[line] if re.match(r'^for\s*\(',line,re.I) else line.split(';')
  for token in tokens:
   m=re.match(r'^(if|for|do|switch|strswitch|while|endwhile|endif|endfor|endswitch|end)\b',token.strip(),re.I)
   if not m:continue
   kw=m[0].lower()
   if kw in ('if','for','do','switch','strswitch'):
    stack.append((kw,i));blocks+=1
   elif kw=='end':
    if stack:errors.append((path.name,i,'unclosed',stack[:]))
    stack=[]
   else:
    ex={'while':('do',),'endif':('if',),'endfor':('for',),'endswitch':('switch','strswitch'),'endwhile':()}[kw]
    if not stack or stack[-1][0] not in ex:errors.append((path.name,i,kw,stack[-1:]));continue
    stack.pop()
if errors:
 print(*errors,sep='\n')
 raise SystemExit(1)
print(f'PASS {len(files)} IPF, {blocks} nested flow-control blocks (static check)')
