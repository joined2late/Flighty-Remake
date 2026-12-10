import json
L=json.load(open('web/src/aircraft/models.json',encoding='utf-8'))['liveries']
F='''QF a332 a333 a380 b738 b789 a321neo a319 a320 cs300 q400 b737 e190
JQ a320 a321 a321neo b788
VA b738 b737 b38m e190
ZL b738 bae146
NZ a320 a320neo a321neo b773 b789 atr72 q400
FJ a332 a333 a359 b738 b38m atr72
SQ a359 a380 b773 b78j b738 b38m
TR a320 a320neo a321neo b788 b789 e190
CX a333 a359 a35k b773 a321neo a320 a321
EK a380 b773 b772 a359
QR a320 a332 a333 a359 a35k a380 b772 b773 b788 b789 b38m
EY a320 a321 a321neo a35k a380 b773 b789 b78j
TK a319 a320 a321 a321neo a332 a333 a359 b738 b739 b38m b39m b773 b789
BA a319 a320 a320neo a321 a321neo a35k a380 b772 b773 b788 b789 b78j e190
VS a333 a35k b789
AF a319 a320 a321 a332 a359 b772 b773 b789 cs300 e170 e190
KL a332 a333 b737 b738 b739 b772 b773 b789 b78j a321neo e170 e190
LH a319 a320 a320neo a321 a321neo a333 a343 a346 a359 a380 b744 b748 b789 crj900 e190
LX a320 a320neo a321 a321neo a333 a343 a359 b773 cs100 cs300
OS a320 a320neo a321 b763 b772 b789 e190
IB a319 a320 a320neo a321 a321neo a332 a333 a359
AY a319 a320 a321 a333 a359 e190 atr72
SK a319 a320 a320neo a321neo a333 a359 crj900 e190 atr72
EI a320 a320neo a321neo a332 a333 atr72
FR b738 b38m
U2 a319 a320 a320neo a321neo
AA a319 a320 a321 a321neo b738 b38m b772 b773 b788 b789 e170 crj700 crj900
DL a319 a320 a321 a321neo a332 a333 a359 b738 b739 b752 b753 b763 b764 cs100 cs300 crj700 crj900 e170
UA a319 a320 a321neo b737 b738 b739 b38m b39m b752 b753 b763 b764 b772 b773 b788 b789 b78j crj700 e170
WN b737 b738 b38m
AS b737 b738 b739 b38m b39m e170 b789
B6 a320 a321 a321neo cs300
HA a332 a321neo b789
AC a319 a320 a321 a333 b38m b772 b773 b788 b789 cs300 crj900 e170 q400
WS b737 b738 b38m b789 q400
AM b738 b38m b39m b788 b789 e190
LA a319 a320 a320neo a321 a321neo b763 b773 b788 b789
NH a320 a320neo a321 a321neo b738 b763 b772 b773 b788 b789 b78j q400
JL a359 a35k b738 b763 b773 b788 b789 e170 e190 atr42
KE a321neo a333 a332 a359 a380 b738 b739 b38m b748 b772 b773 b789 b78j cs300
OZ a320 a321 a321neo a333 a359 a380 b772
CI a321neo a333 a359 b738 b773
BR a321 a332 a333 b773 b789 b78j atr72
CA a319 a320 a320neo a321 a321neo a332 a333 a359 b738 b38m b744 b748 b773 b789
MU a319 a320 a320neo a321 a332 a333 a359 b737 b738 b38m b773 b789
CZ a319 a320 a320neo a321 a321neo a332 a333 a359 b738 b38m b773 b788 b789
TG a320 a359 a333 b772 b773 b788 b789 a321neo
MH a332 a333 a359 b738 b38m atr72
AK a320 a320neo a321neo
GA b738 b773 a332 a333 atr72
PR a320 a321 a321neo a333 a359 a35k b773 q400
VN a321 a321neo a359 b789 b78j atr72
AI a319 a320 a320neo a321 a321neo a359 b772 b773 b788 b789
6E a320 a320neo a321neo atr72 b789
SA a320 a332 a333 a343
ET b737 b738 b38m b763 b772 b773 b788 b789 a359 a35k q400
MS a320neo a321neo a333 a359 b738 b773 b789 cs300
SV a320 a321 a321neo a333 b773 b789 b78j'''
t=h=0;miss={}
for l in F.split('\n'):
    a,*k=l.split()
    for x in k:
        t+=1
        if a in L.get(x,[]): h+=1
        else: miss.setdefault(x,[]).append(a)
print(t,h,t-h,len(F.split('\n')))
for k,v in sorted(miss.items(),key=lambda z:-len(z[1])): print(k,len(v),' '.join(v))
