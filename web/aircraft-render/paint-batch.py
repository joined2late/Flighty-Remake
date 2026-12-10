"""Makes every livery that's missing from the fleet list. Needs out/flat-*.png and out/skin-*.png."""
import re,json,os,sys,io
import numpy as np
from PIL import Image
import transfer as T, hand
L=json.load(open('C:/Users/andre/Flighty-Remake/web/src/aircraft/models.json',encoding='utf-8'))['liveries'] if not os.path.exists('have.json') else json.load(open('have.json'))
if not os.path.exists('have.json'): json.dump(L,open('have.json','w'))
F=re.search(r"F='''(.*?)'''",io.open('fleet-gap.py').read(),re.S).group(1)
WIDE='a332 a333 a343 a346 a359 a35k a380 b744 b748 b762 b763 b764 b772 b773 b788 b789 b78j'.split()
# airline: source for narrow bodies, source for wide bodies
SRC=dict(x.split('=') for x in '''6E=a320 AA=b738,b773 AC=b789 AF=a359 AI=b772 AM=b788 AS=b739,b788 AY=a359 B6=a320 BA=a320,b773 BR=b773 CA=a319,a333 CI=b738,a343 CX=a359 CZ=a320neo,a333 DL=a320,a333 EK=b773 ET=b763,a359 EY=b789 FJ=a332 FR=b738 GA=b738,a332 HA=a332 JL=b789 JQ=a320,b788 KE=b738,a333 KL=b738,b789 LH=a333 LX=a333 MH=a380 MS=b738,a333 MU=b738 NH=b763,b773 NZ=b772 OS=a320,b763 OZ=b772 PR=a320,b773 QF=b738,a332 QR=a320neo,a359 SA=a332 SK=a320neo,a333 SQ=b773 SV=b773 TG=b773 TK=b773 U2=a320neo UA=b738,b789 VA=b773 VN=a359 VS=b788'''.split())
OVER={'LH':{'e190':'e190','crj900':'e190'},'AY':{'e190':'e190'},'KL':{'e170':'e190','e190':'e190'},'DL':{'b739':'b738'},'VA':{}}
TEXT='LH U2 AA 6E EK ET FR QR AY FJ MS AS GA'.split()
HAND='EI TR WS LA AK IB WN'.split()
ENG={'6E':'#26248c','BA':'#1b2a63','DL':'#1b2f6b','B6':'#1a2d6b','AI':'#c8232c','VN':'#1d6c8e','VS':'#a8182d','U2':'#ff6a13','AK':'#e1251b','WN':'#304cb2'}
def engines(im,t,col):
    """Colours the engine cowls: bright parts outside the skin that hang below the body."""
    _,skin,a=T.blank(t); sh=T.Tshape(t,skin,a); W=im.width; k=W/1200; size=im.size
    sk=np.asarray(Image.fromarray((skin*255).astype(np.uint8)).resize(size))/255; p=np.asarray(im).astype(np.float32)
    H,_w=sk.shape; y=np.arange(H)[:,None]; out=(sk<.5)&(p[...,3]>200)
    low=(out&(y>(sh.belly+.04*sh.H)*k)).any(0); m=out&low[None]&(y>(sh.belly-.36*sh.H)*k)&(p[...,:3].min(2)>120)
    c=np.array([int(col[i:i+2],16) for i in(1,3,5)],np.float32)/255
    q=p.copy(); q[...,:3][m]=p[...,:3][m]*c; return Image.fromarray(q.astype(np.uint8))
def jobs():
    for l in F.split('\n'):
        a,*ts=l.split()
        if a=='ZL': continue      # not flying these types any more
        for t in ts:
            if a=='QF' and t=='b737' or (a in L.get(t,[]) and not(a=='WN')): continue
            yield t,a
SQ={('a320neo','NZ'):.8,('a321neo','NZ'):.88,('atr72','NZ'):.62,('q400','NZ'):.62}
OVER['KL']={'e170':'b738','e190':'e190'}
def airline(a):
    n=0;bad=[]
    for t,x in jobs():
        if x!=a: continue
        try:
            if a in HAND: im=T.make(t,None,a,P=hand.hand(a))
            else:
                s=SRC[a].split(','); k=OVER.get(a,{}).get(t) or (s[-1] if t in WIDE else s[0]); im=T.make(t,k,a,keep_text=a in TEXT,sq=SQ.get((t,a),1))
            if a in ENG and t not in('atr72','atr42','q400','crj700','crj900'): im=engines(im,t,ENG[a])
            im.save(f'new/{t}-{a}.webp',quality=86,method=6); n+=1
        except Exception as e: bad.append((t,a,repr(e)[:110]))
    return n,bad
if __name__=='__main__':
    from multiprocessing import Pool
    os.makedirs('new',exist_ok=True); al=sys.argv[1:] or sorted({a for _,a in jobs()})
    for t in ('a35k','b78j','b39m'): T.blank(t)
    with Pool(5) as p: r=p.map(airline,al,chunksize=1)
    print(sum(x[0] for x in r),[b for x in r for b in x[1]])
