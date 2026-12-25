"""Draws the battlefield between Hangzhou Bay and Kunshan from out/geo.json and out/cells.json. Colours, houses, trees, water and grading are those of the
first three maps. Run in a folder that holds geo.json and cells.json."""
import json,math,random,cv2,numpy as np,cairocffi as C
random.seed(1937)
G=json.load(open('geo.json'));Q=json.load(open('cells.json'));K=Q['k'];LX,LY=Q['left_top'];W,H=Q['size'];S=320;R=S/math.sqrt(3);OX,OY=Q['origin'];T=Q['terrain'];COLS,ROWS=Q['cols'],Q['rows']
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
BIGN=('黄浦江','泖湖','吴淞江','青阳港');BW=66      # drawn a little wider than they were, so that they read as barriers
big=[simplify(f_(G['wide'][n]['line']),2.5) for n in BIGN];LK=[f_(p) for p in G['lakes']+[G['bay']]]
wide={n:simplify(f_(v['line']),2.5) for n,v in G['wide'].items() if n not in BIGN}
small=[]
for q,w in G['creek']:
    q=simplify(f_(q),2)
    if inside(q) and length(q)>60:small.append((q,w))
high=[simplify(f_(q),1.5) for q in G['motor'].values()];main=[];lanes=[simplify(f_(q),1.5) for q in G['path'].values()]
streets=[];rail=[simplify(f_(q),1.5) for q in G['rail'].values()];towns={n:f_(q) for n,q in G['town'].items()}
print('creeks',len(small))
h4,w4=H//4+1,W//4+1
def mk(polys=(),lines=(),w=1):
    m=np.zeros((h4,w4),np.uint8)
    for p in polys:cv2.fillPoly(m,[np.round(np.array(p)/4).astype(np.int32)],1)
    for l in lines:cv2.polylines(m,[np.round(np.array(l)/4).astype(np.int32)],False,1,w)
    return m
sea=mk(LK,big,int(BW/4)+1);beach=mk([],[f_(G['bay'])],34)&~sea
widem=mk([],wide.values(),10);smallm=mk([],[q for q,_ in small],2)
wat=sea|widem|smallm
roads=mk([],high,9)|mk([],main,7)|mk([],lanes,4)|mk([],rail,9)
# which cell every quarter pixel lies in, to draw what the rules say
yy,xx=np.mgrid[0:h4,0:w4].astype(np.float32)*4;q_=(xx-OX)/(S/math.sqrt(3))/math.sqrt(3)-(yy-OY)/R/3;r_=(yy-OY)/R*2/3;z=-q_-r_
a,b,d=np.round(q_),np.round(r_),np.round(z);da,db,dd=abs(a-q_),abs(b-r_),abs(d-z)
m=(da>db)&(da>dd);a=np.where(m,-b-d,a);m2=~m&(db>dd);b=np.where(m2,-a-d,b);rr=b.astype(int);cc=(a+(b-(rr&1))/2).astype(int);del q_,r_,z,d,da,db,dd,m,m2
ok=(rr>=0)&(rr<ROWS)&(cc>=0)&(cc<COLS);tm=np.array([[ord(x) for x in r] for r in T],np.uint8);cellt=np.where(ok,tm[rr.clip(0,ROWS-1),cc.clip(0,COLS-1)],0)
# the town as the rules have it: everything near its streets
town=mk(towns.values());cityp=mk([f_(p) for p in G['city']])
st=np.zeros_like(cityp);an=-.32
for k in range(-4000,4000,27):          # streets of the western suburbs: a plain grid, not a survey
    for a_ in(an,an+math.pi/2):
        nx,ny=-math.sin(a_)*k*(1 if a_==an else 1.6),math.cos(a_)*k*(1 if a_==an else 1.6);x0,y0=w4*.92+nx,h4*.25+ny;cv2.line(st,(int(x0-3000*math.cos(a_)),int(y0-3000*math.sin(a_))),(int(x0+3000*math.cos(a_)),int(y0+3000*math.sin(a_))),1,4)
blocks=cityp&~st&1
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
hard=sea|town|cityp|mk([],high+main+rail,4)|widem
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
for p in [f_(p) for p in G['city']]:fillp(p,'#dfd3b0',.6)
# ---- small creeks
for q,w in small:stroke(q,8.5+w*.35,'#857a55',.45,True)
for q,w in small:stroke(q,3.6+w*.45,'#5c838b',.95,True)
# ---- footpaths; the rivers, drawn wider than they were, cover those on their banks
B1,B2='#8f8159','#e9dfc0'
for q in lanes:stroke(q,9,B1,.55)
for q in lanes:stroke(q,5,'#ddd1a8',.95)
# ---- wide rivers
for q in wide.values():stroke(q,46,'#7b6f4c',.75,True)
for q in wide.values():stroke(q,39,'#b2a47a',.9,True)
for q in wide.values():stroke(q,30,'#4f7884',1,True)
for q in wide.values():stroke(q,11,'#6b929a',.5,True)
# ---- the two great creeks
for p in LK:path(p,True);c.set_source_rgba(*rgb('#7b6f55'),1);c.set_line_width(30);c.stroke()
q=f_(G['bay']);q=q+[q[0]];stroke([(x-14,y-12) for x,y in q],150,'#c9b98f',.9,True);stroke(q,110,'#b7ab8b',.95,True)
for p in LK:path(p,True);c.set_source_rgba(*rgb('#b8aa84'),1);c.set_line_width(16);c.stroke()
for q in big:stroke(q,BW+26,'#7b6f55',1,True)
for q in big:stroke(q,BW+14,'#b8aa84',.95,True)
for q in big:stroke(q,BW,'#4d7885',1,True)
for p in LK:fillp(p,'#4d7885')
# ---- roads
for l,w in((streets,13),(main,16),(high,27)):
    for q in l:stroke(q,w+8,B1,.8,True)
for l,w in((streets,13),(main,16),(high,27)):
    for q in l:stroke(q,w,B2,1,True)
for q in high:stroke(q,3,'#c9bb92',.9,True)
def ties(q,step=13,l=22):
    c.set_line_cap(C.LINE_CAP_BUTT);c.set_source_rgba(*rgb('#4a3b28'),.95);c.set_line_width(5);d=0
    for a,b in zip(q[:-1],q[1:]):
        a=np.array(a);b=np.array(b);n=np.hypot(*(b-a))
        if n<.5:continue
        u=(b-a)/n;t=d
        while t<n:p=a+u*t;c.move_to(p[0]-u[1]*l/2,p[1]+u[0]*l/2);c.line_to(p[0]+u[1]*l/2,p[1]-u[0]*l/2);t+=step
        d=t-n
    c.stroke();c.set_line_cap(C.LINE_CAP_ROUND)
# ---- bridges: wherever a road that is drawn crosses a wide river, and those marked on the old map
def bridge(x,y,a,l,w):
    poly([(u+4,v+5) for u,v in rot(x,y,l,w+8,a)],'#2c3a3a',.45);poly(rot(x,y,l,w+8,a),'#5f4f38');poly(rot(x,y,l,w,a),'#b7a37c');ca,sa=math.cos(a),math.sin(a)
    for k in range(-int(l//14),int(l//14)+1):poly(rot(x+ca*k*7,y+sa*k*7,1.5,w,a),'#7d6b4b',.8)
def cross(p,p2,q,q2):
    a=(p2[0]-p[0],p2[1]-p[1]);b=(q2[0]-q[0],q2[1]-q[1]);d=a[0]*b[1]-a[1]*b[0]
    if abs(d)<1e-6:return None
    e=(q[0]-p[0],q[1]-p[1]);t=(e[0]*b[1]-e[1]*b[0])/d;u=(e[0]*a[1]-e[1]*a[0])/d
    return (p[0]+a[0]*t,p[1]+a[1]*t,abs(math.sin(math.atan2(a[1],a[0])-math.atan2(b[1],b[0])))) if 0<=t<=1 and 0<=u<=1 else None
done=[];rivers=list(wide.values())
def span(ways,w,l0=44,far_=70):
    for l in ways:
        for p,n in zip(l,l[1:]):
            for q in rivers:
                for q1,q2 in zip(q,q[1:]):
                    if max(p[0],n[0])<min(q1[0],q2[0]) or min(p[0],n[0])>max(q1[0],q2[0]) or max(p[1],n[1])<min(q1[1],q2[1]) or min(p[1],n[1])>max(q1[1],q2[1]):continue
                    x=cross(p,n,q1,q2)
                    if x and x[2]>.55 and all(math.dist(x[:2],o)>far_ for o in done) and all(math.dist(x[:2],center(*Q['bridges'][k]))>260 for k in('米市渡','得胜港','闵行渡')):
                        done.append(x[:2]);bridge(x[0],x[1],math.atan2(n[1]-p[1],n[0]-p[0]),min(l0*2,l0/max(.5,x[2])),w)
span(high,27);span(rail,24);small_=len(done);rivers=big;span(high,27,BW+22,150);span(main,17,BW+22,150);span(rail,24,BW+22,60)
for k in('米市渡','得胜港','闵行渡'):          # ferries: a landing on both banks and boats
    x,y=center(*Q['bridges'][k]);l=[q for q in big[0]];p=min(((math.dist((x,y),(a[0]+(b[0]-a[0])*t/20,a[1]+(b[1]-a[1])*t/20)),(a[0]+(b[0]-a[0])*t/20,a[1]+(b[1]-a[1])*t/20),math.atan2(b[1]-a[1],b[0]-a[0])) for a,b in zip(l,l[1:]) for t in range(21)));(px,py),a_=p[1],p[2]
    nx,ny=-math.sin(a_),math.cos(a_)
    for s_ in(1,-1):poly(rot(px+nx*s_*(BW/2+6),py+ny*s_*(BW/2+6),20,44,a_),'#8a7350')
    for dx,dy in((-22,-12),(14,4),(40,-16),(-48,10)):
        u,v=px+dx,py+dy;c.save();c.translate(u,v);c.rotate(a_+.15);c.move_to(-17,0);c.curve_to(-9,-7,9,-7,18,0);c.curve_to(9,7,-9,7,-17,0);c.set_source_rgb(*rgb('#4c3d29'));c.fill();c.rectangle(-6,-3.6,10,7.2);c.set_source_rgb(*rgb('#8f7a52'));c.fill();c.restore()
print('bridges',small_,len(done)-small_,[(round(x),round(y)) for x,y in done[small_:]])
for q in rail:stroke(q,30,'#968a68',.9);ties(q);stroke(q,15,'#1f1c18');stroke(q,10,'#968a68')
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
# towns: whole blocks as the old map has them
tm_=cv2.dilate(town,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(11,11)))
for m,o in comps(tm_&~bad&1,12):tot+=place(m,angle(m) if m.size<40000 else -.25,.95,off=o)
seg=blocks&~bad&1
for m,o in comps(seg,14):tot+=place(m,angle(m) if m.size<3000 else -.32,.95,off=o)
# villages where the old map has them, a little larger than life; more of them where the rules say village
ker=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9));tm0=cv2.dilate(town,np.ones((13,13),np.uint8));rv=random.Random(11);vil=np.zeros_like(sea)         # hamlets: a few everywhere, the sheet at 1:250000 does not show them all
for _ in range(2600):
    x,y=rv.random()*w4,rv.random()*h4
    if not wat[int(y),int(x)]:cv2.ellipse(vil,(int(x),int(y)),(rv.randint(6,13),rv.randint(4,8)),rv.uniform(-30,30),0,360,1,-1)
one=cv2.dilate(vil,ker);two=cv2.dilate(vil,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(19,19)))
vm=np.where(cellt==ord('V'),two,np.where(np.isin(cellt,[ord('D'),ord('R'),ord('B')]),one,cv2.morphologyEx(vil,cv2.MORPH_OPEN,np.ones((3,3),np.uint8)))).astype(np.uint8)&(tm0==0)&(blocks==0)
add=np.zeros_like(vm);rn=random.Random(7)
for r in range(ROWS):
    for q in range(COLS):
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
    p=.04 if town[i,j] or cityp[i,j] else .48 if near[i,j] else .13 if bank[i,j] else .03 if smallm[i,j] else .010
    if random.random()<p:tree(x,y,random.uniform(7,12),BAM if near[i,j] and random.random()<.5 else ('#6f8150','#8d9e68'))
for r_i in range(ROWS):
    for q_i in range(COLS):
        if T[r_i][q_i]=='H':          # the wooded hills of Sheshan
            x0,y0=center(q_i,r_i)
            for k in range(330):
                a_=random.uniform(0,6.28);d_=random.random()**.7*105;h_=(k%3-1)*78;tree(x0+h_+math.cos(a_)*d_*.8,y0-h_*.55+math.sin(a_)*d_*.5,random.uniform(8,14),('#5c7040','#7f9258'))
# ---- water lines
for _ in range(60000):
    x,y=random.random()*W,random.random()*H;i,j=int(y/4),int(x/4);w=random.uniform(18,48)
    if not sea[i,j] or not sea[i,min(w4-1,int((x+w)/4))]:continue
    c.move_to(x,y);c.curve_to(x+w/6,y-6,x+w/3,y-6,x+w/2,y);c.curve_to(x+w*2/3,y+6,x+w*5/6,y+6,x+w,y);c.set_source_rgba(*rgb('#a9c8cb'),random.uniform(.15,.42));c.set_line_width(2.4);c.stroke()
s.flush()
im=np.frombuffer(s.get_data(),np.uint8).reshape(H,s.get_stride()//4,4)[:,:W,:3].copy()
d=cv2.GaussianBlur(np.clip(cv2.distanceTransform(sea,cv2.DIST_L2,3)/12,0,1),(0,0),5)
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
for nme,x,y in(('songjiang',1180,1860),('kunshan',330,260),('baihe',860,640),('jinshanwei',1500,3000),('qingpu',712,1184),('lake',300,1300),('city',1880,900)):
    x,y=map(int,f_([(x,y)])[0]);x=min(max(x,800),W-800);y=min(max(y,540),H-540);cv2.imwrite(f'z_{nme}.jpg',out[y-540:y+540,x-800:x+800])
