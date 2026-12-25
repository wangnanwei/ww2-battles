"""文字：用“宅、家、橋、村”等常用字的模板配准找到地名，再沿行/列补上相邻的字。输出 tmp/text.npy"""
import cv2,numpy as np
from water import *
def main(T):
    D,A,B=feats();H,W=D.shape
    d1=cv2.GaussianBlur(D,(0,0),.7);blue=cv2.GaussianBlur(B-.7*A,(0,0),1.2);ink=(d1>10)&(blue<.9)
    I=cv2.GaussianBlur(np.where(ink,np.clip(D,0,25),0).astype(np.float32),(0,0),1.2)
    del D,A,B,d1,blue
    O=np.load('/tmp/w_map2/tmp/feat.npz');OT=[]      # letters are cut from the Luodian base, same scale and same type
    for (x,y,w,h) in T:
        sl=np.s_[y-20:y+h+20,x-20:x+w+20];d_,a_,b_=[O[k][sl].astype(np.float32) for k in 'DAB'];dd=cv2.GaussianBlur(d_,(0,0),.7);bb=cv2.GaussianBlur(b_-.7*a_,(0,0),1.2)
        OT.append(cv2.GaussianBlur(np.where((dd>10)&(bb<.9),np.clip(d_,0,25),0).astype(np.float32),(0,0),1.2)[20:-20,20:-20])
    del O
    hit=[]
    for t0 in OT:
        for s in(.88,1,1.12):
            t=cv2.resize(t0,None,fx=s,fy=s);r=cv2.matchTemplate(I,t,cv2.TM_CCOEFF_NORMED);th,tw=t.shape
            mx=cv2.dilate(r,np.ones((15,15)));ys,xs=np.nonzero((r==mx)&(r>.70))
            hit+=[(float(r[a,b]),b,a,tw,th) for a,b in zip(ys,xs)]
    hit.sort(reverse=True);keep=[];occ=np.zeros((H,W),bool)
    for q,x,y,w,h in hit:
        if occ[y+h//2,x+w//2]: continue
        keep.append([x,y,w,h]);occ[y:y+h,x:x+w]=True
    # 相邻的字：同一行或同一列，间隔28~60像素、大小相近的墨团
    c=cv2.morphologyEx(rm(ink,4).astype(np.uint8),cv2.MORPH_CLOSE,E(3));k,l,s,cen=cv2.connectedComponentsWithStats(c,connectivity=8)
    q0=np.abs(np.load(S+'tmp/vill.npz')['q']);qa=[float(np.float32(q0[a[1]:a[1]+a[3],a[0]:a[0]+a[2]]).mean()) if a[2]<50 and a[3]<50 else 9 for a in s]
    cand=[i for i in range(1,k) if 20<=s[i][2]<=44 and 20<=s[i][3]<=46 and s[i][4]>180 and qa[i]<.5]
    cc=np.array([cen[i] if 0 else (s[i][0]+s[i][2]/2,s[i][1]+s[i][3]/2) for i in cand]);used=np.zeros(len(cand),bool)
    q=[(x+w/2,y+h/2) for x,y,w,h in keep];n=0;m=occ
    while q:
        x,y=q.pop();dx=np.abs(cc[:,0]-x);dy=np.abs(cc[:,1]-y)
        ok=~used&(((dy<7)&(dx>26)&(dx<62))|((dx<7)&(dy>28)&(dy<62)))
        for i in np.nonzero(ok)[0]:
            used[i]=True;a,b,w,h,_=s[cand[i]];m[b:b+h,a:a+w]=True;q.append(tuple(cc[i]));n+=1
    print('模板命中',len(keep),'补字',n);return m,keep
if __name__=='__main__':
    T=[(5072,2917,32,32),(5113,2917,34,32),(4640,5509,37,46),(5257,3438,31,30)]
    # 加：村(5,?)、橋：取自图上已读出的位置
    T+=[(5054,4331,36,33),(4872,3793,34,33)]   # 橋、村
    m,keep=main(T);np.save(S+'tmp/text.npy',m)
    b=cv2.imread(S+'out/base.png');o=b//2+120;o[m]=(o[m]*.5+np.array([0,120,0])*.5).astype(np.uint8)
    v=[o[y:y+900,x:x+1000] for x,y in [(1500,1500),(5000,3300),(400,6300),(6300,800)]]
    cv2.imwrite(S+'tmp/v.png',np.vstack([np.hstack(v[:2]),np.hstack(v[2:])]))
