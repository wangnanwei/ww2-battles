import cv2,json,math,numpy as np,sys
sys.path.insert(0,'/tmp/w');from hand import NAMED,MAIN
K=2.63048*.8;O='/home/claude/proj/battles/shanghai_1937/';im=cv2.imread('/tmp/w/field.png');H,W=im.shape[:2]
half=cv2.resize(im,(W//2,H//2),interpolation=cv2.INTER_AREA);n=0
for tag,a in(('a',im),('b',half)):
    h,w=a.shape[:2]
    for j in range(math.ceil(h/1024)):
        for i in range(math.ceil(w/1024)):
            cv2.imwrite(f'{O}map/{tag}_{i}_{j}.webp',a[j*1024:j*1024+1032,i*1024:i*1024+1032],[cv2.IMWRITE_WEBP_QUALITY,92]);n+=1
river,city,parks,roads,wat=np.load('/tmp/w/masks.npy')
h4,w4=river.shape
def poly(ps):
    m=np.zeros((h4,w4),np.uint8);cv2.fillPoly(m,[np.round(np.array(p)*K/4).astype(np.int32) for p in ps],1);return m
G=json.load(open('/tmp/w/geo.json'))
FORB=[(735,2725),(930,2650),(1005,2760),(1019,2833),(1012,2985),(1080,2960),(1113,2934),(1234,2910),(1370,2990),(1330,3100),(1300,3300),(1400,3500),(1040,3560),(990,3856),(-20,3856),(-20,3120),(130,3140),(300,2960),(500,3080),(735,2990)]
forb=poly([FORB]);old=poly([[(1040,3560),(1400,3440),(1560,3700),(1690,3856),(1000,3856)]])
org=cv2.resize(np.load('/tmp/w/m2.npz')['org'].astype(np.uint8),(w4,h4),interpolation=cv2.INTER_AREA)
fac=org&(river==0)
main=np.zeros((h4,w4),np.uint8)
for q in G['hand']+[q for q,_ in G['main']]: cv2.polylines(main,[np.round(np.array(q)*K/4).astype(np.int32)],False,1,3)
COLS,ROWS=31,29;S=320;R=S/math.sqrt(3);X0,Y0=0,R*.55
def center(c,r): return X0+S*(c+.5*(r&1))+S*.25,Y0+r*R*1.5
yy,xx=np.mgrid[0:h4,0:w4];px,py=xx*4,yy*4
ISL={(4,26),(6,26),(7,26),(8,26),(9,26),(9,27),(10,26),(10,27),(11,26),(11,27),(12,26)}   # sandbank in the river
rows=[];cnt={}
FORCE={(0,23):'X',(10,21):'L'}
def cell(x,y):
    b=None
    for r in range(ROWS):
        for c in range(COLS):
            cx,cy=center(c,r);d=(cx-x)**2+(cy-y)**2
            if b is None or d<b[0]: b=(d,c,r)
    return b[1],b[2]
P=json.load(open('/tmp/w/places.json'))
for p in P:
    x,y=p['scan'];p['pos']=[round(x*K,1),round(y*K,1)];p['cell']=list(cell(x*K,y*K))
    if p.get('terrain'): FORCE[tuple(p['cell'])]=p['terrain']
for r in range(ROWS):
    s=''
    for c in range(COLS):
        cx,cy=center(c,r);i0,i1=max(0,int((cy-R)/4)),min(h4,int((cy+R)/4)+1);j0,j1=max(0,int((cx-S/2)/4)),min(w4,int((cx+S/2)/4)+1)
        dx=np.abs(px[i0:i1,j0:j1]-cx);dy=np.abs(py[i0:i1,j0:j1]-cy);m=(dx<=S/2)&(dy<=R-dx/math.sqrt(3))
        f=lambda a:float(a[i0:i1,j0:j1][m].mean()) if m.any() else 0
        near=(dx**2+dy**2)<100**2;mr=bool(main[i0:i1,j0:j1][near].any())
        if (c,r) in FORCE:t=FORCE[(c,r)]
        elif f(river)>.5:t='W'
        elif f(forb)>.45:t='X'
        elif f(river)>.28 and cy>5800 and cx<3200:t='W'
        elif f(fac)>.16:t='F'
        elif f(city)>.35:t='L'
        elif f(parks)>.4:t='O'
        elif mr:t='R'
        else:t='A'
        if 4<=r<=13 and c>=26 and t not in 'WX': t='N' if c<=28 and t!='W' and cx<8900 and (r,c) in ISL else t
        s+=t;cnt[t]=cnt.get(t,0)+1
    rows.append(s)
print(cnt);print('\n'.join(rows))
def lab(q):
    q=[np.array(p)*K for p in q];L=[np.hypot(*(b-a)) for a,b in zip(q,q[1:])];T=sum(L);out=[];k=max(1,round(T/1500))
    for i in range(k):
        d=T*(i+.5)/k
        for a,b,l in zip(q,q[1:],L):
            if d<=l:
                p=a+(b-a)*d/l;an=math.atan2(*(b-a)[::-1]);
                if an>math.pi/2:an-=math.pi
                if an<=-math.pi/2:an+=math.pi
                out.append([round(p[0]),round(p[1]),round(an,3)]);break
            d-=l
    return out
roadsN={k:v for k,v in NAMED.items() if k[0]!='_'};roadsN['水电路']=MAIN[0];roadsN['中山路']=[q for q in MAIN if tuple(q[0])==(1090,1000)][0][6:];roadsN['黄兴路']=MAIN[19] if False else [(2468,701),(2506,939),(2551,1131),(2602,1335),(2687,1500)]
SRC={'四川北路':'推定'}
json.dump({'名称':'淞沪会战：市区攻坚','底图':'1937年《大上海新地图》，1:20000，斯坦福大学收藏，公有领域','底图网址':'https://purl.stanford.edu/cb341wy2516',
'size':[W,H],'cols':COLS,'rows':ROWS,'hex':S,'origin':[X0+S*.25,Y0],'meters_per_hex':400,'terrain':rows,'places':[{k:v for k,v in p.items() if k not in('scan','terrain')} for p in P],
'roads':[{'name':k,'at':lab(v)} for k,v in roadsN.items()],'forbidden':[[round(x*K),round(y*K)] for x,y in FORB]},open(O+'map.json','w'),ensure_ascii=False,indent=1)
