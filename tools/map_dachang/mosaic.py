"""四幅拼成一张：1像素=2米，左上角=(79.0, 121.5)公里。输出 out/base.png、tmp/ext_*.png(每幅外延约150米，用来量接缝)"""
import json,cv2,numpy as np,sys
from scipy.interpolate import RBFInterpolator
from neat import *
X0,Y0,MP=83.5,106.5,2.0;W,H=8250,8500
BOX={'ljh':(83.5,95,103.5,112.5),'jw':(95,106.5,94.5,103.5),'dc':(83.5,95,94.5,103.5),'fh':(83.5,95,85.5,94.5),'bs':(95,100,103.5,106.5)}
def nodes(k):
    """方格交点 + 图廓线上的半公里点"""
    f=F[k];P=[p[:4] for p in f['pts'] if p[6]];n=len(P)
    g=cv2.imread(f'{S}src/{f["file"]}.jpg',0);bh=cv2.morphologyEx(g,cv2.MORPH_BLACKHAT,np.ones((11,11),np.uint8))
    x0,x1,y0,y1=BOX[k]
    xs=np.arange(np.ceil(x0),np.floor(x1)+.1);ys=np.arange(np.ceil(y0),np.floor(y1)+.1)
    for X in(x0,x1):
        if X%1==0 and k in('ljh','dc','fh','jw','bs'): continue   # 95 已是方格线
        for Y in [y0,*ys,y1]:
            c=q(k,X,Y);v=line(bh,c[0],c[1],1,L=200,R=45);h=line(bh,c[0],c[1],0,L=200,R=45)
            if v[0]/(v[3]+1)>1.8 and h[0]/(h[3]+1)>1.8: P.append([X,Y,v[1],h[1]])
    for Y in(y0,y1):
        for X in xs:
            c=q(k,X,Y);v=line(bh,c[0],c[1],1,L=200,R=45);h=line(bh,c[0],c[1],0,L=200,R=45)
            if v[0]/(v[3]+1)>1.8 and h[0]/(h[3]+1)>1.8: P.append([X,Y,v[1],h[1]])
    P=np.array(P);Q=np.array([q(k,a,b) for a,b in P[:,:2]]);R=P[:,2:]-Q
    # 逐点留一检验：偏离邻居推算值太多的不用
    keep=np.ones(len(P),bool)
    for _ in range(3):
        e=np.zeros(len(P))
        for i in np.nonzero(keep)[0]:
            m=keep.copy();m[i]=False;e[i]=np.hypot(*(RBFInterpolator(P[m,:2],R[m],smoothing=.02,neighbors=20)(P[i:i+1,:2])[0]-R[i]))
        bad=e>9
        if not (bad&keep).any(): break
        i=int(np.argmax(e*keep));keep[i]=False
        if e[i]<14: break
    loo=e[keep];print(k,'控制点',keep.sum(),'其中方格',n,'留一误差 中位%.1f米 95%%位%.1f米 最大%.1f米'%tuple(np.array([np.median(loo),np.percentile(loo,95),loo.max()])*1.59))
    return P[keep],R[keep],dict(n=int(keep.sum()),loo_med_m=float(np.median(loo)*1.59),loo_p95_m=float(np.percentile(loo,95)*1.59),loo_max_m=float(loo.max()*1.59))
def maps(k,x0,x1,y0,y1,P,R,st=25):
    """底图范围(像素)->原图坐标"""
    gx=np.arange(x0,x1+st,st);gy=np.arange(y0,y1+st,st);A,B=np.meshgrid(X0+(gx+.5)*MP/1000,Y0-(gy+.5)*MP/1000)
    f=F[k];x=A-f['c'][0];y=B-f['c'][1];v=np.stack([np.ones_like(x),x,y,x*y,x*x,y*y],-1)@np.array(f['coef'])
    v+=RBFInterpolator(P[:,:2],R,smoothing=.02,neighbors=40)(np.stack([A.ravel(),B.ravel()],1)).reshape(*A.shape,2)
    M=np.float32([[1/st,0,0],[0,1/st,0]]);xx,yy=np.meshgrid(np.arange(x1-x0,dtype=np.float32)/st,np.arange(y1-y0,dtype=np.float32)/st)
    return cv2.remap(v[...,0].astype(np.float32),xx,yy,cv2.INTER_LINEAR),cv2.remap(v[...,1].astype(np.float32),xx,yy,cv2.INTER_LINEAR)
if __name__=='__main__':
    base=np.full((H,W,3),255,np.uint8);st={};ctrl={}
    for k in SH:
        P,R,st[k]=nodes(k);ctrl[k]=[P.tolist(),R.tolist()]
        a,b,c,d=BOX[k];px=lambda X:int(round((X-X0)*1000/MP));py=lambda Y:int(round((Y0-Y)*1000/MP))
        im=cv2.imread(f'{S}src/{F[k]["file"]}.jpg')
        E=75;x0,x1,y0,y1=max(-0,px(a)-E),min(W,px(b)+E),max(0,py(d)-E),min(H,py(c)+E)
        mx,my=maps(k,x0,x1,y0,y1,P,R);o=cv2.remap(im,mx,my,cv2.INTER_AREA if 0 else cv2.INTER_CUBIC,borderMode=cv2.BORDER_REPLICATE)
        cv2.imwrite(f'{S}tmp/ext_{k}.png',o,[cv2.IMWRITE_PNG_COMPRESSION,1]);st[k]['off']=[x0,y0]
        u0,u1,v0,v1=max(0,px(a)),min(W,px(b)),max(0,py(d)),min(H,py(c));base[v0:v1,u0:u1]=o[v0-y0:v1-y0,u0-x0:u1-x0]
    cv2.imwrite(S+'out/base.png',base);json.dump(st,open(S+'tmp/mosaic.json','w'));json.dump(ctrl,open(S+'tmp/ctrl.json','w'))
    cv2.imwrite(S+'tmp/base_s.jpg',cv2.resize(base,None,fx=.25,fy=.25,interpolation=cv2.INTER_AREA))
