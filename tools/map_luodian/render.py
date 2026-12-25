"""Draws the battlefield of Luodian from geo.json and cells.json. Colours, houses, trees, water and grading are those of the
first map (tools/map/render.py). Run in a folder that holds geo.json, grid.json, places.json and cells.json."""
import json,math,random,cv2,numpy as np,cairocffi as C
random.seed(1937)
G=json.load(open('geo.json'));Q=json.load(open('grid.json'));CE=json.load(open('cells.json'))
K=Q['base_to_field']['k'];LX,LY=Q['base_to_field']['left_top_base_px'];W,H=Q['size'];S=320;R=S/math.sqrt(3);OX,OY=Q['origin'];T=CE['terrain']
f_=lambda q:[((x-LX)*K,(y-LY)*K) for x,y in q]
def center(c,r):return OX+S*(c+.5*(r&1)),OY+R*1.5*r
s=C.ImageSurface(C.FORMAT_RGB24,W,H);c=C.Context(s)
def rgb(h):return tuple(int(h[i:i+2],16)/255 for i in(1,3,5))
def path(q,close=False,smooth=False):
    c.move_to(*q[0])
    if smooth and len(q)>2:
        p=[q[0]]+q+[q[-1]]
        for i in range(1,len(p)-2):
            a,b,d,e=p[i-1],p[i],p[i+1],p[i+2];t=6.5
            c.curve_to(b[0]+(d[0]-a[0])/t,b[1]+(d[1]-a[1])/t,d[0]-(e[0]-b[0])/t,d[1]-(e[1]-b[1])/t,*d)
    else:
        for x in q[1:]:c.line_to(*x)
    if close:c.close_path()
def stroke(q,w,col,o=1,smooth=False,dash=None):
    path(q,smooth=smooth);c.set_source_rgba(*rgb(col),o);c.set_line_width(w);c.set_dash(dash or []);c.stroke();c.set_dash([])
def fillp(q,col,o=1):path(q,True);c.set_source_rgba(*rgb(col),o);c.fill()
c.set_line_cap(C.LINE_CAP_ROUND);c.set_line_join(C.LINE_JOIN_ROUND)
def simplify(q,e):
    a=cv2.approxPolyDP(np.array(q,np.float32).reshape(-1,1,2),e,False).reshape(-1,2);return [tuple(map(float,p)) for p in a]
inside=lambda q:any(-60<x<W+60 and -60<y<H+60 for x,y in q)
length=lambda q:sum(math.dist(a,b) for a,b in zip(q,q[1:]))
# ---- the lines
river=[f_(p) for p in G['river']];tidal=[f_(p) for p in G['tidal']]
wide={n:simplify(f_(v['line']),2.5) for n,v in G['wide_named'].items()}
nw=len(G['wide_named']);small=[]
for q,w in G['creek'][nw:]:
    q=simplify(f_(q),2)
    if inside(q) and length(q)>110:small.append((q,w))
high=[simplify(f_(q),1.5) for q in G['named'].values()]
MN=G['minor_named']|G['path_named']
main=[simplify(f_(MN[n]),1.5) for n in CE['roads']]
lanes=[simplify(f_(q),1.5) for n,q in MN.items() if n not in CE['roads']]
streets=[f_(q) for q,_ in G['street']]
dike=simplify(f_(MN['江堤路']),1.5);spurs=[simplify(f_(q),1.5) for q in G['dike'][1:] if q[0][1]<2600]      # those by the river; inland ones only confuse
towns={n:f_(q) for n,q in G['town'].items()}
print('creeks',len(small),'dike parts',len(G['dike']))
h4,w4=H//4+1,W//4+1
def mk(polys=(),lines=(),w=1):
    m=np.zeros((h4,w4),np.uint8)
    for p in polys:cv2.fillPoly(m,[np.round(np.array(p)/4).astype(np.int32)],1)
    for l in lines:cv2.polylines(m,[np.round(np.array(l)/4).astype(np.int32)],False,1,w)
    return m
sea=mk(river);beach=mk(tidal)&(sea==0)
widem=mk([],wide.values(),10);smallm=mk([],[q for q,_ in small],2)
wat=sea|widem|smallm
roads=mk([],high,9)|mk([],main,7)|mk([],lanes,4)|mk([],streets,5)|mk([],[dike],8)
# which cell every quarter pixel lies in, to draw what the rules say
yy,xx=np.mgrid[0:h4,0:w4].astype(np.float32)*4;q_=(xx-OX)/(S/math.sqrt(3))/math.sqrt(3)-(yy-OY)/R/3;r_=(yy-OY)/R*2/3;z=-q_-r_
a,b,d=np.round(q_),np.round(r_),np.round(z);da,db,dd=abs(a-q_),abs(b-r_),abs(d-z)
m=(da>db)&(da>dd);a=np.where(m,-b-d,a);m2=~m&(db>dd);b=np.where(m2,-a-d,b);rr=b.astype(int);cc=(a+(b-(rr&1))/2).astype(int);del q_,r_,z,d,da,db,dd,m,m2
ok=(rr>=0)&(rr<30)&(cc>=0)&(cc<31);tm=np.array([[ord(x) for x in r] for r in T],np.uint8);cellt=np.where(ok,tm[rr.clip(0,29),cc.clip(0,30)],0)
# the town as the rules have it: everything near its streets
town=mk(towns.values())|(mk([],streets,44)&np.isin(cellt,[ord('T')]))
# ---- ground
c.set_source_rgb(*rgb('#d3c498'));c.paint()
for _ in range(9000):
    x,y=random.random()*W,random.random()*H
    c.save();c.translate(x,y);c.scale(random.uniform(16,120),random.uniform(8,40));c.arc(0,0,1,0,7);c.restore();c.set_source_rgba(*rgb(random.choice(["#c9b986","#dccfa8","#cdbf90"])),.35);c.fill()
def rot(x,y,w,h,a):
    ca,sa=math.cos(a),math.sin(a);return [(x+u*ca-v*sa,y+u*sa+v*ca) for u,v in((-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2))]
def poly(p,col,o=1):
    c.move_to(*p[0]);[c.line_to(*t) for t in p[1:]];c.close_path();c.set_source_rgba(*rgb(col),o);c.fill()
# fields follow the creeks: direction of the nearest one
ang=np.zeros((H//64+2,W//64+2,2),np.float32)
for q,_ in small:
    for p,n in zip(q,q[1:]):
        an=2*math.atan2(n[1]-p[1],n[0]-p[0]);an=an if math.cos(an)>0 else an+math.pi  # rows across or along, never mixed
        i,j=int((p[1]+n[1])/128),int((p[0]+n[0])/128)
        if 0<=i<ang.shape[0] and 0<=j<ang.shape[1]:ang[i,j]+=np.array([math.cos(an),math.sin(an)])*math.dist(p,n)
ang=cv2.GaussianBlur(ang,(0,0),3.5)
wet=cv2.resize(np.random.default_rng(3).standard_normal((9,11)).astype(np.float32),(w4,h4),interpolation=cv2.INTER_CUBIC)
hard=sea|beach|town|mk([],high+main+[dike],4)|widem
COT=['#b3ac78','#c3b988','#a5a670','#cbbd8c','#adaa74','#bfae7c'];RICE=['#9da46c','#a8ad76','#8f9a66','#b1b27c','#98a270']
for _ in range(36000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4)
    if hard[i,j]:continue
    v=ang[int(y/64),int(x/64)];a=math.atan2(v[1],v[0])/2;rice=wet[i,j]+random.uniform(-.5,.5)>.1
    w,h=random.uniform(60,165),random.uniform(36,80);p=rot(x,y,w,h,a)
    if any(0<=int(v/4)<h4 and 0<=int(u/4)<w4 and hard[int(v/4),int(u/4)] for u,v in p):continue
    poly(p,random.choice(RICE if rice else COT),.5 if rice else .42);ca,sa=math.cos(a),math.sin(a)
    if rice:         # flooded plots with low banks
        path(p,True);c.set_source_rgba(*rgb('#d9cc9c'),.55);c.set_line_width(3);c.stroke()
        if random.random()<.35:poly(rot(x,y,w*.9,h*.82,a),'#7f9a94',.26)
    n=int(h//9);c.set_source_rgba(*rgb('#5f6a3e' if rice else '#6f6a44'),.13);c.set_line_width(1.6)
    for k in range(1,n):
        v=-h/2+k*h/n;c.move_to(x-w/2*ca-v*sa,y-w/2*sa+v*ca);c.line_to(x+w/2*ca-v*sa,y+w/2*sa+v*ca)
    c.stroke()
for p in towns.values():fillp(p,'#cbbb8e',.8)
for q in streets:stroke(q,170,'#cbbb8e',.28)
# ---- small creeks
for q,w in small:stroke(q,8.5+w*.35,'#857a55',.45,True)
for q,w in small:stroke(q,3.6+w*.45,'#5c838b',.95,True)
# ---- the shore: mud flat, reeds, water
for p in tidal:fillp(p,'#b5a67c',.95)
for p in tidal:
    path(p,True);c.set_source_rgba(*rgb('#8d8a5c'),.55);c.set_line_width(10);c.stroke()
for p in river:
    path(p,True);c.set_source_rgba(*rgb('#8f8463'),.9);c.set_line_width(34);c.stroke();path(p,True);c.set_source_rgba(*rgb('#c0b38c'),.8);c.set_line_width(16);c.stroke()
for p in river:path(p,True)
c.set_source_rgb(*rgb('#4d7885'));c.fill()
bi,bj=np.nonzero(beach)
for k in random.sample(range(len(bi)),min(len(bi),5200)):
    x,y=bj[k]*4+random.random()*4,bi[k]*4+random.random()*4
    for u in(-3,0,3):c.move_to(x+u,y);c.line_to(x+u*1.8,y-random.uniform(6,11))
    c.set_source_rgba(*rgb(random.choice(['#7d8250','#8f8a58','#6f7648'])),.6);c.set_line_width(1.7);c.stroke()
# ---- footpaths; the rivers, drawn wider than they were, cover those on their banks
B1,B2='#8f8159','#e9dfc0'
for q in lanes:stroke(q,9,B1,.55)
for q in lanes:stroke(q,5,'#ddd1a8',.95)
# ---- wide rivers
for q in wide.values():stroke(q,46,'#7b6f4c',.75,True)
for q in wide.values():stroke(q,39,'#b2a47a',.9,True)
for q in wide.values():stroke(q,30,'#4f7884',1,True)
for q in wide.values():stroke(q,11,'#6b929a',.5,True)
# ---- the dike: a raised bank with short strokes down its land side
for q,w in [(p,10) for p in spurs]+[(dike,24)]:
    stroke(q,w+13,'#75693f',.8);stroke(q,w+5,'#a89a64');stroke(q,w*.45,'#dccf9f')
    d=0
    for p,n in zip(q,q[1:]):
        l=math.dist(p,n)
        if l<1:continue
        ux,uy=(n[0]-p[0])/l,(n[1]-p[1])/l;t=d
        while t<l:
            for sg in(1,-1):
                x,y=p[0]+ux*t-uy*sg*w*.42,p[1]+uy*t+ux*sg*w*.42;c.move_to(x,y);c.line_to(x-uy*sg*w*.42,y+ux*sg*w*.42)
            t+=11
        d=t-l
    c.set_source_rgba(*rgb('#5f5533'),.55);c.set_line_width(2);c.stroke()
# ---- roads
for l,w in((streets,13),(main,16),(high,27)):
    for q in l:stroke(q,w+8,B1,.8)
for l,w in((streets,13),(main,16),(high,27)):
    for q in l:stroke(q,w,B2)
for q in high:stroke(q,3,'#c9bb92',.9)
# ---- bridges: wherever a road that is drawn crosses a wide river, and those marked on the old map
def bridge(x,y,a,l,w):
    poly([(u+4,v+5) for u,v in rot(x,y,l,w+8,a)],'#2c3a3a',.45);poly(rot(x,y,l,w+8,a),'#5f4f38');poly(rot(x,y,l,w,a),'#b7a37c');ca,sa=math.cos(a),math.sin(a)
    for k in range(-int(l//14),int(l//14)+1):poly(rot(x+ca*k*7,y+sa*k*7,1.5,w,a),'#7d6b4b',.8)
def cross(p,p2,q,q2):
    a=(p2[0]-p[0],p2[1]-p[1]);b=(q2[0]-q[0],q2[1]-q[1]);d=a[0]*b[1]-a[1]*b[0]
    if abs(d)<1e-6:return None
    e=(q[0]-p[0],q[1]-p[1]);t=(e[0]*b[1]-e[1]*b[0])/d;u=(e[0]*a[1]-e[1]*a[0])/d
    return (p[0]+a[0]*t,p[1]+a[1]*t,abs(math.sin(math.atan2(a[1],a[0])-math.atan2(b[1],b[0])))) if 0<=t<=1 and 0<=u<=1 else None
done=[]
def span(ways,w):
    for l in ways:
        for p,n in zip(l,l[1:]):
            for q in wide.values():
                for q1,q2 in zip(q,q[1:]):
                    if max(p[0],n[0])<min(q1[0],q2[0]) or min(p[0],n[0])>max(q1[0],q2[0]) or max(p[1],n[1])<min(q1[1],q2[1]) or min(p[1],n[1])>max(q1[1],q2[1]):continue
                    x=cross(p,n,q1,q2)
                    if x and x[2]>.55 and all(math.dist(x[:2],o)>70 for o in done):
                        done.append(x[:2]);bridge(x[0],x[1],math.atan2(n[1]-p[1],n[0]-p[0]),min(90,44/max(.5,x[2])),w)
span(high,27);span(main,17);span([dike],17)
n_=len(done);done=[d for d in done if min(math.dist(d,q) for l in streets for q in l)>200];span(streets,12)
print('bridges',n_,len(done))
pl=json.load(open('places.json'));pl=pl if isinstance(pl,list) else pl['places']
for p in pl:      # a place called after its bridge shows one
    if p['id']=='xiqianqiao':
        x,y=f_([p['scan']])[0];q,i=min(((q,i) for q in wide.values() for i in range(len(q)-1)),key=lambda t:math.dist((x,y),t[0][t[1]]));u,v=q[i],q[i+1];bridge(*u,math.atan2(v[1]-u[1],v[0]-u[0])+math.pi/2,56,15)
s.flush()
# ---- houses
RO=[('#8b6a55','#6f5242'),('#77797a','#5c5e60'),('#9a7257','#7b5843'),('#6d6f73','#54565b')];THATCH=[('#a08a5c','#7f6c45'),('#93805a','#73623f')]
def house(x,y,w,h,a,pal,sh=(4.5,5.5)):
    p=rot(x,y,w,h,a);poly([(u+sh[0],v+sh[1]) for u,v in p],'#4a3f2a',.42)
    up=[p[0],p[1],((p[1][0]+p[2][0])/2,(p[1][1]+p[2][1])/2),((p[0][0]+p[3][0])/2,(p[0][1]+p[3][1])/2)]
    lo=[up[3],up[2],p[2],p[3]];l,k=pal
    poly(up,l);poly(lo,k);c.move_to(*up[3]);c.line_to(*up[2]);c.set_source_rgba(*rgb('#c2ab8e'),.6);c.set_line_width(1.4);c.stroke()
    if random.random()<.25:poly(rot(x+w*.2*math.cos(a),y+w*.2*math.sin(a)-h*.2,3.5,4.5,a),'#3c332a')
bad=cv2.dilate(roads|sea|beach|widem,np.ones((3,3),np.uint8))|smallm
def place(mask,ang,dens,hh=(19,21),ww=(20,46),pitch=25,pal=RO,off=(0,0)):
    ys,xs=np.nonzero(mask)
    if len(xs)<12:return 0
    x0,y0=off;cx,cy=xs.mean()*4+x0,ys.mean()*4+y0;ca,sa=math.cos(ang),math.sin(ang)
    U=(xs*4+x0-cx)*ca+(ys*4+y0-cy)*sa;V=-(xs*4+x0-cx)*sa+(ys*4+y0-cy)*ca;mh,mw=mask.shape
    def ok(x,y):
        i,j=int((y-y0)/4),int((x-x0)/4);return 0<=i<mh and 0<=j<mw and mask[i,j]
    best=[]
    for ph in(.55,.8,1.05,1.3):
        L=[];v=V.min()+hh[0]*ph
        while v<V.max():
            u=U.min()+random.uniform(0,6)
            while u<U.max():
                w=random.uniform(*ww);h=random.uniform(*hh);m=u+w/2;x,y=cx+m*ca-v*sa,cy+m*sa+v*ca;p=rot(x,y,w*.92,h*.8,ang)
                if ok(x,y) and all(ok(*t) for t in p):
                    if random.random()<dens:L.append((x,y,w-2.5,h))
                    u+=w
                else:u+=6
            v+=pitch
        if len(L)>len(best):best=L
    for x,y,w,h in best:house(x,y,w,h,ang,random.choice(pal))
    return len(best)
def comps(m,mn):
    k,l,st,_=cv2.connectedComponentsWithStats(m,connectivity=4)
    for i in range(1,k):
        x,y,w,h,a=st[i]
        if a>=mn:yield (l[y:y+h,x:x+w]==i).astype(np.uint8),(x*4,y*4)
def angle(m):
    ct,_=cv2.findContours(m,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE);(_,(w,h),a)=cv2.minAreaRect(max(ct,key=cv2.contourArea))
    if w<h:a-=90
    a=(a+90)%180-90
    if abs(a)>50:a-=math.copysign(90,a)
    return math.radians(a)
tot=0
# towns: whole blocks along the streets
for m,o in comps(town&~bad&1,14):tot+=place(m,angle(m) if m.size<40000 else -.25,.93,off=o)
# villages where the old map has them, a little larger than life; more of them where the rules say village
ker=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9));vil=mk([f_(p) for p in G['village']+G['dense']])
one=cv2.dilate(vil,ker);two=cv2.dilate(vil,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(19,19)))
vm=np.where(cellt==ord('V'),two,np.where(np.isin(cellt,[ord('D'),ord('R'),ord('B')]),one,cv2.morphologyEx(vil,cv2.MORPH_OPEN,np.ones((3,3),np.uint8)))).astype(np.uint8)&(town==0)
add=np.zeros_like(vm);rn=random.Random(7)
for r in range(30):
    for q in range(31):
        if T[r][q]!='V':continue
        x,y=center(q,r);sel=vm[max(0,int(y/4)-38):int(y/4)+38,max(0,int(x/4)-34):int(x/4)+34]
        n=0
        while sel.sum()+add[max(0,int(y/4)-38):int(y/4)+38,max(0,int(x/4)-34):int(x/4)+34].sum()<1150 and n<14:      # every village cell shows one
            n+=1;u,v=x+rn.uniform(-85,85),y+rn.uniform(-90,90);i,j=int(v/4),int(u/4)
            if 8<i<h4-8 and 8<j<w4-8 and not bad[i,j]:cv2.ellipse(add,(j,i),(rn.randint(11,17),rn.randint(7,11)),rn.uniform(-25,25),0,360,1,-1)
vm|=add
for m,o in comps(vm&~bad&1,16):tot+=place(m,angle(m),.86,pal=RO+THATCH,off=o)
print('buildings',tot)
# ---- trees and bamboo
def tree(x,y,r,g=('#6f8150','#8d9e68')):
    for dx,dy,rr,cl,o in((r*.35,r*.45,r*1.05,'#4a3f2a',.32),(0,0,r,g[0],1),(-r*.3,-r*.3,r*.53,g[1],1)):c.arc(x+dx,y+dy,rr,0,7);c.set_source_rgba(*rgb(cl),o);c.fill()
BAM=('#7c8a4c','#a3ad68');near=cv2.dilate(vm,np.ones((13,13),np.uint8));bank=cv2.dilate(widem,np.ones((9,9),np.uint8));bt=cv2.dilate(roads|sea|widem|beach,np.ones((3,3),np.uint8))
for _ in range(70000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4)
    if bt[i,j]:continue
    p=.04 if town[i,j] else .48 if near[i,j] else .13 if bank[i,j] else .03 if smallm[i,j] else .010
    if random.random()<p:tree(x,y,random.uniform(7,12),BAM if near[i,j] and random.random()<.5 else ('#6f8150','#8d9e68'))
# ---- water lines on the Yangtze
for _ in range(9000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4);w=random.uniform(24,110)
    if not sea[i,j] or not sea[i,min(w4-1,int((x+w)/4))]:continue
    c.move_to(x,y);c.curve_to(x+w/6,y-6,x+w/3,y-6,x+w/2,y);c.curve_to(x+w*2/3,y+6,x+w*5/6,y+6,x+w,y);c.set_source_rgba(*rgb('#a9c8cb'),random.uniform(.15,.42));c.set_line_width(2.4);c.stroke()
s.flush()
im=np.frombuffer(s.get_data(),np.uint8).reshape(H,s.get_stride()//4,4)[:,:W,:3].copy()
d=cv2.GaussianBlur(np.clip(cv2.distanceTransform(sea,cv2.DIST_L2,3)/70,0,1),(0,0),5)
rg=np.random.default_rng(5)
def nz(q,k):return cv2.resize(rg.standard_normal((H//q+3,W//q+3)).astype(np.float32),(W,H),interpolation=cv2.INTER_CUBIC)*k
n=nz(160,.6);n+=nz(44,.5);n+=nz(11,.4);n+=nz(3,.35);n=.77+.05*n
out=np.empty_like(im);st=512;D=cv2.resize(d,(W,H));RM=cv2.resize(sea,(W,H),interpolation=cv2.INTER_NEAREST)
for y in range(0,H,st):
    a,b=max(0,y-16),min(H,y+st+16);f=im[a:b].astype(np.float32)/255;g=f.mean(2,keepdims=True);f=g+(f-g)*.55
    e=cv2.GaussianBlur(f.mean(2),(0,0),1.6);r=cv2.Sobel(e,cv2.CV_32F,1,0)+cv2.Sobel(e,cv2.CV_32F,0,1)
    f*=n[a:b,:,None];f-=(np.clip(r,-.6,.6)*.05)[...,None];f*=(1+RM[a:b]*(.10-.22*D[a:b]))[...,None]
    f*=np.array([.93,.975,1.0],np.float32);o=(f.clip(0,1)*255).astype(np.uint8);out[y:min(H,y+st)]=o[y-a:y-a+min(H,y+st)-y]
cv2.imwrite('field.png',out,[cv2.IMWRITE_PNG_COMPRESSION,1]);print(out.shape)
cv2.imwrite('field_s.jpg',cv2.resize(out,None,fx=.19,fy=.19,interpolation=cv2.INTER_AREA))
P={p['id']:p for p in json.load(open('places.json')) if p.get('pos')} if isinstance(json.load(open('places.json')),list) else {p['id']:p for p in json.load(open('places.json'))['places'] if p.get('pos')}
for nme in('luodian','chuanshazhen','yuepu','caowang'):
    x,y=map(int,P[nme]['pos']);x=min(max(x,800),W-800);y=min(max(y,540),H-540);cv2.imwrite(f'z_{nme}.jpg',out[y-540:y+540,x-800:x+800])
