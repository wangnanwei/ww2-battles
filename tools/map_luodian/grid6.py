"""六角格与地形初判。几何和第一版 export.py 相同：尖顶六角，S=320战场像素=500米，中心 = origin + (S*(c+.5*(r&1)), r*1.5R)"""
import cv2,json,math,numpy as np,sys
S0='/tmp/w_map2/';sys.path.insert(0,S0+'tools')
from places import P
S=320;R=S/math.sqrt(3);COLS,ROWS=31,30;M=500/S;K=2/M          # K：1底图像素=1.28战场像素
XL,YT=137.5,90.6                                              # 战场图左上角在底图上的位置(像素)
OX,OY=S*.25,R*.55                                             # 第一格中心(战场像素)，与第一版相同
FW,FH=COLS*S,math.ceil(OY+(ROWS-1)*R*1.5+R*.95)
f2b=lambda x,y:(XL+x/K,YT+y/K);b2f=lambda x,y:((x-XL)*K,(y-YT)*K)
cen=lambda c,r:(OX+S*(c+.5*(r&1)),OY+r*R*1.5)
def cell(x,y):   # 底图像素->格
    fx,fy=b2f(x,y);return min(((cen(c,r)[0]-fx)**2+(cen(c,r)[1]-fy)**2,c,r) for r in range(ROWS) for c in range(COLS))[1:]
def nb(a,b):
    (c,r),(d,s)=a,b
    if a==b: return True
    return math.hypot(cen(c,r)[0]-cen(d,s)[0],cen(c,r)[1]-cen(d,s)[1])<S*1.05
def main():
    Z=np.load(S0+'tmp/masks.npz');H,W=Z['sea'].shape;st=2
    yy,xx=np.mgrid[0:H:st,0:W:st];fx,fy=(xx+.5-XL)*K,(yy+.5-YT)*K
    # 每个像素属于哪一格：先估行，再比较
    best=np.full(fx.shape,1e18);own=np.full(fx.shape,-1,np.int32);r0=np.floor((fy-OY)/(1.5*R))
    for dr in(0,1):
        r=r0+dr;ox=OX+S*.5*(r.astype(int)&1);c=np.round((fx-ox)/S);d=(ox+c*S-fx)**2+(OY+r*1.5*R-fy)**2
        m=d<best;best[m]=d[m];ok=(r>=0)&(r<ROWS)&(c>=0)&(c<COLS)&(fx>=0)&(fx<FW)&(fy>=0)&(fy<FH);own[m]=np.where(ok,r*COLS+c,-1)[m]
    n=COLS*ROWS;use=own>=0;area=np.bincount(own[use],minlength=n)
    fr=lambda m:np.bincount(own[use],m[::st,::st][use].astype(float),n)/np.maximum(area,1)
    sea,beach,vil,tb,town=[fr(Z[k]) for k in('sea','beach','vil','tb','town')]
    G=json.load(open(S0+'out/geo.json'))
    def lens(q):   # 折线在每格里的长度(米)，以及先后经过的格
        q=np.array(q,float);out={};seq=[]
        for a,b in zip(q,q[1:]):
            L=np.hypot(*(b-a));k=max(1,int(L/4))
            for i in range(k):
                x,y=a+(b-a)*(i+.5)/k;i,j=int(y)//st,int(x)//st
                if 0<=i<own.shape[0] and 0<=j<own.shape[1] and own[i,j]>=0:
                    o=int(own[i,j]);out[o]=out.get(o,0)+L/k*2
                    if not seq or seq[-1]!=o: seq.append(o)
        return out,seq
    cr=lambda o:(o%COLS,o//COLS)
    def chain(q,mn):   # 连成线的最少格子：只擦到一个角的格不算，断开了再补
        le,seq=lens(q);keep=[o for o in seq if le[o]>=mn];out=[]
        for o in seq:
            if le[o]>=mn or not out: out.append(o);continue
        res=[]
        idx=[i for i,o in enumerate(seq) if le[o]>=mn]
        for a,b in zip(idx,idx[1:]+[None]):
            res.append(seq[a])
            if b is not None and not nb(cr(seq[a]),cr(seq[b])): res+=[o for o in seq[a+1:b]]
        return list(dict.fromkeys(res)),le
    road=set();dalu=set();river={}
    for k,q in G['named'].items(): road|=set(chain(q,190)[0])
    for k,q in G['minor_named'].items():
        if k in('练祁塘北岸路','罗店西口小路','月浦北口','小欧家屯支路'): continue
        dalu|=set(chain(q,190)[0])
    path=set(chain(G['path_named']['罗店—月浦小路'],190)[0])
    WID=('练祁河西段','练祁河东段','顾泾塘','马路塘西段','马路塘东段','荻泾','川沙河','界泾河','镇塘河','护塘河','小川沙河','新泾河')
    rl=np.zeros(n)
    for k in WID:
        ch,le=chain(G['wide_named'][k]['line'],190)
        for o in ch: river.setdefault(o,[]).append(k)
        for o,v in le.items(): rl[o]+=v
    T=[];why={}
    VT=float(sys.argv[1]) if len(sys.argv)>1 else .058;VR=float(sys.argv[2]) if len(sys.argv)>2 else .10
    towncells={o for o in range(n) if tb[o]>.085 and (abs(cr(o)[0]-13)<=3 and abs(cr(o)[1]-19)<=3 or cr(o)[0]>=28 and 17<=cr(o)[1]<=19)}   # 只有罗店、月浦算镇
    ds=cv2.distanceTransform((~Z['sea']).astype(np.uint8),cv2.DIST_L2,5)
    def shore(o):   # 紧挨长江格、格心离水边不到400米
        c,r=cr(o);x,y=f2b(*cen(c,r));return ds[min(H-1,max(0,int(y))),min(W-1,max(0,int(x)))]<200 and any(sea[p]>.5 and nb((c,r),cr(p)) for p in range(n))
    for o in range(n):
        c,r=cr(o)
        if sea[o]>.5: t='W'
        elif o in towncells: t='T'
        elif o in road: t='R'
        elif shore(o): t='B'
        elif vil[o]>=VR or (vil[o]>=VT and o not in river): t='V'
        elif o in river and rl[o]>=330: t='C'
        elif vil[o]>=VT: t='V'
        else: t='A'
        T.append(t)
    # 有战史意义的村、庙、小集镇，图上房子再少也定为村庄格(公路、镇、江滩不动)
    forced=[]
    for p in P:
        if p[6]==1 and p[5] in('村','庙','集镇') and p[3] is not None and p[0] not in('luodian','yuepu'):
            c,r=cell(p[3],p[4]);o=r*COLS+c
            if T[o] in 'AC': forced.append({'name':p[1],'cell':[c,r],'原判':T[o]});T[o]='V'
    print('指定为村庄',forced)
    bad=[]
    for k,q in G['named'].items():
        ch=chain(q,190)[0];bad+=[(k,cr(a),cr(b)) for a,b in zip(ch,ch[1:]) if not nb(cr(a),cr(b))]
    print('公路断点',bad)
    rows=[''.join(T[r*COLS:(r+1)*COLS]) for r in range(ROWS)]
    from collections import Counter
    ct=Counter(T);land=n-ct['W'];print({k:(v,round(v/n*100,1),round(v/land*100,1)) for k,v in ct.items()});print('\n'.join(rows))
    mk=lambda s:[''.join('1' if r*COLS+c in s else '0' for c in range(COLS)) for r in range(ROWS)]
    pl=[]
    for p in json.load(open(S0+'out/places.json')):
        if 'scan' in p:
            x,y=p['scan'];fx,fy=b2f(x,y);p['pos']=[round(fx,1),round(fy,1)];ins=0<=fx<FW and 0<=fy<FH
            p['in_map']=bool(ins);p['cell']=list(cell(x,y)) if ins else None
        pl.append(p)
    json.dump(pl,open(S0+'out/places.json','w'),ensure_ascii=False,indent=1)
    brc={}
    for b in G['bridge']:
        x,y=b['at'];fx,fy=b2f(x,y)
        if 0<=fx<FW and 0<=fy<FH: brc.setdefault('%d,%d'%cell(x,y),[]).append(b['name'] or '无名桥')
    out={'说明':'几何同第一版。terrain 每行一个字符串，第r行第c个字符就是格(c,r)。','cols':COLS,'rows':ROWS,'hex':S,'meters_per_hex':500,'size':[FW,FH],'origin':[OX,round(OY,2)],
     'base_to_field':{'k':K,'left_top_base_px':[XL,YT],'公式':'战场x=(底图x-left)*k，战场y=(底图y-top)*k','战场1像素=米':M},
     'extent_km':{'西':round(79+XL*.002,3),'东':round(79+(XL+FW/K)*.002,3),'北':round(121.5-YT*.002,3),'南':round(121.5-(YT+FH/K)*.002,3)},
     'legend':{'W':'长江','B':'江滩','T':'镇(罗店、月浦)','R':'公路(1932年图上的双线自动车道)','C':'较宽河浜','V':'村庄','A':'农田'},
     'terrain':rows,'overlay':{'大路_1.5米实线':mk(dalu),'小路_罗店到月浦虚线':mk(path),'宽河经过':mk(set(river)),'公路经过':mk(road)},
     '指定为村庄的格':forced,'bridge_cells':brc,'river_cells':{'%d,%d'%cr(o):v for o,v in sorted(river.items())},
     'counts':dict(ct),'percent_all':{k:round(v/n*100,1) for k,v in ct.items()},'percent_land':{k:round(v/land*100,1) for k,v in ct.items() if k!='W'},
     'village_share':[[round(float(vil[r*COLS+c]),3) for c in range(COLS)] for r in range(ROWS)],'sea_share':[[round(float(sea[r*COLS+c]),2) for c in range(COLS)] for r in range(ROWS)],
     'params':{'村庄格最低房屋面积':VT,'压过宽河的村庄面积':VR}}
    json.dump(out,open(S0+'out/grid.json','w'),ensure_ascii=False,indent=1)
    v=np.sort(vil[[o for o in range(n) if sea[o]<.5]])[::-1];print('村庄面积比分位',[round(float(np.quantile(v,q)),3) for q in(.95,.9,.8,.7,.5,.3)])
    print('罗店格',cell(3450,4500),'偏离格心(米)',[round((a-b)*M) for a,b in zip(b2f(3450,4500),cen(*cell(3450,4500)))]);print(out['extent_km'],out['size'],'tb',{cr(o):round(float(tb[o]),2) for o in range(n) if tb[o]>.03})
if __name__=='__main__': main()
