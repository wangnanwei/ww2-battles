import cv2,numpy as np,json
A,B,C=[cv2.imread(f+'.png') for f in 'ABC'];print(A.shape,B.shape,C.shape)
# B below A
t=B[100:400,300:900];r=cv2.matchTemplate(A,t,cv2.TM_CCOEFF_NORMED);_,v,_,p=cv2.minMaxLoc(r);off=(p[0]-300,p[1]-100);print('B on A',off,v)
H=B.shape[0]+off[1];W=max(A.shape[1],B.shape[1]+off[0]);N=np.full((H,W,3),235,np.uint8);N[off[1]:off[1]+B.shape[0],off[0]:off[0]+B.shape[1]]=B;N[:A.shape[0],:A.shape[1]]=A;cv2.imwrite('N.png',N)
def bh(im):
    g=im.max(2);return cv2.morphologyEx(g,cv2.MORPH_BLACKHAT,np.ones((7,7),np.uint8)).astype(np.float32)
def refine(im,pts,Es,Ns,r=6,L=45):
    # pts: rough affine from 3 known crossings (E,N,u,v)
    g=bh(im);P=np.array(pts,float);M=np.linalg.lstsq(np.c_[np.ones(len(P)),P[:,:2]],P[:,2:],rcond=None)[0];out=[]
    s=(M[1],M[2])
    for E in Es:
        for Nn in Ns:
            u,v=np.array([1,E,Nn])@M
            if not(L<u<im.shape[1]-L and L<v<im.shape[0]-L):continue
            best=None
            # search offset where both slanted lines are dark
            k=np.linspace(-4.0,4.0,161)
            for du in np.arange(-r,r+.1,.5):
                xs=u+du+k*M[2][0]/2;ys=v+k*M[2][1]/2;ok=(xs>1)&(xs<im.shape[1]-2)&(ys>1)&(ys<im.shape[0]-2)
                q=cv2.remap(g,xs[ok].astype(np.float32)[None],ys[ok].astype(np.float32)[None],1).clip(0,70).mean()
                if best is None or q>best[0]:best=(q,du)
            b2=None
            for dv in np.arange(-r,r+.1,.5):
                xs=u+k*M[1][0]/2;ys=v+dv+k*M[1][1]/2;ok=(xs>1)&(xs<im.shape[1]-2)&(ys>1)&(ys<im.shape[0]-2)
                q=cv2.remap(g,xs[ok].astype(np.float32)[None],ys[ok].astype(np.float32)[None],1).clip(0,70).mean()
                if b2 is None or q>b2[0]:b2=(q,dv)
            out.append((E,Nn,u+best[1],v+b2[1],best[0],b2[0]))
    P=np.array(out);keep=(P[:,4]>9)&(P[:,5]>9)
    M=np.linalg.lstsq(np.c_[np.ones(keep.sum()),P[keep,:2]],P[keep,2:4],rcond=None)[0];e=np.hypot(*(np.c_[np.ones(len(P)),P[:,:2]]@M-P[:,2:4]).T);print(keep.sum(),'crossings, error px',e[keep].round(1));return M
import sys
if __name__=='__main__':
    for n,im in(('N',N),('C',C)):
        g=(255-bh(im)*2.5).clip(0,255).astype(np.uint8);cv2.imwrite(n+'_g.png',g)
