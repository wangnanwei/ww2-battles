"""水：按颜色(偏蓝、比纸略暗、不挨着墨线)提取，抹掉方格线；羅店鎮幅颜色淡，改用细线滤波+滞后阈值。输出 tmp/water.png"""
import cv2,numpy as np
S='/tmp/w_d/'
E=lambda r:cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*r+1,2*r+1))
def rm(m,n):
    k,l,s,_=cv2.connectedComponentsWithStats(m.astype(np.uint8),connectivity=8);keep=s[:,4]>=n;keep[0]=False;return keep[l]
def hyst(hi,lo):
    k,l=cv2.connectedComponents(lo.astype(np.uint8),connectivity=8);keep=np.zeros(k,bool);keep[np.unique(l[hi])]=True;keep[0]=False;return keep[l]
def degrid(a,w=4):
    """方格线(每500像素)和图廓接缝：用两侧的值线性补上"""
    a=a.copy();H,W=a.shape
    for x in [*range(250,W,500)]:
        l=a[:,x-w-3:x-w].mean(1);r=a[:,x+w+1:x+w+4].mean(1) if x+w+4<=W else l
        for i in range(-w,w+1):
            if x+i<W: t=(i+w)/(2*w);a[:,x+i]=l*(1-t)+r*t
    for y in [*range(250,H,500),1500,6000]:
        u=a[y-w-3:y-w].mean(0);d=a[y+w+1:y+w+4].mean(0)
        for i in range(-w,w+1): t=(i+w)/(2*w);a[y+i]=u*(1-t)+d*t
    return a
def feats():
    f=np.load(S+'tmp/feat.npz');return [degrid(f[k].astype(np.float32)) for k in 'DAB']
def ridge(D,s=2.2,L=9,n=16):
    """各方向的长条滤波最大值：细而长的暗线响应大，纸纹响应小"""
    best=np.full(D.shape,-99,np.float32);r=22
    yy,xx=np.mgrid[-r:r+1,-r:r+1].astype(np.float32)
    for i in range(n):
        t=np.pi*i/n;u=xx*np.cos(t)+yy*np.sin(t);v=-xx*np.sin(t)+yy*np.cos(t)
        g=np.exp(-u*u/(2*L*L));k=g*np.exp(-v*v/(2*s*s));k/=k.sum();q=g*(np.exp(-(np.abs(v)-8)**2/(2*2.5**2)));q/=q.sum()
        best=np.maximum(best,cv2.filter2D(D,-1,k-q))
    return best
if __name__=='__main__':
    D,A,B=feats();H,W=D.shape
    d1=cv2.GaussianBlur(D,(0,0),1.0);ink=(d1>21)|((d1>17)&(cv2.GaussianBlur(B,(0,0),1)<-.2))
    ink=rm(ink,6);near=cv2.dilate(ink.astype(np.uint8),E(3))>0
    Ds,As,Bs=[cv2.GaussianBlur(v,(0,0),1.6) for v in(np.clip(D,-5,30),A,B)]
    C=Bs-.7*As
    west=np.zeros((H,W),bool);west[:]=True;west[1500:6000,:5750]=False;west[6000:]=False   # 颜色清楚的三幅
    m1=west&(C>.95)&(Ds>5)&~(ink&(Bs<.3))
    # 淡色幅：先把墨线附近换成纸色，再做细线滤波
    D2=np.where(near,0,np.clip(D,-4,16));w=(~near).astype(np.float32);D2=cv2.GaussianBlur(D2*w,(0,0),1.2)/(cv2.GaussianBlur(w,(0,0),1.2)+.05)
    np.save(S+'tmp/D2.npy',D2.astype(np.float16))
    R=ridge(D2);np.save(S+'tmp/ridge.npy',R.astype(np.float16))
    Cs=cv2.GaussianBlur(np.where(near,0,B-.7*A),(0,0),2.5)
    lo=~near&(R>1.9)&(D2>2.5);hi=lo&(R>3.6)&(D2>5)   # 四幅都做：劉家行、嘉定城的细沟是淡紫灰色，按蓝色取不到
    m2=hyst(hi,lo)|(~west&~near&(Ds>6.5)&(Cs>.7))
    m=(m1|m2);m=rm(m,30)
    # 跨过墨线(桥、路、字)接上断口
    j=cv2.morphologyEx(m.astype(np.uint8),cv2.MORPH_CLOSE,E(5))>0;m=m|(j&(near|m))
    m=cv2.morphologyEx(m.astype(np.uint8),cv2.MORPH_CLOSE,E(2))>0
    np.save(S+'tmp/water0.npy',m);cv2.imwrite(S+'tmp/water0.png',m.astype(np.uint8)*255);np.save(S+'tmp/ink.npy',ink)
    b=cv2.imread(S+'out/base.png');o=b//2+120;o[m]=(255,60,0)
    cv2.imwrite(S+'tmp/v.png',np.vstack([np.hstack([o[y:y+900,x:x+1000] for x,y in r]) for r in(((3400,800),(4000,3000)),((900,6200),(6200,2900)))]))
