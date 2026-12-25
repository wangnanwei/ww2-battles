"""合成 geo.json(第一版同样的键，另加几个新键)。坐标=底图像素(1像素2米)。"""
import json,sys
from vec import *          # rm E cl op holes graph 与第一版相同
from geo_c import contours
import way
S='/tmp/w_map2/';H,W=6750,8000
T=json.load(open(S+'tmp/trace.json'));I=lambda q:[np.round(np.array(q)).astype(np.int32)]
def lines(ls,w,m=None):
    m=np.zeros((H,W),np.uint8) if m is None else m
    for q in ls: cv2.polylines(m,I(q),False,1,w)
    return m
def fill(ps):
    m=np.zeros((H,W),np.uint8)
    for p in ps: cv2.fillPoly(m,I(p),1)
    return m>0
L=lambda k:[v['line'] for v in T[k].values()]
river=way.OUTER+[(8020,-20)];tidal=way.OUTER[:way.OUTER.index((5970,1108))+1]+way.INNER[::-1]
dk=T['solid']['江堤路']['line'];dk=[p for p in dk if p[0]>5975];tidal2=[p for p in way.OUTER if p[0]>=5970]+dk[::-1]
sea=fill([river]);beach=fill([tidal,tidal2])&~sea
motor=lines(L('motor'),17);solid=lines(L('solid'),9);dike=lines([T['solid']['江堤路']['line'],*way.DIKE],34)
town=fill(way.TOWN.values())
V=np.load(S+'tmp/vill.npz');sl=V['slash'];q=V['q'].astype(np.float32);ink=V['ink'];bl=V['bl'];del V
text=np.load(S+'tmp/text.npy');wat=np.load(S+'tmp/water0.npy')
# ---- 村庄：文字分类器认为不是字的排线块
pt=cv2.resize(np.load(S+'tmp/ptext.npy'),(W,H),interpolation=cv2.INTER_LINEAR)
no=(motor>0)|sea|(lines(L('solid')[1:],7)>0)
tick=lines([[p for p in T['wide']['马路塘西段']['line'] if p[0]>4830]+[(5195,4410),(5205,4500)],[p for p in T['wide']['马路塘东段']['line'] if 6440<p[0]<7245 and not(p[0]>7195 and p[1]<4125)],[(6520,4430),(6525,4505)]],52)>0
dkz=(dike>0)
band=lines([T['solid']['江堤路']['line']],25)>0   # 江堤两侧的短线符号，不是房子
vis=(bl|sl)&~no&~town&~band;seed=vis&(pt<=.5);seed=op(seed,3)
k,l,s,_=cv2.connectedComponentsWithStats(seed.astype(np.uint8),connectivity=8);A=s[:,4].astype(float)
f=lambda m:np.bincount(l[m],minlength=k)/np.maximum(A,1)
fs,ft,fd,fk,fw=f(sl),f(text),f(dkz),f(tick),f(wat);el=np.maximum(s[:,2],s[:,3])*7.
ok=(A>=95)&(ft<.5)&(fw<.5)&(fk<.4)&~((fd>.6)&(fs<.3))&~((fs<.05)&(A<260));ok[0]=False
vil=ok[l];vil=cl(vil|(sl&(pt<=.62)&cv2.dilate(vil.astype(np.uint8),E(5)).astype(bool)&~no&~town),6)&~(motor>0)&~town&~sea&~text&~band
vil=holes(rm(op(vil,3),150),400);
k2,l2,s2,_=cv2.connectedComponentsWithStats(vil.astype(np.uint8));bad=0
for yy in range(1500,1523):
    for xx in range(6700,6728):
        if l2[yy,xx]: bad=l2[yy,xx]
if bad: vil[l2==bad]=False   # 江边“鎮塘河”的“河”字
print('村庄块',cv2.connectedComponents(vil.astype(np.uint8))[0]-1)
# ---- 集镇房屋块和街道
wide=np.zeros((H,W),np.uint8)
for v in T['wide'].values(): cv2.polylines(wide,I(v['line']),False,1,int(2*v['half']+3))
sm=lines(way.STREET,7)>0
tb=cl((ink&town),4);tb=holes(tb,80)&town&~(motor>0)&~(wide>0)&~sm;tb=rm(op(tb,3),80)
beachz=fill([tidal,tidal2])
# ---- 小河浜
cre=wat&~cv2.dilate(wide,E(4)).astype(bool)&~cv2.erode(vil.astype(np.uint8),E(4)).astype(bool)&~sea&~cv2.dilate(beachz.astype(np.uint8),E(5)).astype(bool)&~(town&(cv2.erode(cl(tb,3).astype(np.uint8),E(2))>0))
cre[:6]=0;cre[-6:]=0;cre[:,:6]=0;cre[:,-6:]=0
cre=rm(cl(cre,3),90)
G={'river':[[list(map(float,(min(max(x,0),W),min(max(y,0),H)))) for x,y in river]],'island':[]}
sk=[(p,w) for p,w in graph(cre,spur=14,eps=1.4) if cv2.arcLength(p[:,None].astype(np.float32),False)>16]
G['creek']=[[v['line'],v['half']] for v in T['wide'].values()]+[[np.round(p,1).tolist(),round(float(min(w,8)),1)] for p,w in sk]
G['street']=[[list(map(list,q)),4.0] for q in way.STREET]
G['main']=[]
G['hand']=L('motor');G['minor']=L('solid');G['rail']=[];G['park']={}
G['named']={k:v['line'] for k,v in T['motor'].items()}
G['block']=[np.round(p,1).tolist() for p in contours(tb,1.2,80)]
dense=op(vil&(q<-.1)&sl,3);dense=rm(dense,60)
G['village']=[np.round(p,1).tolist() for p in contours(vil,1.5,120)]
# 新加的键
G['dense']=[np.round(p,1).tolist() for p in contours(dense,1.2,60)]
G['tidal']=[[[float(max(0,min(W,x))),float(max(0,y))] for x,y in t] for t in(tidal,tidal2)]
G['dike']=[T['solid']['江堤路']['line']]+[list(map(list,q)) for q in way.DIKE]+[[p for p in T['wide']['马路塘西段']['line'] if p[0]>4830],[p for p in T['wide']['马路塘东段']['line'] if 6440<p[0]<7245]]
G['path']=L('path')
G['town']={k:[list(p) for p in v] for k,v in way.TOWN.items()}
G['wide_named']={k:{'line':v['line'],'half':v['half']} for k,v in T['wide'].items()}
G['minor_named']={k:v['line'] for k,v in T['solid'].items()}
G['path_named']={k:v['line'] for k,v in T['path'].items()}
hs=np.load(S+'tmp/vill.npz')['houses'];hz=cv2.dilate((vil|town).astype(np.uint8),E(12))>0;tx=(pt>.55)&bl|text
G['house']=[[round(float(x),1),round(float(y),1),int(w),int(h)] for x,y,w,h in hs if not tx[int(y),int(x)] and hz[int(y),int(x)] and not band[int(y),int(x)] and not motor[int(y),int(x)]]
br=[]
allw=np.concatenate([np.array(v['line'],np.float32) for v in T['wide'].values()])
for x,y,n in way.BRIDGE: d=round(float(np.hypot(*(np.array([x,y])-allw).T).min()*2));br.append({'at':[x,y],'name':n,'symbol':n!='林家桥','on':'宽河' if d<=30 or n in('马桥','顾家桥','周家桥','新水桥') else '岸边路跨支沟'})
G['bridge']=br
G['meta']={'说明':'坐标是 base.png 的像素，1像素=2米','origin_km':[79.0,121.5],'size':[W,H]}
json.dump(G,open(S+'out/geo.json','w'),ensure_ascii=False,separators=(',',':'))
np.savez_compressed(S+'tmp/masks.npz',sea=sea,beach=beach,vil=vil,town=town,tb=tb,wide=wide>0,creek=cre)
print({k:len(v) for k,v in G.items()});
