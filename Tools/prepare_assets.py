from pathlib import Path
import shutil,json,re,math,numpy as np,hashlib,struct
from PIL import Image,ImageDraw
import sys
if len(sys.argv)!=3: raise SystemExit('Usage: python prepare_assets.py RECOVERED_PCK_FOLDER PROJECT_FOLDER')
src=Path(sys.argv[1]).resolve(); dst=Path(sys.argv[2]).resolve(); root=src.parent; A=dst/'Assets'
cat=(src/'scripts/catalog.gd').read_text()
def const(n): return json.loads(re.search(r'^const '+n+r' = (.*)$',cat,re.M)[1])
maps,cars,layouts,bounds=map(const,['MAPS','CARS','WHEEL_LAYOUTS','BODY_BOUNDS'])
for d in ['Cars','Maps','Tracks','Textures','Audio','UI']:(A/d).mkdir(exist_ok=True)
for p in (src/'assets/models').glob('*.srm'): shutil.copy2(p,A/'Cars'/p.name)
for p in (src/'assets/maps').iterdir(): shutil.copytree(p,A/'Maps'/p.name,dirs_exist_ok=True)
for p in (src/'assets/texture').glob('*.jpg'):shutil.copy2(p,A/'Textures'/p.name)
for p in (src/'assets/audio').glob('*.ogg'):shutil.copy2(p,A/'Audio'/p.name)
shutil.copy2(src/'assets/ui/garage.jpg',A/'UI/garage.jpg')
# Extract compressed original audio from export resource only where Ogg stream is embedded contiguously.
for p in (src/'.import').glob('*.oggstr'):
 name=p.name.split('.ogg-')[0]+'.ogg'; out=A/'Audio'/name
 if out.exists():continue
 b=p.read_bytes(); start=b.find(b'OggS'); pos=start
 if start>=0:
  while b[pos:pos+4]==b'OggS' and pos+27<=len(b):
   seg=b[pos+26]; end=pos+27+seg
   if end>len(b):break
   end+=sum(b[pos+27:end]);
   if end>len(b):break
   pos=end
  if pos>start:out.write_bytes(b[start:pos])
# original pavement textures, quality variants and mapped themes; keep originals untouched.
for p in list((A/'Textures').glob('*.jpg')):
 if p.name.startswith('normal_'):continue
 im=Image.open(p).convert('RGB');im.thumbnail((512,512),Image.Resampling.LANCZOS);im.save(p.with_name(p.stem+'_preview.jpg'),quality=88)
for p in (A/'Maps').glob('*/*'):
 if p.suffix.lower() not in ('.jpg','.png'):continue
 im=Image.open(p); im.thumbnail((512,512),Image.Resampling.LANCZOS); q=p.parent/'preview';q.mkdir(exist_ok=True);im.save(q/p.name)
# Port exact centerline, bank and surface formulas from V30 course.gd; save sampled original 2m grid.
for id,m in enumerate(maps):
 name,theme,length,w,grip,slope,span,seed,*_=m;seed*=.113; loop=length-22 if id in (8,9) else 0
 imp=id>=10; route=np.array(json.load(open(A/'Maps'/str(id)/'route.json'))) if imp else None
 def rpos(s):
  last=len(route)-1
  if s<=0:return route[0]+(route[1]-route[0])*(s*.5)
  if s>=last*2:return route[last]+(route[last]-route[last-1])*((s-last*2)*.5)
  i=int(math.floor(s*.5));t=s*.5-i;p1=route[i];p2=route[i+1];p0=route[max(0,i-1)] if i else 2*p1-p2;p3=route[min(last,i+2)] if i+1<last else 2*p2-p1
  return p1*(2*t**3-3*t*t+1)+(p2-p0)*.5*(t**3-2*t*t+t)+p2*(-2*t**3+3*t*t)+(p3-p1)*.5*(t**3-t*t)
 def pos(s):
  if imp:return rpos(s)
  if loop:
   a=math.tau*s/loop
   return np.array([234*math.sin(a) if id==8 else 222*math.sin(a)+12*math.sin(2*a),(5 if id==8 else 8)*math.sin(a)+2*math.cos(3*a),-250*math.cos(a)-13*math.cos(3*a) if id==8 else -210*math.cos(a)-8*math.cos(3*a)])
  t=s+seed*28
  return np.array([.27*span*math.sin(s/span+seed)+.09*span*math.sin(s/(span*.55)+seed*2.3)+5*math.sin(s/72+seed),s*slope+4.5*math.sin(t/100)+1.6*math.sin(t/48)+.55*math.sin(t/19.3),-s])
 def across(s):
  t=pos(s+2)-pos(s-2) if imp else pos(s+.001)-pos(s-.001);a=np.array([-t[2],0,t[0]]);return a/np.linalg.norm(a)
 def bank(s):return 0 if imp else .055+.022*math.cos(math.tau*s/loop*2) if loop else .035*math.sin(s/71+seed)+.012*math.sin(s/24)
 def point(s,l):
  p=pos(s)+across(s)*l;d=max(0,abs(l)-w);p[1]=pos(s)[1]+bank(s)*max(-w,min(w,l))-(.03 if imp else .025)*d+.062;return p
 offsets=[-w-1,-w,-w/2,0,w/2,w,w+1] if imp else [-w-i for i in range(6,0,-1)]+[-w,-w/2,0,w/2,w]+[w+i for i in range(1,7)]
 start=0 if loop else (-8 if imp else -192);end=int(loop) if loop else math.ceil((length+(8 if imp else 192))/2)*2
 if loop:length=loop
 heading=math.atan2(-across(14)[2],-across(14)[0]) # heading from forward, x = across.z, z = -across.x; corrected below
 a=across(14);heading=math.atan2(-a[2],a[0]); spawn=point(14,-1.85)
 rows=[]
 for s in range(start,end+1,2):rows.append([np.round(point(s,l),6).tolist() for l in offsets])
 # retain slice exact map14 if identical topology, use newly sampled V30 for all instead.
 with open(A/'Tracks'/f'{id}.jsonl','w') as f:
  f.write(json.dumps(dict(width=w,length=length,start=start,offsets=offsets,heading=heading,spawn=spawn.tolist(),loop=loop),separators=(',',':'))+'\n')
  for row in rows:f.write(json.dumps(row,separators=(',',':'))+'\n')
 # ground for procedural tracks only: preserve original height profile outside drivable shoulder
 if not imp:
  def smooth(a,b,x):t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t)
  def ground(s,l):
   d=max(0,abs(l)-w);v=pos(s)[1]+bank(s)*max(-w,min(w,l));
   if d<=6:return v-d*.025
   if loop:return v-min(d,12)*.025+smooth(12,70,d)*(2+2*math.sin(math.tau*s/loop*3+l*.07))
   near=(.35*math.sin(s*.09+l*.24)+.55*math.sin(s*.031+l*.16+seed))*min(d/6,1);inf=max(0,min(1,(d-3)/90));mass=.49+.27*math.sin(s/99+l/57+seed)+.19*math.sin(s/41-l/28)+.1*math.cos(s/19+l/16);ridge=(d*.35+13)*mass*inf
   if id==3 and l<0:ridge=-min(55,d*.51)*inf
   elif id==4:ridge*=.34
   elif id in (2,5):ridge*=1.62
   elif id==1:ridge*=1.35
   natural=v+near+ridge+math.sin(d*.23+s*.11)*min(d*.11,.9)*inf;shoulder=v-d*.025;t=smooth(6,12,d);return shoulder*(1-t)+natural*t
  # two strips with a shared shoulder edge, separate visual terrain from drivable mesh
  with open(A/'Tracks'/f'{id}-terrain.jsonl','w') as f:
   f.write(json.dumps(dict(width=w,length=length,start=start,heading=heading,spawn=spawn.tolist(),loop=loop))+'\n')
   for s in range(start,end+1,2):
    row=[]
    for l in [-56,-38,-24,-w-6,w+6,24,38,56]:
     p=pos(s)+across(s)*l;p[1]=ground(s,l)+(.062 if abs(l)==w+6 else 0);row.append(np.round(p,6).tolist())
    f.write(json.dumps(row,separators=(',',':'))+'\n')
 print('track',id,len(rows),len(offsets))
carout=[]
for i,c in enumerate(cars):
 carout.append(dict(Id=i,Name=c[0],Brand=c[1],Acceleration=c[2],TopSpeed=c[3],Grip=c[4],Radius=c[6],Paint=c[7],HalfWidth=bounds[i][0],HalfLength=bounds[i][1],Wheels=layouts[i],Available=(A/'Cars'/f'car_{i}.srm').exists()))
mapout=[dict(Id=i,Name=m[0],Theme=m[1],Length=m[2],Width=m[3],Grip=m[4],Loop=i in (8,9),Imported=i>=10,Sky=m[10],Horizon=m[11],Surface=m[8]) for i,m in enumerate(maps)]
(A/'catalog.json').write_text(json.dumps(dict(Cars=carout,Maps=mapout),indent=2))
# Original assets retained without extra runtime duplication, and recovered Godot source reference for missing systems.
ref=dst/'Reference';shutil.copytree(src/'scripts',ref/'GodotScripts',dirs_exist_ok=True)
for p in (src/'assets/models').glob('*.txt'):shutil.copy2(p,ref/p.name)

# Old single-track files replaced by new layout, no unnecessary duplicates.
for name in ['track14.jsonl','car_6.srm']:(A/name).unlink(missing_ok=True)
shutil.rmtree(A/'Map14',ignore_errors=True)
print('cars available',sum(c['Available'] for c in carout),'of',len(carout))
