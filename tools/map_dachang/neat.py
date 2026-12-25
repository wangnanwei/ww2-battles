import json,cv2,numpy as np
from grid import *
F=json.load(open(S+'tmp/fit.json'))
def q(k,X,Y):
    f=F[k];x=X-f['c'][0];y=Y-f['c'][1];return np.array([1,x,y,x*y,x*x,y*y])@np.array(f['coef'])
def inv(k,p,X,Y):
    for _ in range(8):
        a=q(k,X,Y);J=np.stack([(q(k,X+.01,Y)-a)/.01,(q(k,X,Y+.01)-a)/.01],1);d=np.linalg.solve(J,p-a);X+=d[0];Y+=d[1]
    return X,Y
if __name__=='__main__':
    for k,(f,x0,_,x1,_,y0,_,y1,_) in SH.items():
        g=cv2.imread(f'{S}src/{f}.jpg',0);bh=cv2.morphologyEx(g,cv2.MORPH_BLACKHAT,np.ones((11,11),np.uint8))
        lo,hi=min(y0,y1),max(y0,y1)
        W={'ldz':(83.5,95),'ljh':(83.5,95),'ltz':(72,83.5),'jdc':(72,83.5)}[k];N={'ldz':(112.5,121.5),'ltz':(112.5,121.5),'ljh':(103.5,112.5),'jdc':(103.5,112.5)}[k]
        for X in W:
            r=[]
            for Y in np.arange(lo,hi+.1):
                c=q(k,X,Y);v=line(bh,c[0],c[1],1,L=200,R=45);r.append(inv(k,np.array([v[1],c[1]]),X,Y)[0]*1000-X*1000)
            print(k,'竖',X,np.round(r,0),'中位',round(float(np.median(r)),1))
        for Y in N:
            r=[]
            for X in np.arange(x0,x1+.1):
                c=q(k,X,Y);v=line(bh,c[0],c[1],0,L=200,R=45);r.append(inv(k,np.array([c[0],v[1]]),X,Y)[1]*1000-Y*1000)
            print(k,'横',Y,np.round(r,0),'中位',round(float(np.median(r)),1))
