import sys
from PIL import Image
import numpy as np
P='C:/Users/andre/Flighty-Remake/web/public/aircraft/'
# key: source, real length of source, window row y, fwd window x, n fwd, aft window x, n aft
V={'a35k':('a359',199,205,6,840,5),'b78j':('b789',193,290,5,815,4)}
def pitch(a,y,x0,x1):
    r=a[y-4:y+5,x0:x1,:3].astype(float).mean(axis=(0,2));r-=r.mean()
    # fine pitch from the spacing of dark centres
    d=np.where((r[1:-1]<r[:-2])&(r[1:-1]<=r[2:])&(r[1:-1]<-20))[0]+1
    return x0+d
def ins(im,x,w,n):  # repeat the strip [x,x+w) n more times
    o=Image.new(im.mode,(im.width+w*n,im.height));o.paste(im.crop((0,0,x,im.height)),(0,0));s=im.crop((x,0,x+w,im.height))
    for i in range(n):o.paste(s,(x+i*w,0))
    o.paste(im.crop((x,0,im.width,im.height)),(x+w*n,0));return o
def build(key,al=None,fx=None):
    src,y,f,nf,a,na=V[key]
    S=8
    im=Image.open(P+src+'.webp' if not al else f'liveries-done/v-{src}-{al}.webp').convert('RGBA')
    k=im.width/1200
    f=fx or f
    arr=np.array(Image.open(P+src+'.webp').convert('RGBA'))
    c=pitch(arr,y,150,310) if src=='a359' else pitch(arr,y,383,480)
    p=float(np.median(np.diff(c))); p=(c[-1]-c[0])/round((c[-1]-c[0])/p)
    p=globals().get('FIX',{}).get(src,p)
    ca=pitch(arr,y,a,a+60)
    # work at 8x so a strip is a whole window pitch wide
    def run(im):
        big=im.resize((1200*S,round(im.height/k*S)),Image.BICUBIC)
        def edge(cs,x): return round((min(cs,key=lambda q:abs(q-x))-p/2)*S)
        fe=round((f-p/2)*S) if fx else edge(pitch(arr,y,f-30,f+30),f)
        w=round(p*S)
        big=ins(big,round((ca[0]-p/2)*S),w,na)
        big=ins(big,fe,w,nf)
        return big
    out=run(im)
    if al: return out.resize((900,round(900*out.height/out.width)),Image.LANCZOS),p
    m=run(Image.open(P+src+'-fin.webp').convert('RGBA'))
    z=(1200,round(1200*out.height/out.width))
    return out.resize(z,Image.LANCZOS),m.resize(z,Image.LANCZOS),p
if __name__=='__main__':
    for k in V:
        a,m,p=build(k);a.save(f'out/{k}.webp',quality=90);m.save(f'out/{k}-fin.webp',quality=80);print(k,a.size,p)
