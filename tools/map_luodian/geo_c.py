import cv2,numpy as np
def contours(m,eps,amin):
    c,_=cv2.findContours(m.astype(np.uint8),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE)
    out=[]
    for q in c:
        if cv2.contourArea(q)<amin: continue
        q=q[:,0].astype(np.float32);n=len(q);k=min(9,n//4*2+1)
        g=np.stack([cv2.GaussianBlur(np.pad(q[:,i],12,mode='wrap')[:,None],(1,k),2.2)[12:-12,0] for i in(0,1)],1)
        out.append(cv2.approxPolyDP(g[:,None],eps,True)[:,0])
    return out
