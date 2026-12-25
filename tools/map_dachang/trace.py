"""沿线自动贴合：在“代价图”上求相邻路标点之间的最小代价路径。输出 tmp/trace.json"""
import cv2,numpy as np,json
from skimage.graph import MCP_Geometric
from water import *
import way
import os
if not os.path.exists(S+'tmp/cost.npz'):
    D,A,B=feats();H,W=D.shape
    d1=cv2.GaussianBlur(D,(0,0),.8);wat=np.load(S+'tmp/water0.npy').astype(np.uint8)
    m=cv2.imread(S+'tmp/m37w.png')[6000:,5750:];h=cv2.cvtColor(m,cv2.COLOR_BGR2HSV);q=((h[...,0]>95)&(h[...,0]<118)&(h[...,1]>70)&(h[...,2]>110)&(h[...,2]<205)).astype(np.uint8);q=cv2.morphologyEx(cv2.morphologyEx(q,cv2.MORPH_CLOSE,E(7)),cv2.MORPH_OPEN,E(7));wat[6000:,5750:]=q;cv2.imwrite(S+'tmp/q37.png',q*255)
    wat=cv2.morphologyEx(wat.astype(np.uint8),cv2.MORPH_CLOSE,E(9))
    # 单实线：墨线中心
    r1=ridge(np.clip(d1,0,30),s=1.6,L=6);c1=1/(.04+np.clip(r1/12,0,1)**2)
    # 双线：两边深、中间亮
    def dbl(D):
        r=22;yy,xx=np.mgrid[-r:r+1,-r:r+1].astype(np.float32);best=np.full(D.shape,-99,np.float32);D=np.clip(D,0,28)
        for sp in(5.0,6.5):
            for i in range(20):
                t=np.pi*i/20;u=xx*np.cos(t)+yy*np.sin(t);v=-xx*np.sin(t)+yy*np.cos(t);g=np.exp(-u*u/(2*7*7))
                a=g*np.exp(-(v-sp)**2/3);b=g*np.exp(-(v+sp)**2/3);c=g*np.exp(-v*v/5);A1,A2,C=[cv2.filter2D(D,-1,k/k.sum()) for k in(a,b,c)]
                best=np.maximum(best,np.minimum(A1,A2)-C)
        return best
    r2=dbl(d1);c2=1/(.04+np.clip(r2/12,0,1)**2)
    dt=cv2.distanceTransform(wat,cv2.DIST_L2,5);c3=1/(.05+np.clip(dt/6,0,1)**2)
    np.savez(S+'tmp/cost.npz',c1=c1.astype(np.float32),c2=c2.astype(np.float32),c3=c3.astype(np.float32),dt=dt)
Z=np.load(S+'tmp/cost.npz');c1,c2,c3,dt=[Z[k] for k in('c1','c2','c3','dt')];H,W=dt.shape
def path(P,cost,snap):
    Q=[]
    for i,(x,y) in enumerate(P):
        x=min(max(x,0),W-1);y=min(max(y,0),H-1);x0,x1,y0,y1=max(0,x-snap),min(W,x+snap+1),max(0,y-snap),min(H,y+snap+1)
        w=cost[y0:y1,x0:x1];yy,xx=np.mgrid[y0:y1,x0:x1];d=(xx-x)**2+(yy-y)**2;j=np.argmin(np.log(w)+d/(2*(snap*.7)**2));Q.append((int(xx.flat[j]),int(yy.flat[j])))
    out=[Q[0]];bad=[]
    for i,(a,b) in enumerate(zip(Q,Q[1:])):
        if a==b: continue
        m=40;x0,x1=max(0,min(a[0],b[0])-m),min(W,max(a[0],b[0])+m);y0,y1=max(0,min(a[1],b[1])-m),min(H,max(a[1],b[1])+m)
        M=MCP_Geometric(cost[y0:y1,x0:x1]);M.find_costs([(a[1]-y0,a[0]-x0)],[(b[1]-y0,b[0]-x0)]);p=M.traceback((b[1]-y0,b[0]-x0))
        L=np.hypot(b[0]-a[0],b[1]-a[1]);c=np.median([cost[y+y0,x+x0] for y,x in p])
        if len(p)>1.7*L+15 or c>12: bad.append((a,b,round(len(p)/max(L,1),1),round(float(c),1)))
        out+=[(x+x0,y+y0) for y,x in p[1:]]
    # 去毛刺：走出去又折回来的小段(来回不超过60步、首尾相距不到4像素)剪掉
    i=0
    while i<len(out):
        w=np.array(out[i+8:i+60])
        if len(w):
            d=np.abs(w-np.array(out[i])).max(1);j=np.nonzero(d<=3)[0]
            if len(j) and len(out)-(i+8+j[-1])>3: out=out[:i+1]+out[i+8+j[-1]:]
        i+=1
    q=np.array(out,np.float32);n=len(q)
    k=11;s=np.stack([cv2.GaussianBlur(np.pad(q[:,i],k,mode='edge')[:,None],(1,2*k-1),3)[k:-k,0] for i in(0,1)],1);s[0]=q[0];s[-1]=q[-1]
    return cv2.approxPolyDP(s[:,None],.7,False)[:,0],bad
def smooth(P):
    from scipy.interpolate import CubicSpline
    P=np.array(P,float);d=np.r_[0,np.cumsum(np.hypot(*np.diff(P,axis=0).T)**.5)];t=np.concatenate([np.linspace(a,b,9)[:-1] for a,b in zip(d,d[1:])]+[d[-1:]])
    return cv2.approxPolyDP(CubicSpline(d,P)(t).astype(np.float32)[:,None],.8,False)[:,0]
T={}
for nm,G,c,sn in(('motor',way.MOTOR,c2,6),('solid',way.SOLID,c1,11),('path',way.PATH,c1,11),('rail',way.RAIL,c2,8),('wide',way.WIDE,c3,12)):
    T[nm]={}
    for k,P in G.items():
        q,bad=(smooth(P),[]) if nm=='rail' or k=='苏州河东段' else path(P,c,sn);e={'line':np.round(q,1).tolist()}
        if nm=='wide':
            pts=np.round(np.concatenate([np.linspace(a,b,max(2,int(np.hypot(*(b-a))/4))) for a,b in zip(q,q[1:])])).astype(int);v=np.array([dt[min(y,H-1),min(x,W-1)] for x,y in pts]);e['half']=round(float(np.median(v[v>1])),1)
        T[nm][k]=e
        if k=='苏州河东段':e['half']=11.
        print(nm,k,'点',len(q),e.get('half',''),'可疑段',bad)
json.dump(T,open(S+'tmp/trace.json','w'),ensure_ascii=False)

b=cv2.imread(S+'tmp/both.png');b=cv2.addWeighted(b,.55,np.full_like(b,255),.45,0)
for nm,col,w in(('wide',(255,90,0),7),('motor',(0,0,230),5),('solid',(0,140,0),5),('path',(200,0,200),5),('rail',(0,0,0),5)):
    for v in T[nm].values():cv2.polylines(b,[np.int32(np.round(v['line']))],False,col,w,cv2.LINE_AA)
cv2.imwrite(S+'tmp/ov.jpg',cv2.resize(b,None,fx=.225,fy=.225,interpolation=cv2.INTER_AREA))
