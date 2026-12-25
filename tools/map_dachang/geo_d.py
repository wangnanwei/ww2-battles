"""Makes out/geo.json for the Dachang map: lines, villages, towns and city blocks, in base pixels (1 px = 2 m)."""
import json
from vec import *
from geo_c import contours
import way
S='/tmp/w_d/';H,W=8500,8250
T=json.load(open(S+'tmp/trace.json'));I=lambda q:[np.round(np.array(q)).astype(np.int32)]
def lines(ls,w):
    m=np.zeros((H,W),np.uint8)
    for q in ls: cv2.polylines(m,I(q),False,1,w)
    return m>0
def fill(ps):
    m=np.zeros((H,W),np.uint8)
    for p in ps: cv2.fillPoly(m,I(p),1)
    return m>0
L=lambda k:[v['line'] for v in T[k].values()]
half={'蕰藻浜东段':11,'蕰藻浜西段':6,'荻泾':6.5,'走马塘':5.5,'俞泾浦':5.5,'彭越浦':5.5,'泗塘':5.5,'新槎浦':6,'苏州河西段':12,'苏州河东段':13}
motor=lines(L('motor'),17);solid=lines(L('solid'),9);rail=lines(L('rail'),16)
wide=np.zeros((H,W),bool)
for n,v in T['wide'].items():wide|=lines([v['line']],int(2*half[n]+4))
town=fill(way.TOWN.values());city=fill(way.CITY);con=fill([way.CONCESSION]);SE=np.zeros((H,W),bool);SE[6000:,5750:]=True
V=np.load(S+'tmp/vill.npz');sl=V['slash'];ink=V['ink'];bl=V['bl'];q=V['q'].astype(np.float32);del V
text=np.load(S+'tmp/text.npy');wat=np.load(S+'tmp/water0.npy');pt=cv2.resize(np.load(S+'tmp/ptext.npy'),(W,H),interpolation=cv2.INTER_LINEAR)
no=motor|rail|solid|wide|SE
vis=(bl|sl)&~no&~town;seed=op(vis&(pt<=.5),3)
k,l,s,_=cv2.connectedComponentsWithStats(seed.astype(np.uint8),connectivity=8);A=s[:,4].astype(float)
f=lambda m:np.bincount(l[m],minlength=k)/np.maximum(A,1)
fs,ft,fw=f(sl),f(text),f(wat)
ok=(A>=95)&(ft<.5)&(fw<.5)&~((fs<.05)&(A<260));ok[0]=False
# strips along river banks are bank marks, not houses
nearw=cv2.dilate(wide.astype(np.uint8),E(16))>0;fn=f(nearw);ok&=~((fn>.8)&(fs<.4)&(A<900))
vil=ok[l];vil=cl(vil|(sl&(pt<=.62)&(cv2.dilate(vil.astype(np.uint8),E(5))>0)&~no&~town),6)&~no&~town&~text
vil=holes(rm(op(vil,3),150),400)
vil[6000:,5716:5752]=False
k,l,s,_=cv2.connectedComponentsWithStats(vil.astype(np.uint8),connectivity=4);d=cv2.distanceTransform(vil.astype(np.uint8),cv2.DIST_L2,3);mx=np.zeros(k);np.maximum.at(mx,l.ravel(),d.ravel())
thin=(mx<11)&(np.hypot(s[:,2],s[:,3])>190);thin[0]=False;print('roads taken for villages',thin.sum());vil&=~thin[l]
# city blocks: hatched ones on the 1932 sheets, coloured ones on the 1937 map
urb=(city|con)&~SE
block=urb&(sl|bl)&(pt<.8)&~no;block=holes(rm(op(cl(block,3),3),60),200)
m=cv2.imread(S+'tmp/m37w.png');h=cv2.cvtColor(m,cv2.COLOR_BGR2LAB).astype(np.int16);a,b=h[...,1]-128,h[...,2]-128
warm=(a>7)|(b>6)|(a+b>6);green=(a<-3)&(b>-2);se=SE&con&(warm|green)&~wide;
a_=cv2.medianBlur(np.clip(a+128,0,255).astype(np.uint8),5).astype(np.int16)-128;b_=cv2.medianBlur(np.clip(b+128,0,255).astype(np.uint8),5).astype(np.int16)-128
se=SE&con&((a_>5)|(b_>4))&(a_<34)&~(cv2.dilate(wide.astype(np.uint8),E(4))>0)
se=op(holes(se,40),3);se=rm(se,160);park=SE&con&op(green,14)
# streets of the 1937 map are lost where they are red tram lines: cut them again
north=SE&city&~con&~(motor|rail|wide)                      # north of the creek the old map leaves the blocks white: a regular grid stands in
yy,xx=np.mgrid[0:H,0:W].astype(np.float32);u=xx*.94+yy*.34;v=-xx*.34+yy*.94
grid=((np.mod(u,96)>12)&(np.mod(v,62)>11));block2=op(north&grid,3);del u,v
old=fill([[(7760,7430),(8240,7360),(8240,8500),(7950,8350),(7790,8050),(7720,7700)]])&~cv2.dilate(se.astype(np.uint8),E(6)).astype(bool)
block|=rm(se,220)|rm(block2,150)|rm(op(old&((np.mod(xx*.98+yy*.2,70)>10)&(np.mod(yy*.98-xx*.2,48)>9)),3),150);del xx,yy
vil&=~urb
tb=cl(ink&town,4);tb=holes(tb,80)&town&~no;tb=rm(op(tb,3),80)
cre=wat&~cv2.dilate(wide.astype(np.uint8),E(5)).astype(bool)&~cv2.erode(vil.astype(np.uint8),E(4)).astype(bool)&~SE&~urb&~(town&(cv2.erode(cl(tb,3).astype(np.uint8),E(2))>0))
cre[:6]=0;cre[-6:]=0;cre[:,:6]=0;cre[:,-6:]=0;cre=rm(cl(cre,3),110)
sk=[(p,w) for p,w in graph(cre,spur=16,eps=1.6) if cv2.arcLength(p[:,None].astype(np.float32),False)>22]
def ongrid(p):
    for i,ls in((0,range(250,W,500)),(1,[*range(250,H,500),1500,6000])):
        if np.ptp(p[:,i])<9 and min(abs(np.median(p[:,i])-v) for v in ls)<7:return True
    return False
n=len(sk);sk=[t for t in sk if not ongrid(t[0])];print('grid lines dropped',n-len(sk))
G={'creek':[[np.round(p,1).tolist(),round(float(min(w,8)),1)] for p,w in sk],'wide':{n:{'line':v['line'],'half':half[n]} for n,v in T['wide'].items()}}
for k in('motor','solid','path','rail'):G[k]={n:v['line'] for n,v in T[k].items()}
m_=G['motor']['真如—北新泾公路'];G['motor']['真如—北新泾公路']=[p for p in m_ if p[1]<7690]+[[2592,7705],[2612,7750],[2640,7803]]     # the bridge at Beixinjing
s_=G['solid']['杨泾大路'];G['solid']['杨泾大路']=[[4508,3172],[4430,3188],[4350,3190]]+[p for p in s_ if p[0]<4300]
R=lambda m,e,n:[np.round(p,1).tolist() for p in contours(m,e,n)]
G['village']=R(vil,1.5,120);G['block']=R(block,1.3,60);G['tb']=R(tb,1.2,80);G['park']=R(park,2,1500)
G['town']={k:[list(p) for p in v] for k,v in way.TOWN.items()};G['city']=[[list(p) for p in v] for v in way.CITY];G['concession']=[list(p) for p in way.CONCESSION]
G['meta']={'origin_km':[83.5,106.5],'m_per_px':2,'size':[W,H]}
json.dump(G,open(S+'out/geo.json','w'),ensure_ascii=False,separators=(',',':'))
np.savez_compressed(S+'tmp/masks.npz',vil=vil,town=town,tb=tb,wide=wide,block=block,city=city,con=con,park=park)
print({k:len(v) for k,v in G.items()})
o=cv2.imread(S+'tmp/both.png');o=cv2.addWeighted(o,.5,np.full_like(o,255),.5,0)
o[vil]=(0,120,255);o[block]=(90,90,200);o[tb]=(160,0,160);o[park]=(0,160,0)
for p,w in sk:cv2.polylines(o,I(p),False,(255,120,0),3)
for nm,c in(('wide',(200,60,0)),('motor',(0,0,220)),('solid',(0,130,0)),('path',(200,0,200)),('rail',(0,0,0))):
    for v in T[nm].values():cv2.polylines(o,I(v['line']),False,c,8)
cv2.imwrite(S+'tmp/ov.jpg',cv2.resize(o,None,fx=.23,fy=.23,interpolation=cv2.INTER_AREA))

cv2.imwrite(S+'tmp/ov2.jpg',cv2.resize(o[5900:8300,5400:8250],None,fx=.6,fy=.6,interpolation=cv2.INTER_AREA))
print('a',np.percentile(a[SE&con],[5,25,50,75,95]),'b',np.percentile(b[SE&con],[5,25,50,75,95]))
