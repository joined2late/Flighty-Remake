import struct,sys,os,numpy as np
from PIL import Image
def rd(p):
    b=open(p,'rb').read(); o=14; big=b[9:13]!=b'file' and int(b[10:13] or 0)>=11
    W,H,base=struct.unpack('>III',b[o:o+12]); o+=12
    ver=0 if b[9:13]==b'file' else int(b[10:13])
    if ver>=4: o+=4
    P='>Q' if ver>=11 else '>I'; ps=8 if ver>=11 else 4; comp=1; cmap=None
    def props(o):
        d={}
        while 1:
            t,l=struct.unpack('>II',b[o:o+8]); o+=8
            if t==0: return d,o
            if t==1: n=struct.unpack('>I',b[o:o+4])[0]; l=4+3*n
            d[t]=b[o:o+l]; o+=l
    d,o=props(o); comp=d.get(17,b'\1')[0]
    if 1 in d: cmap=np.frombuffer(d[1][4:],np.uint8).reshape(-1,3)
    ptr=[]
    while 1:
        q=struct.unpack(P,b[o:o+ps])[0]; o+=ps
        if not q: break
        ptr.append(q)
    out=[]
    for q in ptr:
        w,h,ty=struct.unpack('>III',b[q:q+12]); q+=12; n=struct.unpack('>I',b[q:q+4])[0]; name=b[q+4:q+3+n].decode('utf8','replace'); q+=4+n
        d,q=props(q); hp=struct.unpack(P,b[q:q+ps])[0]
        _,_,bpp=struct.unpack('>III',b[hp:hp+12]); lp=struct.unpack(P,b[hp+12:hp+12+ps])[0]; lw,lh=struct.unpack('>II',b[lp:lp+8]); lp+=8
        img=np.zeros((h,w,bpp),np.uint8); i=0
        for ty0 in range(0,h,64):
            for tx in range(0,w,64):
                tp=struct.unpack(P,b[lp+i*ps:lp+i*ps+ps])[0]; i+=1; tw,th=min(64,w-tx),min(64,h-ty0); N=tw*th; t=np.zeros((bpp,N),np.uint8)
                if comp==1:
                    for c in range(bpp):
                        k=0
                        while k<N:
                            v=b[tp]; tp+=1
                            if v<127: m=v+1; t[c,k:k+m]=b[tp]; tp+=1
                            elif v==127: m=b[tp]*256+b[tp+1]; t[c,k:k+m]=b[tp+2]; tp+=3
                            elif v==128: m=b[tp]*256+b[tp+1]; tp+=2; t[c,k:k+m]=np.frombuffer(b[tp:tp+m],np.uint8); tp+=m
                            else: m=256-v; t[c,k:k+m]=np.frombuffer(b[tp:tp+m],np.uint8); tp+=m
                            k+=m
                else:
                    import zlib; raw=zlib.decompressobj().decompress(b[tp:]) if comp==2 else b[tp:tp+N*bpp]; t=np.frombuffer(raw[:N*bpp],np.uint8).reshape(N,bpp).T
                img[ty0:ty0+th,tx:tx+tw]=t.T.reshape(th,tw,bpp)
        a=img
        if ty in(2,3): a=np.dstack([img[...,0]]*3+([img[...,1]] if bpp==2 else []))
        if ty in(4,5): a=np.dstack([cmap[img[...,0]]]+([img[...,1:2]*(255 if img[...,1].max()<=1 else 1)] if bpp==2 else []))
        if a.shape[2]==3: a=np.dstack([a,np.full((h,w),255,np.uint8)])
        ox,oy=struct.unpack('>ii',d.get(15,b'\0'*8)); cv=Image.new('RGBA',(W,H)); cv.paste(Image.fromarray(a),(ox,oy))
        out.append(dict(name=name,op=struct.unpack('>I',d.get(6,b'\0\0\0\xff'))[0],vis=struct.unpack('>I',d.get(8,b'\0\0\0\1'))[0],mode=struct.unpack('>I',d.get(7,b'\0\0\0\0'))[0],img=cv))
    return W,H,out
if __name__=='__main__':
    for f in sys.argv[1:]:
        try:
            W,H,L=rd(f); os.makedirs('x_'+f[:-4],exist_ok=True); print('==',f,W,H)
            for i,l in enumerate(L): print('  ',i,repr(l['name']),'op',l['op'],'vis',l['vis'],'mode',l['mode'],l['img'].getbbox()); l['img'].save(f'x_{f[:-4]}/{i}.png')
        except Exception as e: print(f,'ERR',repr(e))
