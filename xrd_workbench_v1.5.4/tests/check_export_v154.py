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

# Clearance is measured in points and follows marker size on both linear/subplot geometries.
m145=(r/'xrd_markers145.ipf').read_text(encoding='utf-8')
assert 'return min(72,max(points,1.2*size+2))' in m145
assert 'signature+="|"+XRD_ExactNumber(XRD154_TraceClearance(' in m145
assert 'clearance*(high-low)/max(1,height)' in m145
assert 'clearance*log(high/low)/max(1,height)' in m145
assert 'baseOffset=NumVarOrDefault(recipe+":markerOffset145",6)' in s
assert 'Variable/G $(temp+":exportLarge154")=large' in s
for base in (0,1,6,10,40,72):
    for size in (1,3,5,7.5,12,20):
        normal=min(72,max(base,1.2*size+2))
        large=min(72,max(min(72,base*1.5),1.2*min(20,size*1.5)+2))
        assert normal>=size+2-1e-9 and large>=normal
assert min(72,max(6,1.2*5+2))==8
assert min(72,max(9,1.2*7.5+2))==11
print("PASS size-aware marker clearance for 36 combinations (static/model)")

assert 'Variable/G $(temp+":compactLabels150")=1' in s
assert 'x< -0.1000001 || x>0.4000001' in s
assert 'String/G $(temp+":exportOrder154")=exportOrder' in s
assert 'n=ItemsInList(visualOrder)' in (r/'xrd_plotworkspace.ipf').read_text(encoding='utf-8')
assert 'String value=XRD154_CompositionText(label)' in (r/'xrd_figure143.ipf').read_text(encoding='utf-8')
print("PASS forced compact label and export-only composition range controls (static)")

# Match archived label forms found in saved recipes.
pattern=r'^(?:[0-9]+[ \t]*/[ \t]*)?(?:(?:[xX][ \t]*)?=[ \t]*)?([+-]?[ \t]*(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?)$'
for label,expected in [('x=-0.1',-0.1),('0',0),('0.4',0.4),('057 / x=0.4',0.4),('=0.2',0.2),('x=0.5',0.5),(' x = -0.1',-0.1),('seto',None),('takemoto',None)]:
    match=re.fullmatch(pattern,label.strip())
    assert (float(match.group(1).replace(' ','')) if match else None)==expected
print("PASS nine archived label forms (model)")

assert 'if(numtype(x)!=0 || x< -0.1000001 || x>0.4000001)' in s
assert 'elseif(status==-2)' in s and 'canceled=1' in s
assert 'aborted=(V_AbortCode!=-4)' in s
assert 'AbortOnValue isExport && aborted,15401' in m145
print("PASS strict confirmed-composition filtering and cancellation path (static)")
