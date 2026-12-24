"""Draws the battlefield from geo.json in the style of the approved sample (colours and grading taken from make_scene.py)."""
import json,math,random,cv2,numpy as np,cairocffi as C,sys
random.seed(1937);K=2.63048*0.8   # map picture px -> battlefield px (1.25 m each, 320 px per 400 m hex)
G=json.load(open('geo.json'));H0,W0=3856,4707;W,H=int(W0*K),int(H0*K)
s=C.ImageSurface(C.FORMAT_RGB24,W,H);c=C.Context(s)
def rgb(h): return tuple(int(h[i:i+2],16)/255 for i in(1,3,5))
def path(q,close=False,smooth=False):
    q=[(x*K,y*K) for x,y in q];c.move_to(*q[0])
    if smooth and len(q)>2:
        p=[q[0]]+q+[q[-1]]
        for i in range(1,len(p)-2):
            a,b,d,e=p[i-1],p[i],p[i+1],p[i+2];t=6.5
            c.curve_to(b[0]+(d[0]-a[0])/t,b[1]+(d[1]-a[1])/t,d[0]-(e[0]-b[0])/t,d[1]-(e[1]-b[1])/t,*d)
    else:
        for x in q[1:]: c.line_to(*x)
    if close:c.close_path()
def stroke(q,w,col,o=1,smooth=False,dash=None):
    path(q,smooth=smooth);c.set_source_rgba(*rgb(col),o);c.set_line_width(w);c.set_dash(dash or []);c.stroke();c.set_dash([])
def fillp(q,col,o=1): path(q,True);c.set_source_rgba(*rgb(col),o);c.fill()
c.set_line_cap(C.LINE_CAP_ROUND);c.set_line_join(C.LINE_JOIN_ROUND)
# ---- masks at quarter battlefield size
q4=K/4;h4,w4=H//4+1,W//4+1
def mk(polys=(),lines=(),w=1):
    m=np.zeros((h4,w4),np.uint8)
    if len(polys): cv2.fillPoly(m,[np.round(np.array(p)*q4).astype(np.int32) for p in polys],1)
    for l in lines: cv2.polylines(m,[np.round(np.array(l)*q4).astype(np.int32)],False,1,w)
    return m
isl=G['island'];river=mk(G['river']);river[mk([isl])>0]=0
street=[q for q,_ in G['street']];main=G['hand']+[q for q,_ in G['main']];minor=G['minor']
URB=[([(0,2010),(350,1975),(500,2080),(700,2030),(800,1880),(985,1900),(990,2500),(900,2585),(450,2795),(0,2590)],.95),([(0,1950),(350,1965),(680,1760),(960,1580),(985,1900),(700,2030),(0,2010)],.45),
([(1010,1850),(1095,1890),(1135,2030),(1190,1890),(1330,1990),(1340,2200),(1480,2200),(1470,2350),(1400,2400),(1270,2440),(1200,2520),(1005,2620)],.95),
([(0,2640),(450,2850),(720,2730),(740,2900),(620,3010),(330,2990),(0,3080)],.9),([(1040,3560),(1400,3440),(1560,3700),(1690,3856),(1000,3856)],.95)]
roads=mk([],main,8)|mk([],street,5)|mk([],minor,4)|mk([],G['rail'],8)
wat=river|mk([],[q for q,_ in G['creek']],5)
parks=mk(G['park'].values())
# ---- ground
c.set_source_rgb(*rgb('#d3c498'));c.paint()
city=mk(G['block'])|mk([u for u,_ in URB])
citybig=cv2.dilate(city,np.ones((9,9)))
for _ in range(9000):
    x,y=random.random()*W,random.random()*H
    c.save();c.translate(x,y);c.scale(random.uniform(16,120),random.uniform(8,40));c.arc(0,0,1,0,7);c.restore();c.set_source_rgba(*rgb(random.choice(["#c9b986","#dccfa8","#cdbf90"])),.35);c.fill()
def rot(x,y,w,h,a): 
    ca,sa=math.cos(a),math.sin(a);return [(x+u*ca-v*sa,y+u*sa+v*ca) for u,v in((-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2))]
def poly(p,col,o=1):
    c.move_to(*p[0]);[c.line_to(*t) for t in p[1:]];c.close_path();c.set_source_rgba(*rgb(col),o);c.fill()
# fields: gently varied plots, direction changes slowly over the map
for _ in range(15000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4)
    if citybig[i,j] or wat[i,j] or parks[i,j]: continue
    a=-.3+.5*math.sin(x/1700)+.5*math.cos(y/1500);w,h=random.uniform(60,170),random.uniform(36,80)
    poly(rot(x,y,w,h,a),random.choice(['#b3ac78','#c3b988','#a5a670','#cbbd8c','#adaa74','#bfae7c']),.42)
    n=int(h//9)
    c.set_source_rgba(*rgb('#6f6a44'),.13);c.set_line_width(1.6)
    for k in range(1,n):
        v=-h/2+k*h/n;ca,sa=math.cos(a),math.sin(a);c.move_to(x-w/2*ca-v*sa,y-w/2*sa+v*ca);c.line_to(x+w/2*ca-v*sa,y+w/2*sa+v*ca)
    c.stroke()
for u,_ in URB: fillp(u,'#cbbb8e',.55)
for p in G['block']: fillp(p,'#c8b88c',.9)
for n,p in G['park'].items():
    fillp(p,'#94a06a',.85);path(p,True);c.set_source_rgba(*rgb('#5e6a3e'),.7);c.set_line_width(4);c.stroke()
def track(p,k,w=9):
    q=np.array(p);m=q.mean(0);r=[tuple(m+(x-m)*k) for x in q];path(r+[r[0],r[1]],smooth=True);c.set_source_rgba(*rgb('#dccf9f'),.9);c.set_line_width(w);c.stroke()
track(G['park']['跑马厅'],.86,16);track(G['park']['远东跑马场'],.8,12);track(G['park']['跑马总会'],.8,12)
fillp([(1140,1690),(1146,1680),(1158,1740),(1150,1800),(1110,1812),(1085,1830),(1075,1812),(1090,1800),(1135,1790)],'#5b8792')
# ---- water
for q,w in G['creek']:
    ww=max(9,min(26,w*2*K*.62));stroke(q,ww+7,'#857a55',.6,True)
for q,w in G['creek']:
    ww=max(9,min(26,w*2*K*.62));stroke(q,ww,'#4f7884',1,True)
for p in G['river']:
    path(p,True);c.set_source_rgba(*rgb('#7b6f55'));c.set_line_width(26);c.stroke();path(p,True);c.set_source_rgba(*rgb('#b8aa84'),.9);c.set_line_width(14);c.stroke()
c.save()
for p in G['river']: path(p,True)
c.set_source_rgb(*rgb('#4d7885'));c.fill();c.restore()
path(isl,True,);c.set_source_rgba(*rgb('#7b6f55'));c.set_line_width(22);c.stroke();fillp(isl,'#cdbf90')
YARD=[('汇山码头',[(2037,2611),(2060,2614),(2100,2651),(2131,2665),(2165,2656),(2168,2721),(2072,2721)]),('公大纱厂',[(3866,1360),(3924,1352),(3945,1490),(3895,1513),(3888,1475),(3866,1470)]),('公大二',[(3865,1282),(3904,1205),(3925,1262),(3923,1345),(3868,1360),(3845,1285)])]
for _,p in YARD: fillp(p,'#b3a47c',.95)
# ---- streets
E1,F1='#a99a72','#e9dfc0'
B1,B2='#8f8159','#e9dfc0'
for l,w in((minor,12),(street,15),(main,24)):
    for q in l: stroke(q,w+7,B1,.75)
for l,w in((minor,12),(street,15),(main,24)):
    for q in l: stroke(q,w,B2)
s.flush();np.save('/tmp/w/masks.npy',np.stack([river,city,parks,roads,wat]))
# ---- houses
RO=[('#8b6a55','#6f5242'),('#77797a','#5c5e60'),('#9a7257','#7b5843'),('#6d6f73','#54565b')]
def house(x,y,w,h,a,pal,sh=(4.5,5.5)):
    p=rot(x,y,w,h,a);poly([(u+sh[0],v+sh[1]) for u,v in p],'#4a3f2a',.42)
    up=[p[0],p[1],((p[1][0]+p[2][0])/2,(p[1][1]+p[2][1])/2),((p[0][0]+p[3][0])/2,(p[0][1]+p[3][1])/2)]
    lo=[up[3],up[2],p[2],p[3]];l,k=pal
    poly(up,l);poly(lo,k);c.move_to(*up[3]);c.line_to(*up[2]);c.set_source_rgba(*rgb('#c2ab8e'),.6);c.set_line_width(1.4);c.stroke()
    if random.random()<.25: poly(rot(x+w*.2*math.cos(a),y+w*.2*math.sin(a)-h*.2,3.5,4.5,a),'#3c332a')
bad=roads|cv2.dilate(wat,np.ones((3,3)))|parks
def place(mask,ang,dens,hh=(19,21),ww=(20,46),pitch=25,pal=RO,off=(0,0)):
    ys,xs=np.nonzero(mask)
    if len(xs)<12: return 0
    x0,y0=off;cx,cy=xs.mean()*4+x0,ys.mean()*4+y0;ca,sa=math.cos(ang),math.sin(ang)
    U=(xs*4+x0-cx)*ca+(ys*4+y0-cy)*sa;V=-(xs*4+x0-cx)*sa+(ys*4+y0-cy)*ca;n=0
    mh,mw=mask.shape
    def ok(x,y):
        i,j=int((y-y0)/4),int((x-x0)/4);return 0<=i<mh and 0<=j<mw and mask[i,j]
    best=[]
    for ph in(.55,.8,1.05,1.3):
        L=[];v=V.min()+hh[0]*ph
        while v<V.max():
            u=U.min()+random.uniform(0,6)
            while u<U.max():
                w=random.uniform(*ww);h=random.uniform(*hh);m=u+w/2;x,y=cx+m*ca-v*sa,cy+m*sa+v*ca
                p=rot(x,y,w*.92,h*.8,ang)
                if ok(x,y) and all(ok(*t) for t in p):
                    if random.random()<dens: L.append((x,y,w-2.5,h))
                    u+=w
                else: u+=6
            v+=pitch
        if len(L)>len(best): best=L
        if len(xs)>20000: break
    for x,y,w,h in best: house(x,y,w,h,ang,random.choice(pal))
    n=len(best)
    return n
M2=np.load('m2.npz');org=cv2.resize(M2['org'].astype(np.uint8),(w4,h4),interpolation=cv2.INTER_AREA);tot=0
def comps(m,mn):
    k,l,st,_=cv2.connectedComponentsWithStats(m,connectivity=4)
    for i in range(1,k):
        x,y,w,h,a=st[i]
        if a>=mn: yield (l[y:y+h,x:x+w]==i).astype(np.uint8),(x*4,y*4)
def angle(m):
    ct,_=cv2.findContours(m,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE);(_,(w,h),a)=cv2.minAreaRect(max(ct,key=cv2.contourArea))
    if w<h:a-=90
    a=(a+90)%180-90
    if abs(a)>50:a-=math.copysign(90,a)
    return math.radians(a)
YM=mk([p for _,p in YARD]);org=org|YM
fac=((mk(G['block'])|YM)&org&~bad&1)
for m,o in comps(cv2.morphologyEx(fac,cv2.MORPH_OPEN,np.ones((3,3),np.uint8)),60):
    tot+=place(m,angle(m),.97,(34,36),(70,130),41,[('#77797a','#54565b'),('#6d6f73','#4d4f54'),('#7f7468','#625a51')],o)
blk=(mk(G['block'])&~bad&~cv2.dilate(org,np.ones((3,3)))&1)
for m,o in comps(blk,14): tot+=place(m,angle(m),.94,off=o)
for u,d in URB:
    f=(mk([u])&~bad&~mk(G['block'])&1)
    # cut wide areas with narrow lanes so that rows keep a street pattern
    for m,o in comps(f,14):
        a=angle(m) if m.size<60000 else -.32
        tot+=place(m,a,d,off=o)
vil=cv2.resize(M2['vil'].astype(np.uint8),(w4,h4),interpolation=cv2.INTER_NEAREST)
for m,o in comps((cv2.dilate(vil,np.ones((3,3)))&~bad&~city&1),8): tot+=place(m,angle(m),.9,off=o)
gov=mk([[(2745,40),(2925,40),(2925,95),(2745,95)]])&~bad&1
for m,o in comps(gov,14): tot+=place(m,0,.5,(24,28),(50,90),40,off=o)
for nme in('沪江大学','持志大学','复旦大学','浸会学校'):
    for m,o in comps(cv2.erode(mk([G['park'][nme]]),np.ones((3,3))),14): tot+=place(m,-.45,.3,(20,24),(34,60),44,[('#8b6a55','#6f5242')],o)
for _,p in YARD:
    path(p,True);c.set_source_rgba(*rgb('#5a4d38'));c.set_line_width(7);c.stroke();path(p,True);c.set_source_rgba(*rgb('#a5967a'));c.set_line_width(3);c.stroke()
# station halls
for x,y in((700,2640),(790,2600)): house(x*K,y*K,150,34,-.45,('#77797a','#5c5e60'))
print('buildings',tot)
# ---- railway
def ties(q,step=13,l=22):
    c.set_line_cap(C.LINE_CAP_BUTT);c.set_source_rgba(*rgb('#4a3b28'),.95);c.set_line_width(5);d=0
    for a,b in zip(q[:-1],q[1:]):
        a=np.array(a)*K;b=np.array(b)*K;n=np.hypot(*(b-a));u=(b-a)/n;t=d
        while t<n: p=a+u*t;c.move_to(p[0]-u[1]*l/2,p[1]+u[0]*l/2);c.line_to(p[0]+u[1]*l/2,p[1]-u[0]*l/2);t+=step
        d=t-n
    c.stroke();c.set_line_cap(C.LINE_CAP_ROUND)
for q in G['rail']: stroke(q,30,'#968a68',.9);ties(q);stroke(q,15,'#1f1c18');stroke(q,10,'#968a68')
# ---- jetties
rv=[p for p in G['river']];big=max(rv,key=len);acc=0
for a,b in zip(big,big[1:]+big[:1]):
    a=np.array(a)*K;b=np.array(b)*K;n=np.hypot(*(b-a))
    if n<30: continue
    u=(b-a)/n;t=20
    while t<n-20:
        p=a+u*t;nr=np.array([u[1],-u[0]])
        for sg in(1,-1):
            z=p+nr*sg*22;i,j=int(z[1]/4),int(z[0]/4)
            if 0<=i<h4 and 0<=j<w4 and river[i,j] and 3000<p[0]<8500 and 4200<p[1]<6700:
                an=math.atan2(nr[1]*sg,nr[0]*sg);z=p+nr*sg*16
                if random.random()<.6:
                    poly([(x+3,y+5) for x,y in rot(z[0],z[1],50,26,an)],'#20333a',.5);poly(rot(z[0],z[1],50,26,an),'#6d5a40')
                    for k in range(-2,3):
                        e=rot(z[0]+math.cos(an)*k*9,z[1]+math.sin(an)*k*9,1.6,26,an);poly(e,'#453824')
                break
        t+=random.uniform(90,170)
# ---- trees
def tree(x,y,r): 
    for dx,dy,rr,cl,o in((r*.35,r*.45,r*1.05,'#4a3f2a',.32),(0,0,r,'#6f8150',1),(-r*.3,-r*.3,r*.53,'#8d9e68',1)):
        c.arc(x+dx,y+dy,rr,0,7);c.set_source_rgba(*rgb(cl),o);c.fill()
bt=cv2.dilate(roads,np.ones((3,3)))|cv2.dilate(wat,np.ones((3,3)));vd=cv2.dilate(vil,np.ones((21,21)));cd=cv2.dilate(wat&~river,np.ones((9,9)))
for _ in range(60000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4)
    if bt[i,j]: continue
    p=.16 if parks[i,j] else .30 if vd[i,j] else .10 if cd[i,j] and not city[i,j] else .05 if city[i,j] else .012
    if random.random()<p: tree(x,y,random.uniform(7,12))
# ---- water lines
for _ in range(9000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4);w=random.uniform(24,110)
    if not river[i,j] or not river[i,min(w4-1,int((x+w)/4))]: continue
    c.move_to(x,y);c.curve_to(x+w/6,y-6,x+w/3,y-6,x+w/2,y);c.curve_to(x+w*2/3,y+6,x+w*5/6,y+6,x+w,y);c.set_source_rgba(*rgb('#a9c8cb'),random.uniform(.15,.42));c.set_line_width(2.4);c.stroke()
s.flush()
im=np.frombuffer(s.get_data(),np.uint8).reshape(H,s.get_stride()//4,4)[:,:W,:3].copy()  # BGR
# river depth: lighter by the bank
rf=mk(G['river']);rf[mk([isl])>0]=0;d=cv2.GaussianBlur(np.clip(cv2.distanceTransform(rf,cv2.DIST_L2,3)/45,0,1),(0,0),5)
# ---- same grading as the sample: muted colour, soft stains, slight relief
rg=np.random.default_rng(5)
def nz(q,k): return cv2.resize(rg.standard_normal((H//q+3,W//q+3)).astype(np.float32),(W,H),interpolation=cv2.INTER_CUBIC)*k
n=nz(160,.6);n+=nz(44,.5);n+=nz(11,.4);n+=nz(3,.35);n=.77+.05*n
out=np.empty_like(im);st=512
D=cv2.resize(d,(W,H));RM=cv2.resize(rf,(W,H),interpolation=cv2.INTER_NEAREST)
for y in range(0,H,st):
    a,b=max(0,y-16),min(H,y+st+16);f=im[a:b].astype(np.float32)/255;g=f.mean(2,keepdims=True);f=g+(f-g)*.55
    e=cv2.GaussianBlur(f.mean(2),(0,0),1.6);r=cv2.Sobel(e,cv2.CV_32F,1,0)+cv2.Sobel(e,cv2.CV_32F,0,1)
    f*=n[a:b,:,None];f-=(np.clip(r,-.6,.6)*.05)[...,None]
    f*=(1+RM[a:b]*(.10-.22*D[a:b]))[...,None]
    f*=np.array([.93,.975,1.0],np.float32);o=(f.clip(0,1)*255).astype(np.uint8);out[y:min(H,y+st)]=o[y-a:y-a+min(H,y+st)-y]
cv2.imwrite('field.png',out,[cv2.IMWRITE_PNG_COMPRESSION,1]);print(out.shape)
cv2.imwrite('field_s.jpg',cv2.resize(out,None,fx=.19,fy=.19,interpolation=cv2.INTER_AREA))
for nme,(x,y) in dict(hq=(2205,4270),hs=(4480,5640),ns=(1700,5500),ne=(8200,3000)).items(): cv2.imwrite(f'z_{nme}.jpg',out[max(0,y-540):y+540,max(0,x-800):x+800])
