"""村庄/房屋：斜线排线区(结构张量看纹理方向，文字是横竖笔画，不会混进来)、实心小房。输出 tmp/vill.npz"""
import cv2,numpy as np
from water import *
def main():
    D,A,B=feats();H,W=D.shape
    d1=cv2.GaussianBlur(D,(0,0),.7);blue=cv2.GaussianBlur(B-.7*A,(0,0),1.2)
    ink=(d1>10)&(blue<.9)
    I=np.where(ink,np.clip(d1,0,30),0).astype(np.float32)
    gx=cv2.Sobel(I,cv2.CV_32F,1,0);gy=cv2.Sobel(I,cv2.CV_32F,0,1);G=lambda a:cv2.GaussianBlur(a,(0,0),6.5)
    jx,jy,jxy=G(gx*gx),G(gy*gy),G(gx*gy);en=jx+jy;q=2*jxy/(en+1)   # q>0: "/" 向排线；q<0: "\" 向
    c=cv2.morphologyEx(rm(ink,5).astype(np.uint8),cv2.MORPH_CLOSE,E(4));bl=cv2.morphologyEx(c,cv2.MORPH_OPEN,E(6))>0
    coh=np.sqrt((jx-jy)**2+4*jxy**2)/(en+1);aq=np.abs(q);lo=bl&(en>450)&((aq>.17)|(coh>.6));hi=bl&(en>600)&((aq>.33)|((coh>.55)&(aq>.2)));hi=cv2.morphologyEx(hi.astype(np.uint8),cv2.MORPH_OPEN,E(4))>0
    sl=hyst(hi,lo);sl=cv2.morphologyEx(sl.astype(np.uint8),cv2.MORPH_OPEN,E(5));sl=cv2.morphologyEx(sl,cv2.MORPH_CLOSE,E(5))>0
    sl=rm(sl,150)
    sol=cv2.erode((d1>21).astype(np.uint8),E(3))
    k,l,s,cen=cv2.connectedComponentsWithStats(cv2.dilate(sol,np.ones((3,3))),connectivity=8)
    hs=[[float(cen[i][0]),float(cen[i][1]),int(s[i][2])+4,int(s[i][3])+4] for i in range(1,k) if s[i][2]<30 and s[i][3]<30]
    return dict(slash=sl,q=q.astype(np.float16),ink=ink,houses=np.array(hs,np.float32),en=en.astype(np.float32),bl=bl)
if __name__=='__main__':
    r=main();np.savez(S+'tmp/vill.npz',**r);print(r['slash'].mean(),len(r['houses']))
    b=cv2.imread(S+'out/base.png');o=b//2+120;m=r['slash'];o[m&(r['q']>0)]=(0,140,255);o[m&(r['q']<=0)]=(0,0,220)
    ed=cv2.morphologyEx(b.min(2),cv2.MORPH_ERODE,np.ones((1,1)))<110;o[ed&m]=(60,60,60)
    for x,y,w,h in r['houses']: cv2.circle(o,(int(x),int(y)),4,(200,0,160),-1)
    v=[o[y:y+900,x:x+1000] for x,y in [(4200,3200),(5200,4300),(400,2500),(6600,3700)]]
    cv2.imwrite(S+'tmp/v.png',np.vstack([np.hstack(v[:2]),np.hstack(v[2:])]))
