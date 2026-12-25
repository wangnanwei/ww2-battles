"""Hexes and terrain of the Dachang map. Needs tmp/masks.npz and out/geo.json; writes out/cells.json and a check picture."""
import cv2,json,math,numpy as np
S0='/tmp/w_d/';S=320;R=S/math.sqrt(3);COLS,ROWS=31,36;K=1.28;LX,LY=60,250;OX,OY=S*.25,R*.55
FW,FH=COLS*S,math.ceil(OY+(ROWS-1)*R*1.5+R*.95)
cen=lambda c,r:(OX+S*(c+.5*(r&1)),OY+r*R*1.5);b2f=lambda x,y:((x-LX)*K,(y-LY)*K);f2b=lambda x,y:(LX+x/K,LY+y/K)
def cell(x,y):
    a,b=b2f(x,y);return min(((cen(c,r)[0]-a)**2+(cen(c,r)[1]-b)**2,c,r) for r in range(ROWS) for c in range(COLS))[1:]
nb=lambda a,b:math.dist(cen(*a),cen(*b))<S*1.05
Z=np.load(S0+'tmp/masks.npz');G=json.load(open(S0+'out/geo.json'));H,W=Z['vil'].shape;st=2
yy,xx=np.mgrid[0:H:st,0:W:st];fx,fy=(xx+.5-LX)*K,(yy+.5-LY)*K;best=np.full(fx.shape,1e18);own=np.full(fx.shape,-1,np.int32);r0=np.floor((fy-OY)/(1.5*R))
for dr in(0,1):
    r=r0+dr;ox=OX+S*.5*(r.astype(int)&1);c=np.round((fx-ox)/S);d=(ox+c*S-fx)**2+(OY+r*1.5*R-fy)**2;m=d<best;best[m]=d[m]
    ok=(r>=0)&(r<ROWS)&(c>=0)&(c<COLS)&(fx>=0)&(fx<FW)&(fy>=0)&(fy<FH);own[m]=np.where(ok,r*COLS+c,-1)[m]
n=COLS*ROWS;use=own>=0;area=np.bincount(own[use],minlength=n);fr=lambda k:np.bincount(own[use],Z[k][::st,::st][use].astype(float),n)/np.maximum(area,1)
vil,tb,city,con=fr('vil'),fr('tb'),fr('city'),fr('con')
cr=lambda o:(o%COLS,o//COLS)
def lens(q):
    q=np.array(q,float);out={};seq=[]
    for a,b in zip(q,q[1:]):
        l=np.hypot(*(b-a));k=max(1,int(l/4))
        for i in range(k):
            x,y=a+(b-a)*(i+.5)/k;i_,j=int(y)//st,int(x)//st
            if 0<=i_<own.shape[0] and 0<=j<own.shape[1] and own[i_,j]>=0:
                o=int(own[i_,j]);out[o]=out.get(o,0)+l/k*2
                if not seq or seq[-1]!=o:seq.append(o)
    return out,seq
def chain(q,mn=190):
    le,seq=lens(q);idx=[i for i,o in enumerate(seq) if le[o]>=mn];res=[]
    for a,b in zip(idx,idx[1:]+[None]):
        res.append(seq[a])
        if b is not None and not nb(cr(seq[a]),cr(seq[b])):res+=seq[a+1:b]
    return list(dict.fromkeys(res)),le
BIG=('蕰藻浜东段','苏州河西段','苏州河东段');big={};small={};rl=np.zeros(n)
for k,v in G['wide'].items():
    ch,le=chain(v['line'],150 if k in BIG else 190)
    for o in ch:(big if k in BIG else small).setdefault(o,[]).append(k)
    if k not in BIG:
        for o,l in le.items():rl[o]+=l
road=set();dalu=set();path=set()
for q in G['motor'].values():road|=set(chain(q)[0])
for q in G['solid'].values():dalu|=set(chain(q)[0])
for q in G['path'].values():path|=set(chain(q)[0])
import sys
VT=float(sys.argv[1]) if len(sys.argv)>1 else .075
def cross():        # cells where a road goes over a great creek
    out={}
    for rn in BIG:
        q=np.array(G['wide'][rn]['line'])
        for n_,l in [*G['motor'].items(),*G['solid'].items()]:
            l=np.array(l)
            for a,b in zip(l,l[1:]):
                for c,d in zip(q,q[1:]):
                    if max(a[0],b[0])<min(c[0],d[0]) or max(c[0],d[0])<min(a[0],b[0]) or max(a[1],b[1])<min(c[1],d[1]) or max(c[1],d[1])<min(a[1],b[1]):continue
                    u,v=b-a,d-c;z=u[0]*v[1]-u[1]*v[0]
                    if abs(z)<1e-6:continue
                    e=c-a;t=(e[0]*v[1]-e[1]*v[0])/z;w=(e[0]*u[1]-e[1]*u[0])/z
                    if 0<=t<=1 and 0<=w<=1:
                        x,y=a+u*t;o=own[int(y)//st,int(x)//st]
                        if o>=0:out[int(o)]=(n_,rn,int(x),int(y))
    return out
bridge=cross();print('bridges',[(cr(o),v) for o,v in bridge.items()])
T=[]
for o in range(n):
    if con[o]>.5 and o not in big:t='X'
    elif o in bridge:t='Q'
    elif o in big:t='W'
    elif tb[o]>.06:t='T'
    elif city[o]>.5:t='L'
    elif o in road:t='R'
    elif o in dalu:t='D'
    elif vil[o]>=VT and not(o in small and vil[o]<VT*1.6):t='V'
    elif o in small and rl[o]>=300:t='C'
    elif vil[o]>=VT:t='V'
    else:t='A'
    T.append(t)
for x,y in((2130,1750),(3090,1865),(2620,2270)):        # villages the histories name, however few houses the old map shows
    c,r=cell(x,y);assert T[r*COLS+c] in 'AC';T[r*COLS+c]='V'
T[29*COLS+28]='L'         # the north bank with the Sihang warehouse; the creek itself fills the cells beside and below
T[26*COLS+21]='R'         # Zhongshan Road squeezes between the railway and the creek here
rows=[''.join(T[r*COLS:(r+1)*COLS]) for r in range(ROWS)]
if __name__=='__main__':
    from collections import Counter
    print({k:'%d %.0f%%'%(v,v*100/n) for k,v in Counter(T).items()});print('\n'.join('%2d %s%s'%(i,' ' if i&1 else '',' '.join(r)) for i,r in enumerate(rows)))
    json.dump({'terrain':rows,'origin':[OX,OY],'size':[FW,FH],'cols':COLS,'rows':ROWS,'left_top':[LX,LY],'k':K,'bridges':[[*cr(o),*v] for o,v in bridge.items()],'path':sorted(map(cr,path))},open(S0+'out/cells.json','w'))
    b=cv2.imread(S0+'tmp/both.png');s=.225;o=cv2.resize(b,None,fx=s,fy=s,interpolation=cv2.INTER_AREA);v=o.copy()
    COL={'X':(150,150,220),'W':(200,120,30),'T':(120,0,150),'Q':(0,255,255),'L':(90,90,200),'R':(0,0,230),'D':(0,150,0),'V':(0,140,255),'C':(230,190,60),'A':(235,240,240)}
    for r in range(ROWS):
        for c in range(COLS):
            x,y=f2b(*cen(c,r));p=np.array([(s*(x+R/K*math.sin(math.radians(60*i))),s*(y+R/K*math.cos(math.radians(60*i)))) for i in range(6)],np.int32)
            cv2.fillPoly(v,[p],COL[rows[r][c]]);cv2.polylines(o,[p],True,(120,120,120),1)
            if r%2==0 and c%2==0:cv2.putText(v,f'{c},{r}',(int(s*x)-14,int(s*y)+4),0,.3,(0,0,0),1)
    o=cv2.addWeighted(o,.55,v,.45,0);cv2.imwrite(S0+'tmp/cells.jpg',o)
    # both sides of a great creek must only be joined at bridges
    pas=lambda c,r:rows[r][c] not in 'WX'
    seen={};k=0
    for r in range(ROWS):
        for c in range(COLS):
            if (c,r) in seen or not pas(c,r) or rows[r][c]=='Q':continue
            k+=1;st_=[(c,r)];seen[c,r]=k
            while st_:
                a,b=st_.pop()
                for x in range(max(0,a-1),min(COLS,a+2)):
                    for y in range(max(0,b-1),min(ROWS,b+2)):
                        if (x,y) not in seen and nb((a,b),(x,y)) and pas(x,y) and rows[y][x]!='Q':seen[x,y]=k;st_.append((x,y))
    print('parts',Counter(seen.values()));print({k:[q for q in seen if seen[q]==k][:3] for k in set(seen.values())})
