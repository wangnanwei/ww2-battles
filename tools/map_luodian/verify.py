"""抽查图：地点、桥逐个放大；随机小块看村庄漏认/误认；接缝未配对的线"""
import cv2,json,numpy as np
S='/tmp/w_map2/';b=cv2.imread(S+'out/base.png');G=json.load(open(S+'out/geo.json'))
def sheet(items,h,z,cols,out,im=b):
    c=[]
    for n,(x,y,t) in enumerate(items):
        p=cv2.copyMakeBorder(im,h,h,h,h,cv2.BORDER_CONSTANT,value=(255,255,255))[y:y+2*h,x:x+2*h];p=cv2.resize(p,None,fx=z,fy=z,interpolation=cv2.INTER_CUBIC)
        m=p.shape[0]//2;cv2.circle(p,(m,m),9,(0,0,255),2);cv2.putText(p,t,(4,18),0,.55,(0,0,255),2);cv2.rectangle(p,(0,0),(p.shape[1]-1,p.shape[0]-1),(0,0,0),1);c.append(p)
    while len(c)%cols: c.append(np.full_like(c[0],255))
    cv2.imwrite(out,np.vstack([np.hstack(c[i:i+cols]) for i in range(0,len(c),cols)]))
P=[p for p in json.load(open(S+'out/places.json')) if 'scan' in p and p['kind']!='河']
sheet([(*p['scan'],p['id']) for p in P],110,1.45,6,S+'tmp/vp.png')
sheet([(*q['at'],str(i)+' '+str(q['at'])) for i,q in enumerate(G['bridge'])],45,3.3,7,S+'tmp/vb.png')
rng=np.random.default_rng(7);o=b.copy()
for q in G['village']: cv2.polylines(o,[np.round(np.array(q)).astype(np.int32)],True,(0,0,255),2)
R=[]
while len(R)<9:
    x,y=int(rng.integers(300,7700)),int(rng.integers(300,6400))
    if y>(x-3900)*.5+300 or x<3800: R.append((x,y,str(len(R)+1)))
print(R);sheet(R,300,1.05,3,S+'tmp/vv.png',o)
