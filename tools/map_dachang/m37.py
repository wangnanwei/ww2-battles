"""Ties the 1937 city map to the kilometre grid of the 1932 sheets (pairs of points read off both), writes tmp/m37w.png on the base grid."""
import cv2,numpy as np
S='/tmp/w_d/'
P=np.float64([[1232,5190,4595,7560],[1325,4955,4650,7235],[1490,5115,4930,7410],[1720,4650,5160,6770],[1870,4310,5280,6380],[2050,4290,5510,6350],[2055,4100,5530,6110],
[2955,2040,6615,3290],[3245,2030,6985,3300],[3985,1970,7725,3285],[3885,2360,7750,3815],[3985,2325,7855,3785]])
def fit(P,m):
    A=np.c_[P[:,:2],np.ones(len(P))];C,*_=np.linalg.lstsq(A[m],P[m,2:],rcond=None);return C.T,np.hypot(*(A@C-P[:,2:]).T)
m=np.ones(len(P),bool)
C,e=fit(P,m);print(np.round(e*2),'m');print(C)
m=e<2.5*np.median(e);C,e=fit(P,m);print(np.round(e*2),m.sum());print(C)
from scipy.interpolate import RBFInterpolator
import sys
X=np.float64(json_pairs) if 'json_pairs' in globals() else P
def src(P,C,Q,sm=60):
    A=np.linalg.inv(np.vstack([C,[0,0,1]]));f=lambda q:(np.c_[q,np.ones(len(q))]@A.T)[:,:2]
    return f(Q)+RBFInterpolator(P[:,2:],P[:,:2]-f(P[:,2:]),smoothing=sm,kernel='linear',degree=0)(Q)
def warp(P,C,sm=60,W=8250,H=8500,st=25):
    im=cv2.imread(S+'src/m37.png');A=np.linalg.inv(np.vstack([C,[0,0,1]]))
    gy,gx=np.mgrid[0:H+st:st,0:W+st:st].astype(float);q=np.stack([gx.ravel(),gy.ravel(),np.ones(gx.size)],1)
    base=(q@A.T)[:,:2];R=P[:,:2]-(np.c_[P[:,2:],np.ones(len(P))]@A.T)[:,:2]
    base+=RBFInterpolator(P[:,2:],R,smoothing=sm,kernel='linear',degree=0)(q[:,:2]);b=base.reshape(*gx.shape,2).astype(np.float32)
    yy,xx=np.mgrid[0:H,0:W].astype(np.float32)/st
    mx=cv2.remap(b[...,0],xx,yy,cv2.INTER_LINEAR);my=cv2.remap(b[...,1],xx,yy,cv2.INTER_LINEAR)
    return cv2.remap(im,mx,my,cv2.INTER_LINEAR,borderValue=(255,255,255))
if __name__=='__main__':
    # second round: road and rail crossings seen on the first warp, and where they are on the 1932 sheet
    D=np.float64([[6265,5640,6240,5605],[5990,5830,6010,5825],[7700,5690,7850,5570],[7610,5505,7690,5460],[7605,5980,7690,5860],[6470,5400,6470,5370],[7055,5850,7185,5815]])
    P=np.r_[P,np.c_[src(P,C,D[:,:2]),D[:,2:]]];w=warp(P,C,20);cv2.imwrite(S+'tmp/m37w.png',w,[1,1]);b=cv2.imread(S+'out/base.png')
    def g(im,x,y,ww,h,s,st):
        c=cv2.resize(im[y:y+h,x:x+ww],None,fx=s,fy=s,interpolation=cv2.INTER_AREA)
        for u in range((x//st+1)*st,x+ww,st):cv2.line(c,(int((u-x)*s),0),(int((u-x)*s),h),(0,0,255),1);cv2.putText(c,str(u),(int((u-x)*s)+2,14),0,.42,(0,0,255),1)
        for v in range((y//st+1)*st,y+h,st):cv2.line(c,(0,int((v-y)*s)),(ww,int((v-y)*s)),(0,0,255),1);cv2.putText(c,str(v),(2,int((v-y)*s)-3),0,.42,(0,0,255),1)
        return c
    cv2.imwrite(S+'tmp/c1.jpg',np.vstack([g(b,5600,5250,2640,760,.68,200),g(w,5600,5250,2640,1000,.68,200)]))
