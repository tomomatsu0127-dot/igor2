from pathlib import Path
import re,itertools
r=Path(__file__).resolve().parents[1]
s=(r/'xrd_plot153.ipf').read_text(encoding='utf-8')
m=(r/'xrd_v81.ipf').read_text(encoding='utf-8')
assert 'for(large=0;large<2 && !err;large+=1)' in s
assert 'for(i=0;i<4 && !err;i+=1)' in s
assert 'for(withLegend=0;withLegend<2 && !err;withLegend+=1)' in s
names=re.search(r'String names="([^"]+)"',s)[1].split(';')
assert len(names)==4
files=[f'{name}_{marker}_{legend}.png' for name,marker,legend in itertools.product(names,['normal','large_markers'],['no_legend','with_legend'])]
files+=['05_legend_normal.png','05_legend_large_markers.png']
assert len(files)==len(set(files))==18
assert 'n!=16' in s and 'legendCount!=2' in s
assert 'DuplicateDataFolder $recipe,$temp' in s and 'KillDataFolder/Z $temp' in s
assert 'XRD81_SetMarkerSize' not in s
assert 'ModifyGraph/W=$target msize($trace)=XRD154_ExportMarkerSize(size,large)' in s
assert 'markerDefault154' in m and 'sizes[p]==3,sizes[p],5' in m
assert 'return min(20,max(1,size)*SelectNumber(large,1,1.5))' in s
print('PASS 18 unique paths, 16 figure combinations, marker default/migration, temp-only export controls (static)')

assert 'Function XRD154_ExportAll([quiet])' in s
assert 'GetIndexedObjName(plots,4,i)' in s
assert 'XRD153_ExportSet(recipe,quiet=1)' in s
assert 'cloudExportAll154' in (r/'xrd_plotworkspace.ipf').read_text(encoding='utf-8')
print("PASS saved-recipe batch enumeration and UI callback (static)")
