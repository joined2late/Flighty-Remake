from PIL import Image, ImageDraw
import numpy as np, io
from scipy import ndimage as N
k=Image.open('neo/A320neo_flat.png').convert('RGB'); g=np.asarray(k.convert('L')).astype(int)
S=4; big=k.resize((4096,4096),Image.LANCZOS); d=ImageDraw.Draw(big)
for cy,(y0,y1) in((125.3,(117,134)),(298.3,(290,307))):
    m=g[y0:y1]<185; l,n=N.label(m); cs=[]
    for sl in N.find_objects(l):
        w=sl[1].stop-sl[1].start; h=sl[0].stop-sl[0].start
        if 4<=w<=11 and 6<=h<=13: cs.append((sl[1].start+sl[1].stop)/2)
    cs=sorted(cs); out=[]
    for c in cs:
        if out and c-out[-1]<7: continue
        out.append(c)
    print(len(out),[round(b-a,1) for a,b in zip(out,out[1:])])
    for c in out:
        col=big.getpixel((int(c*S+28),int(cy*S))) 
        d.rectangle([(c-5.6)*S,(cy-8)*S,(c+5.6)*S,(cy+8)*S],fill=(243,243,243)); d.rounded_rectangle([(c-3.1)*S-2,(cy-4.6)*S-2,(c+3.1)*S+2,(cy+4.6)*S+2],11,fill=(176,180,186)); d.rounded_rectangle([(c-2.8)*S,(cy-4.3)*S,(c+2.8)*S,(cy+4.3)*S],10,fill=(34,40,48))
big.save('neo/w_a320neo.png'); big.crop((400,440,2000,620)).save('../out/w1.png')
b=Image.open('paint/w_b789.png').convert('RGB'); d=ImageDraw.Draw(b)
for r in [(240,398,320,420),(1706,934,1788,952)]: d.rectangle(r,fill='white')
P=lambda x,y:(240+(x-700)/5,870+y/5)
shape=[P(1010,243),P(1130,243),P(1225,252),P(1277,220),P(1265,160),P(1200,150),P(1130,160)]
d.polygon(shape,fill=(24,28,34))
# same window on the other side: mirror about the two nose tips (x 1660+632/5 and 240+757/5)
nx1,nx2,dy=1660+632/5,240+757/5,(330+570/5)-(870+540/5)
d.polygon([(nx1-(x-nx2),y+dy) for x,y in shape],fill=(24,28,34))
b.save('paint/w_b789.png')
p='../render/r.js'; s=io.open(p,encoding='utf8').read()
def r(a,b):
    global s
    assert a in s,a; s=s.replace(a,b)
r("NEO.a320neo[0]='A320neo_flat.png'","NEO.a320neo[0]='w_a320neo.png'")
r(";slab(g,[2.6,4.6],[.2,1.35])",""); r("k==='a320neo'?[5,30.5]:k==='a319neo'?[5,26.5]:[5,37]","k==='a320neo'?[6.5,32]:k==='a319neo'?[8.3,29]:[6,37]")
r("if(x.transparent&&!x.map&&x.opacity>.05","if(x.name==='Material_002-effect'&&n==='a359'||x.map&&x.opacity<.8&&/neo/.test(n)){x.map=null;x.transparent=true;x.opacity=.9}for(const x of Object.values(m.mats))if(x.transparent&&!x.map&&x.opacity>.05")
r("new THREE.MeshPhysicalMaterial({color:0xffffff,roughness:.45})","new THREE.MeshBasicMaterial({color:0xe6e8eb})")
r("Object.assign(window,{final,","Object.assign(window,{clean,final,")
io.open(p,'w',encoding='utf8',newline='\n').write(s)
