import sys; sys.path.insert(0,'../render')
from xcf import rd
from PIL import Image, ImageDraw
import numpy as np
sh=Image.new('RGB',(1500,520))
for n,f in enumerate(['A319neo','A320neo','A321neo']):
    W,H,L=rd(f'neo/{f}.xcf'); print(f,W,H,[(i,l['name'],l['op'],l['vis']) for i,l in enumerate(L)])
    c=Image.new('RGBA',(W,H),'white')
    for i in reversed(range(len(L))):
        if L[i]['vis'] and 'UV' not in L[i]['name']:
            im=L[i]['img']; im.putalpha(im.getchannel('A').point(lambda x,o=L[i]['op']:x*o//255)); c.alpha_composite(im)
    c=c.convert('RGB'); c.save(f'neo/{f}_flat.png'); c.thumbnail((498,498)); sh.paste(c,(n*500,0))
sh.save('../out/neo.png')
im=Image.open('paint/w_a346.png'); d=ImageDraw.Draw(im); 
a=np.asarray(im).copy(); r=a[570:1290,1040:2048].astype(int); bright=(r.min(2)>150)
r[bright]=255; a[570:1290,1040:2048]=r.astype('uint8'); Image.fromarray(a).save('paint/w_a346.png')
