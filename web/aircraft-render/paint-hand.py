"""Paint drawn for this project, for airlines with no paint to start from. Drawn on the A320 outline, then fitted to each type."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import transfer as T
F='C:/Windows/Fonts/'
def canvas(al):
    k='b737' if al=='WN' else 'a320'
    B=T.arr(f'out/flat-{k}-blank.png'); sh=T.Shape(B[...,3]>.6)
    return sh
def logo(al,keep,size):
    """A logo's shapes without its background."""
    m=Image.open(f'logos/{al}.png').convert('RGB').resize((1024,1024),Image.LANCZOS); a=np.asarray(m).astype(np.float32)
    w=keep(a[...,0],a[...,1],a[...,2]); o=np.dstack([a,np.clip(w,0,1)*255]).astype(np.uint8); im=Image.fromarray(o,'RGBA'); return im.crop(im.getchannel('A').point(lambda v:255 if v>128 else 0).getbbox())
def hand(al):
    s=canvas(al); im=Image.new('RGB',(s.w,s.h),'#ffffff'); d=ImageDraw.Draw(im); H=s.H; c=s.crown; b=s.belly; W=s.w
    f=lambda n,z: ImageFont.truetype(F+n,int(z*H))
    fin=lambda u,v:(s.LE(s.tip+v*(c-s.tip))*(1-u)+s.TE(s.tip+v*(c-s.tip))*u, s.tip+v*(c-s.tip))   # u: front to back, v: tip to root
    L0=s.LE(c)
    def put(m,u,v,h):
        h=int(h*(c-s.tip)); m=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); x,y=fin(u,v); im.paste(m,(int(x-m.width/2),int(y-h/2)),m)
    above=c+.02*H
    def finfill(col): d.polygon([(L0-.55*H,c+.03*H),fin(-.25,1),fin(-.25,-.05),fin(1.2,-.05),fin(1.2,1),(W,c+.03*H)],fill=col)
    if al=='EI':
        finfill('#00857a'); d.polygon([(L0-.75*H,c-5),(W,c-5),(W,b+H),(L0+1.35*H,b+H)],fill='#00857a')
        put(logo('EI',lambda r,g,bl:(r-40)/30,0),.56,.5,.5)
        d.text((.155*W,c-.04*H),'Aer Lingus',font=f('corbelb.ttf',.3),fill='#006272')
    elif al=='TR':
        Y='#ffe600'; finfill(Y); d.polygon([(L0-1.9*H,b+H),(L0-.6*H,c-9),(W,c-9),(W,b+H)],fill=Y); d.rectangle((0,b-.2*H,W,b+H),fill=Y)
        m=logo('TR',lambda r,g,bl:(110-r)/60*(1.*(r<200)),0); m=m.crop((0,0,m.width,m.height)); h=int(.36*H); m=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); im.paste('#111111',(int(.15*W),int(c+.02*H)),m.getchannel('A'))
        put(m,.52,.5,.13)
    elif al=='WS':
        d.polygon([fin(.2,.95),fin(1.2,.95),fin(1.2,.55),fin(.45,.35)],fill='#1b2d5b'); d.polygon([fin(.45,.35),fin(1.2,.55),fin(1.2,-.05),fin(.2,-.05)],fill='#00958f')
        d.text((.155*W,c-.03*H),'WESTJET',font=f('corbelb.ttf',.3),fill='#1b2d5b')
        m=logo('WS',lambda r,g,bl:np.maximum((r-120)/60,(60-np.abs(g-40))/30*(r<60)*(g<90)),0); h=int(.17*H); m=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); im.paste(m,(int(.31*W),int(c+.05*H)),m)
    elif al=='LA':
        N='#1b0088'; finfill(N); d.polygon([(L0-1.5*H,b+H),(L0-.45*H,c-9),(W,c-9),(W,b+H)],fill=N)
        for i,(v,col) in enumerate([(.78,'#ed1650'),(.56,'#ed1650'),(.34,'#ed1650')]): d.polygon([fin(-.3,v+.1),fin(1.3,v-.12),fin(1.3,v-.02),fin(-.3,v+.2)],fill=col)
        d.text((.2*W,c-.03*H),'LATAM',font=f('GOTHICB.TTF',.28),fill=N)
        m=logo('LA',lambda r,g,bl:(235-np.minimum(r,np.minimum(g,bl)))/60,0); h=int(.32*H); m=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); im.paste(m,(int(.17*W),int(c+.0*H)),m)
    elif al=='AK':
        R='#e1251b'; finfill(R); d.rectangle((0,c-9,W,c+.66*H),fill=R); d.polygon([(L0-.9*H,c+.5*H),(W,c),(W,b+H),(L0+.2*H,b+H)],fill=R)
        m=logo('AK',lambda r,g,bl:(g-110)/80*(np.hypot(*np.meshgrid(np.arange(1024)-512,np.arange(1024)-512))<400),0); wh=Image.new('RGB',m.size,'#ffffff'); m=Image.merge('RGBA',(*wh.split(),m.getchannel('A')))
        h=int(.4*H); t=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); im.paste(t,(int(.16*W),int(c+.01*H)),t); put(m,.54,.52,.19)
    elif al=='IB':
        finfill('#d7192d'); d.polygon([fin(.35,1.02),fin(1.2,.3),fin(1.2,1.02)],fill='#ffb500'); d.polygon([(L0-.2*H,c-6),(W,c-6),(W,c+.3*H),(L0+.9*H,c+.22*H)],fill='#d7192d')
        d.text((.155*W,c-.05*H),'IBERIA',font=f('trebucbd.ttf',.3),fill='#d7192d')
        m=logo('IB',lambda r,g,bl:(r-bl-60)/50,0); h=int(.28*H); m=m.resize((int(m.width*h/m.height),h),Image.LANCZOS); im.paste(m,(int(.29*W),int(c+.02*H)),m)
    elif al=='WN':
        B='#304cb2'; d.rectangle((0,0,W,s.h),fill=B)
        for u0,col in [(.0,'#ffbf27'),(.3,'#d5152e'),(.62,'#b9bec7')]: d.polygon([(L0+(u0-1.25)*1.2*H,b+H),fin(u0,1),fin(u0,-.1),fin(u0+.45,-.1),fin(u0+.45,1),(L0+(u0-.85)*1.2*H,b+H)],fill=col)
        d.polygon([(L0+.05*H,b+H),fin(.95,1.02),fin(.95,.3),fin(1.3,.3),(W,c),(W,b+H)],fill=B)
        d.text((.2*W,c-.05*H),'Southwest',font=f('trebucbd.ttf',.3),fill='#ffffff')
    P=np.asarray(im.filter(ImageFilter.GaussianBlur(1))).astype(np.float32)/255
    return P,s
