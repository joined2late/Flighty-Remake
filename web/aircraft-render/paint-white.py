import sys; sys.path.insert(0,'../render')
from xcf import rd
from PIL import Image
import numpy as np
def comp(k,v):
    W,H,L=rd('paint/'+k+'.xcf'); c=Image.new('RGBA',(W,H),'white')
    for i in reversed(v):
        im=L[i]['img']; im.putalpha(im.getchannel('A').point(lambda x,o=L[i]['op']:x*o//255)); c.alpha_composite(im)
    return c.convert('RGB')
def unblue(im):  # blue paint and lettering -> white, dark and grey detail kept
    a=np.asarray(im.convert('RGB')).astype(float); s=a[...,2]-a[...,0]; m=np.clip((s-12)/30,0,1)[...,None]; return Image.fromarray((a*(1-m)+255*m).astype('uint8'))
comp('a321',[1,2]).save('paint/w_a321.png')
r=np.asarray(comp('a343',[0,1,2,3,4])).astype(float); red=(r[...,0]-r[...,1])>40; l=np.clip((r[...,0:1]/209)*250,0,255); out=np.where(red[...,None],l,r); Image.fromarray(out.astype('uint8')).save('paint/w_a343.png')
def flat(p,bg='white'):
    i=Image.open('paint/'+p).convert('RGBA'); c=Image.new('RGBA',i.size,bg); c.alpha_composite(i); return c.convert('RGB')
unblue(flat('a346.png')).save('paint/w_a346.png')
unblue(comp('a350',[10,12,13])).save('paint/w_a350.png'); comp('a350w',[2,6,7,8]).save('paint/w_a350w.png')
flat('a380.png').save('paint/w_a380.png'); Image.open('paint/b744.png').save('paint/w_b744.png')
comp('b757',[1,2,3]).resize((2048,2048)).save('paint/w_b757.png')
x=np.asarray(comp('b777',list(range(16)))).astype(float); Image.fromarray(np.clip(x*1.12,0,255).astype('uint8')).save('paint/w_b777.png')
comp('b788',[2,3,4]).resize((4096,4096)).save('paint/w_b788.png'); flat('b789.png').save('paint/w_b789.png'); flat('q400.png').save('paint/w_q400.png')
