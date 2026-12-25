"""底图 -> 归一化特征：D=比纸暗多少，B=比纸蓝多少。存 tmp/feat.npz"""
import cv2,numpy as np
S='/tmp/w_map2/'
if __name__=='__main__':
    b=cv2.imread(S+'out/base.png');lab=cv2.cvtColor(b.astype(np.float32)/255,cv2.COLOR_BGR2LAB);H,W=b.shape[:2]
    # 纸色：每幅分开，取大窗口内的高分位(缩小后做)
    bg=np.zeros_like(lab)
    for y0,y1,x0,x1 in((0,4500,0,2250),(0,4500,2250,8000),(4500,6750,0,2250),(4500,6750,2250,8000)):
        q=lab[y0:y1,x0:x1];s=cv2.resize(q,None,fx=.25,fy=.25,interpolation=cv2.INTER_AREA)
        L=s[...,0];m=cv2.blur(L,(41,41));ok=(L>m-1)&(L<m+8);w=ok.astype(np.float32)
        den=cv2.blur(w,(61,61),borderType=cv2.BORDER_REFLECT)+1e-3
        for c in range(3): bg[y0:y1,x0:x1,c]=cv2.resize(cv2.blur(s[...,c]*w,(61,61),borderType=cv2.BORDER_REFLECT)/den,(x1-x0,y1-y0))
    d=bg-lab
    np.savez(S+'tmp/feat.npz',D=d[...,0].astype(np.float16),A=(-d[...,1]).astype(np.float16),B=d[...,2].astype(np.float16))
