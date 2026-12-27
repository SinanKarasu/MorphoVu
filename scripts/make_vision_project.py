#!/usr/bin/env python3
"""Make MorphoVuVision.xcodeproj from the MorphoVuVision target of MorphoVu.xcodeproj.

Xcode refuses to open a project if any package folder is missing. The full project needs
nine, some not published; this one needs three. Run it from anywhere after changing the
MorphoVuVision target, and commit the result.
"""
import json, os, re, subprocess
from pathlib import Path

os.chdir(Path(__file__).resolve().parents[1])
d=json.loads(subprocess.check_output(['plutil','-convert','json','-o','-','MorphoVu.xcodeproj/project.pbxproj'])); o=d['objects']
proj=o[d['rootObject']]
keep=[t for t in proj['targets'] if o[t]['name']=='MorphoVuVision']; proj['targets']=keep
ta=proj.get('attributes',{}).get('TargetAttributes',{}); [ta.pop(k) for k in list(ta) if k not in keep]
used={o[x].get('package') for x in o[keep[0]]['packageProductDependencies']}
proj['packageReferences']=[r for r in proj['packageReferences'] if r in used]
prod=o[keep[0]]['productReference']
def refs(v):
  if isinstance(v,str):
    if v in o: yield v
  elif isinstance(v,list):
    for x in v: yield from refs(x)
  elif isinstance(v,dict):
    for x in v.values(): yield from refs(x)
for v in o.values():
  if v['isa']=='PBXGroup': v['children']=[c for c in v['children'] if o[c].get('explicitFileType')!='wrapper.application' or c==prod]
  if v['isa']=='PBXFileSystemSynchronizedRootGroup' and 'exceptions' in v:
    v['exceptions']=[e for e in v['exceptions'] if o[e].get('target') in keep]
seen=set(); st=[d['rootObject']]
while st:
  k=st.pop()
  if k in seen: continue
  seen.add(k); st+=list(refs(o[k]))
d['objects']={k:o[k] for k in sorted(seen,key=lambda k:(o[k]['isa'],k))}
def q(s):
  s=str(s)
  return s if re.fullmatch(r'[A-Za-z0-9_./]+',s) else '"'+s.replace('\\','\\\\').replace('"','\\"').replace('\n','\\n')+'"'
def w(v,i):
  t='\t'*i
  if isinstance(v,dict): return '{\n'+''.join(f'{t}\t{q(k)} = {w(x,i+1)};\n' for k,x in v.items())+t+'}'
  if isinstance(v,list): return '(\n'+''.join(f'{t}\t{w(x,i+1)},\n' for x in v)+t+')'
  return q(v)
os.makedirs('MorphoVuVision.xcodeproj',exist_ok=True)
open('MorphoVuVision.xcodeproj/project.pbxproj','w').write('// !$*UTF8*$!\n'+w(d,0)+'\n')
print([o[t]['name'] for t in keep],[o[r]['relativePath'] for r in proj['packageReferences']],len(seen))
