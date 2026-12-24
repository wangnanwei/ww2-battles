from vec import *;import json,math
from hand import *
G=json.load(open('auto.json'));H,W=3856,4707
def bridge(lines,dmax,ang):
    n0=len(lines);ends=[]
    from collections import Counter
    key=lambda p:(round(p[0]),round(p[1]));cnt=Counter(key(q[i]) for q,w in lines for i in(0,-1))
    for i,(q,w) in enumerate(lines):
        for e,f in((0,1),(-1,-2)):
            if cnt[key(q[e])]==1:
                d=np.subtract(q[e],q[f]);d=d/(np.hypot(*d)+1e-6);ends.append((i,np.array(q[e]),d,w))
    c=[]
    for i in range(len(ends)):
        for j in range(i+1,len(ends)):
            A,B=ends[i],ends[j];v=B[1]-A[1];D=np.hypot(*v)
            if D<1 or D>dmax or A[0]==B[0]: continue
            u=v/D
            if u@A[2]>ang and -(u@B[2])>ang*.9: c.append((D,i,j))
    used=set()
    for D,i,j in sorted(c):
        if i in used or j in used: continue
        used|={i,j};lines.append([[ends[i][1].tolist(),ends[j][1].tolist()],(ends[i][3]+ends[j][3])/2])
    return lines
def raster(ls,w):
    m=np.zeros((H,W),np.uint8)
    for q in ls: cv2.polylines(m,[np.round(np.array(q)).astype(np.int32)],False,1,w)
    return m
hand=[*MAIN,*NAMED.values()];hm=raster(hand,30)
def off(q,m):
    q=np.array(q);n=0;h=0
    for a,b in zip(q[:-1],q[1:]):
        k=int(np.hypot(*(b-a))//4)+1
        for t in np.linspace(0,1,k+1): x,y=(a+(b-a)*t).astype(int);n+=1;h+=m[min(y,H-1),min(x,W-1)]
    return n>0 and h/n<.6
G['main']=[l for l in G['main'] if off(l[0],hm)]
G['main']=bridge(G['main'],80,.93)
G['creek']=bridge(G['creek'],70,.80)
hm2=raster([NAMED['杨树浦路'],NAMED['百老汇路'],NAMED['四川北路'],NAMED['狄思威路'],NAMED['华德路'],NAMED['平凉路']],24)
yd=np.zeros((H,W),np.uint8)
for p in ([(1560,2715),(1830,2652),(2050,2602),(2150,2602),(2185,2660),(2200,2740),(1560,2860)],[(2037,2611),(2060,2614),(2100,2651),(2131,2665),(2165,2656),(2168,2721),(2072,2721)]): cv2.fillPoly(yd,[np.array(p,np.int32)],1)
G['street']=[l for l in G['street'] if off(l[0],yd)]
G['street']=[l for l in G['street'] if off(l[0],hm2)]
G['hand']=[list(map(list,q)) for q in hand];G['minor']=[list(map(list,q)) for q in MINOR];G['rail']=[RAIL]+YARD
G['park']={k:list(map(list,v)) for k,v in PARK.items()};G['named']={k:list(map(list,v)) for k,v in NAMED.items() if k[0]!='_'}
# river clean-up at the noisy top edge and at the boom
r=np.load('river.npy').astype(np.uint8);S=lambda p:np.round(np.array(p)*2.5).astype(np.int32)
t=np.zeros_like(r);cv2.fillPoly(t,[S([(1619,-5),(1700,-5),(1695,60),(1686,150),(1692,230),(1712,300),(1745,350),(1590,350),(1592,240),(1612,120)])],1);r[:850]=t[:850]
cv2.fillPoly(r,[S([(640,1380),(690,1385),(768,1542),(772,1560),(690,1560)])],1)
from geo_c import contours
G['river']=[p.tolist() for p in contours(cl(op(r>0,6),14),1.3,3000)]
cv2.polylines(r,[np.array([(1040,3000),(1080,2960),(1113,2934),(1173,2913),(1234,2910),(1304,2940),(1370,2990)],np.int32)],False,1,38)
G['river']=[p.tolist() for p in contours(cl(op(r>0,6),14),1.3,3000)]
G['island']=[[4005,525],[4022,600],[4036,700],[4080,865],[4150,1037],[4190,1240],[4175,1450],[4130,1640],[4060,1790],[4022,1825],[4005,1780],[4000,1600],[4007,1200],[3992,900],[3990,700],[3993,560]]
json.dump(G,open('geo.json','w'))
cv2.fillPoly(r,[np.array(G['island'],np.int32)],1)
G['river']=[p.tolist() for p in contours(cl(op(r>0,6),14),1.3,3000)];rr=cv2.dilate((r>0).astype(np.uint8),E(3))
def dry(q):
    m=np.zeros((H,W),np.uint8);cv2.polylines(m,[np.round(np.array(q)).astype(np.int32)],False,1,1);return (m&rr).sum()<.25*max(1,m.sum())
def clean(ls): return [l for l in ls if dry(l[0])]
G['street']=clean(G['street']);G['main']=clean(G['main'])
json.dump(G,open('geo.json','w'))
im=cv2.imread('f.png')//2+110
I=lambda q:[np.round(np.array(q)).astype(np.int32)]
for p in G['river']: cv2.polylines(im,I(p),True,(220,60,0),6)
cv2.polylines(im,I(G['island']),True,(0,0,255),5)
for q,w in G['creek']: cv2.polylines(im,I(q),False,(230,120,0),5)
for q in G['hand']: cv2.polylines(im,I(q),False,(0,0,230),6)
for q,w in G['main']: cv2.polylines(im,I(q),False,(0,130,240),5)
for q,w in G['street']: cv2.polylines(im,I(q),False,(40,40,40),3)
for q in G['minor']: cv2.polylines(im,I(q),False,(200,0,200),5)
for q in G['rail']: cv2.polylines(im,I(q),False,(0,0,0),8)
for p in G['park'].values(): cv2.polylines(im,I(p),True,(0,150,0),6)
cv2.imwrite('ov.jpg',cv2.resize(im,None,fx=.42,fy=.42,interpolation=cv2.INTER_AREA))
