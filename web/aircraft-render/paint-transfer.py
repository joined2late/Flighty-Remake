"""Fits an airline's paint from one aircraft type to another, using the flat paint maps in out/ (see flat() and skin() in render/r.js)."""
import os, re, sys, shutil
import numpy as np
from PIL import Image, ImageFilter
A='C:/Users/andre/Flighty-Remake/web/public/aircraft/'
LEN=dict(a319=33.84,a319neo=33.84,a320=37.57,a320neo=37.57,a321=44.51,a321neo=44.51,a332=58.82,a333=63.66,a343=63.69,a346=75.36,a359=66.8,a35k=73.8,a380=72.72,b737=33.63,b738=39.47,b739=42.11,b38m=39.47,b39m=42.16,b744=70.66,b748=76.25,b752=47.32,b753=54.43,b762=48.51,b763=54.94,b764=61.37,b772=63.73,b773=73.86,b788=56.72,b789=62.81,b78j=68.28,bae146=28.6,atr42=22.67,atr72=27.17,crj700=32.3,crj900=36.2,cs100=35,cs300=38.7,e170=29.9,e190=36.24,q400=32.8)
def arr(p): return np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)/255
def dil(m,rx,ry):
    im=Image.fromarray((m*255).astype(np.uint8))
    for _ in range(max(rx,ry)): 
        im=im.filter(ImageFilter.MaxFilter(3))
    return np.asarray(im)>127
def fill(rgb,ok):
    """Pull-push: fills the gaps from the paint around them."""
    h,w=ok.shape
    if min(h,w)<3: 
        a=ok.astype(np.float32)[...,None]; t=a.sum(); c=(rgb*a).sum((0,1))/t if t else np.ones(3,np.float32)
        return np.where(ok[...,None],rgb,c)
    H,W=(h+1)//2,(w+1)//2
    a=np.zeros((H*2,W*2),np.float32); a[:h,:w]=ok
    c=np.zeros((H*2,W*2,3),np.float32); c[:h,:w]=rgb*ok[...,None]
    sa=a.reshape(H,2,W,2).sum((1,3)); sc=c.reshape(H,2,W,2,3).sum((1,3))
    low=fill(sc/np.maximum(sa,1e-6)[...,None],sa>0)
    up=np.asarray([np.asarray(Image.fromarray(low[...,i],'F').resize((W*2,H*2),Image.BILINEAR)) for i in range(3)]).transpose(1,2,0)[:h,:w]
    return np.where(ok[...,None],rgb,up)
class Shape:
    """Where the crown, belly and fin are, in pixels of the given outline."""
    def __init__(s,alpha):
        s.h,s.w=alpha.shape
        cols=[np.where(alpha[:,x]>.5)[0] for x in range(int(.2*s.w),int(.33*s.w),4)]
        s.crown=float(np.median([c[0] for c in cols])); s.belly=float(np.median([c[-1] for c in cols]))
        s.H=s.belly-s.crown
        x0=int(.6*s.w); top=np.where((alpha[:,x0:]>.5).any(1))[0][0]; s.tip=float(top)
        n=s.crown-top; ys=np.arange(int(top+.2*n),int(top+.62*n)); le=[];te=[]
        for y in ys:
            r=np.where(alpha[y,x0:]>.5)[0]; le.append(r[0]+x0); te.append(r[-1]+x0)
        s.le=np.polyfit(ys,le,1); s.te=np.polyfit(ys,te,1)
    def LE(s,y): return np.polyval(s.le,y)
    def TE(s,y): return np.polyval(s.te,y)
_src={}
def paint(k,al,keep_text=False):
    """The paint on its own: windows, doors and the hole left by the wing are filled in."""
    if (k,al) in _src: return _src[k,al]
    S=arr(f'out/flat-{k}-{al}.png'); B=arr(f'out/flat-{k}-blank.png')
    a=S[...,3]>.6; b=B[...,3]>.6; sh=Shape(b)
    lum=B[...,:3].mean(2); med=np.median(lum[b]); chroma=B[...,:3].max(2)-B[...,:3].min(2)
    bad=b&((np.abs(lum-med)>.07)|(chroma>.09)); bad=dil(bad,3,3)
    y=np.arange(sh.h)[:,None]
    # black belly or tail-cone leftovers in the source texture
    sl=S[...,:3].mean(2); bad|=(sl<.06)&((y>sh.belly-.02*sh.H)|((y>sh.crown-.06*sh.H)&(y<sh.crown+.1*sh.H)))&b
    # ghost windows printed beside the real ones
    x=np.arange(sh.w)[None,:]
    dark=b&(lum<med-.3)&(x>.1*sh.w); rows=dark[:,int(.12*sh.w):int(.8*sh.w)].mean(1)
    if not keep_text:
        win=dil(dark&(rows[:,None]>.12),9,9)&(rows[:,None]>.02); bad|=win
    bad&=y>sh.crown-.03*sh.H      # nothing on the fin needs hiding
    ok=a&b&~bad
    rgb=S[...,:3]
    v=rgb[ok].max(1); top=np.percentile(v,97); rgb=np.clip(rgb/(top if top>.78 else .88),0,1)
    out=fill(rgb,ok)
    _src[k,al]=(out,sh); return _src[k,al]
def blank(t):
    """White aircraft (1200 wide) and how much of each pixel is paintable skin."""
    import stretch as S
    base=Image.open(A+t+'.webp').convert('RGBA')
    src={'a35k':'a359','b78j':'b789','b39m':'b38m'}.get(t)
    f=f'out/skin-{t}.png'
    if src and not os.path.exists(f):
        tmp='out/tmp/'; os.makedirs(tmp,exist_ok=True); shutil.copy(A+src+'.webp',tmp)
        Image.open(f'out/skin-{src}.png').convert('RGBA').save(tmp+src+'-fin.webp',lossless=True)
        S.P=tmp; S.V['b39m']=('b38m',269,370,3,800,2); S.FIX={'b38m':15.45}
        op=S.pitch
        S.globals_patch=None
        if t=='b39m':
            import types
            src_code=open('stretch.py').read().replace("pitch(arr,y,383,480)","pitch(arr,y,460,700)"); ns={'__name__':'x'}; exec(src_code,ns); ns['P']=tmp; ns['V']['b39m']=('b38m',269,370,3,800,2); ns['FIX']={'b38m':15.45}
            _,m,_=ns['build'](t)
        else: _,m,_=S.build(t)
        m.save(f)
    sk=arr(f); 
    if sk.shape[0]!=base.height: sk=np.asarray(Image.open(f).convert('RGBA').resize(base.size,Image.LANCZOS)).astype(np.float32)/255
    return base,sk[...,0]*sk[...,3],sk[...,3]
def sample(img,x,y):
    h,w,_=img.shape; x=np.clip(x,0,w-1.001); y=np.clip(y,0,h-1.001); x0=x.astype(int); y0=y.astype(int); fx=(x-x0)[...,None]; fy=(y-y0)[...,None]
    return (img[y0,x0]*(1-fx)+img[y0,x0+1]*fx)*(1-fy)+(img[y0+1,x0]*(1-fx)+img[y0+1,x0+1]*fx)*fy
def warp(P,s,t,W,H,sq=1):
    """Paint map for a target of shape t (in its own 1200-wide pixels), at twice the size."""
    q=2; X,Y=np.meshgrid((np.arange(W*q)+.5)/q,(np.arange(H*q)+.5)/q)
    k=t.H/s.H
    L0s,T0s=s.LE(s.crown),s.TE(s.crown); L0t,T0t=t.LE(t.crown),t.TE(t.crown)
    D=L0t/k-L0s+(1/sq-1)*.45*s.w                      # how much longer (+) or shorter (-) the body is, in source pixels
    body=P[int(s.crown+.04*s.H):int(s.belly-.04*s.H):6]
    g=np.abs(np.diff(body,axis=1)).mean((0,2)); g=np.convolve(g,np.ones(41)/41,'same')
    lo,hi=int(.3*s.w),int(.74*s.w)
    if D>=0:
        c=lo+int(np.argmin(g[lo:hi])); c2=c
    else:
        d=int(-D); cum=np.concatenate([[0],np.cumsum(g)]); hi=max(lo+10,min(hi,int(L0s)-d)); best=1e9;c=lo
        for x in range(lo,hi,4):
            e=np.abs(body[:,x]-body[:,min(x+d,s.w-1)]).mean()*40+(cum[min(x+d,len(g))]-cum[x])
            if e<best: best=e;c=x
        c2=c+d
    xf=X/k/sq; D+=0; xa=L0s-(L0t-X)/k; kr=(T0s-L0s)/(T0t-L0t); xa=np.where(X>L0t,L0s+(X-L0t)*kr,xa)
    xs=np.where(xf<=c,xf,np.where(xa>=c2,xa,c2))
    ys=s.crown+(Y-t.crown)/k
    v=(Y-t.tip)/(t.crown-t.tip); yf=s.tip+v*(s.crown-s.tip)
    xfin=s.LE(yf)+(X-t.LE(Y))/(t.TE(Y)-t.LE(Y))*(s.TE(yf)-s.LE(yf))
    fin=(Y<t.crown)&(X>.55*W)
    return sample(P,np.where(fin,xfin,xs),np.where(fin,yf,ys))
def make(t,k,al,P=None,keep_text=False,sq=1):
    base,skin,al_=blank(t); W,H=base.size
    if P is None: P=paint(k,al,keep_text)
    tshape=Shape(al_ if t!='x' else al_)
    m=warp(P[0],P[1],Tshape(t,skin,al_),W,H,sq)
    m=m.reshape(H,2,W,2,3).mean((1,3))
    b=np.asarray(base).astype(np.float32)/255
    w=skin[...,None]
    b=b.copy(); b[...,:3]*=1-w+w*m
    return Image.fromarray((np.clip(b,0,1)*255+.5).astype(np.uint8)).resize((900,round(900*H/W)),Image.LANCZOS)
_t={}
def Tshape(t,skin,a):
    # only the body and fin: without engines, wing tips and propellers
    if t not in _t: _t[t]=Shape(np.where(skin>.5,1,0))
    return _t[t]
if __name__=='__main__':
    jobs=[j.split(':') for j in sys.argv[2:]]
    cols=3; o=Image.new('RGB',(cols*620,((len(jobs)+cols-1)//cols)*215),(90,130,190))
    for i,(t,k,al) in enumerate(jobs):
        im=make(t,k,al); r=im.resize((610,round(610*im.height/im.width)),Image.LANCZOS); o.paste(r,(i%cols*620,i//cols*215+205-r.height),r)
    o.save(sys.argv[1])
