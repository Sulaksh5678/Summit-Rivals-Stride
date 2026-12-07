"""Validate recovered native payloads without the Stride engine (Python 3 stdlib + optional Pillow)."""
from pathlib import Path
import json, struct, math, hashlib, wave, collections
A=Path(__file__).resolve().parents[1]/'Assets'; counts=collections.Counter(); lines=[]
def floats(b,n):
 assert len(b)==4*n
 assert all(math.isfinite(x[0]) for x in struct.iter_unpack('<f',b))
def car(p):
 with p.open('rb') as f:
  magic,n=struct.unpack('<IB',f.read(5));assert magic==0x314d5253
  names=[]
  for _ in range(n):
   name=f.read(f.read(1)[0]).decode();names.append(name);floats(f.read(12),3)
   for j in range(f.read(1)[0]):
    bucket,v,i=struct.unpack('<BII',f.read(9));assert v>0 and i%3==0
    floats(f.read(v*12),3*v);floats(f.read(v*12),3*v);assert len(f.read(v*4))==v*4
    b=f.read(i*4);assert len(b)==i*4 and all(x[0]<v for x in struct.iter_unpack('<I',b))
    counts['car vertices']+=v;counts['car triangles']+=i//3
  assert not f.read(1)
  return names
for p in sorted((A/'Cars').glob('*.srm')):
 names=car(p)
 if p.name.startswith('car_'):
  assert set(names)=={'body','FL','FR','RL','RR'},p
  counts['car variants']+=1
 else:counts['prop meshes']+=1
for p in sorted((A/'Tracks').glob('*.jsonl')):
 with p.open() as f:
  m=json.loads(next(f));rows=[json.loads(l) for l in f]
  assert len(rows)>2;cols=len(rows[0]);assert all(len(row)==cols and all(len(v)==3 and all(map(math.isfinite,v)) for v in row) for row in rows)
  assert cols in (7,8,17);assert (len(rows)-1)*2+m['start']>=m['length']-1
  if m['loop']:
   assert all(abs(x-y)<1e-4 for a,b in zip(rows[0],rows[-1]) for x,y in zip(a,b)),p
  counts['terrain strips' if 'terrain' in p.stem else 'race tracks']+=1;counts['road/terrain rows']+=len(rows)
for d in sorted((A/'Maps').iterdir()):
 meta=json.loads((d/'mesh.json').read_text())
 with (d/'mesh.bin').open('rb') as f:
  magic,n=struct.unpack('<II',f.read(8));assert magic==0x314d504d and n==len(meta)
  for m in meta:
   v,i=struct.unpack('<II',f.read(8));assert i%3==0
   for nc,nf in [(v,3),(v,3),(v,2),(i,1)]:
    kind,nr=struct.unpack('<II',f.read(8));assert nr==nc
    b=f.read(4*nc*nf);assert len(b)==4*nc*nf
    if nf!=1:floats(b,nc*nf)
    else:assert all(x[0]<v for x in struct.iter_unpack('<I',b))
   if m['tex']:assert (d/m['tex']).is_file() and (d/'preview'/m['tex']).is_file()
   counts['scenery batches']+=1;counts['scenery triangles']+=i//3
  assert not f.read(1)
 counts['imported map packs']+=1
for p in (A/'Audio'/'Runtime').glob('*.wav'):
 with wave.open(str(p)) as w:assert w.getnchannels()==1 and w.getsampwidth()==2 and w.getnframes()>0
 counts['runtime audio clips']+=1
catalog=json.loads((A/'catalog.json').read_text());assert len(catalog['Cars'])==20 and len(catalog['Maps'])==17
counts['selectable cars']=sum(c['Available'] for c in catalog['Cars'])
for c in catalog['Cars']:assert c['Available']==(A/'Cars'/f"car_{c['Id']}.srm").exists()
for k,v in counts.items():print(f'{k}: {v:,}')
print('PASS: structural data checks (not engine compilation or visual tests).')
