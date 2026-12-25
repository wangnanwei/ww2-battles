"""逐格找公里方格的交点，拟合变换。输出 tmp/fit.json"""
import cv2,numpy as np,json
S='/tmp/w_d/'
SH={ # name: (file, x0 km, x0 px, x1 km, x1 px, y0, py0, y1, py1), px on a 0.2 thumbnail
'ljh':('fx645sg0520',84,328,94,1590,112,259,104,1265),
'jw':('central_3',95,245,106,1636,103,248,95,1249),
'dc':('central_9',84,309,94,1564,103,268,95,1271),
'fh':('central_10',84,323,94,1590,94,259,86,1265),
'bs':('central_2',95,250.6,98,625,106,1011.6,104,1261.6)}
def line(bh,cx,cy,vert,L=290,R=55):
    a=bh if vert else bh.T
    if not vert: cx,cy=cy,cx
    x0=int(cx)-R-8;y0=int(cy)-L
    w=a[max(0,y0):y0+2*L,x0:x0+2*(R+8)].astype(np.float32);n=w.shape[0]
    ys=np.arange(n)+max(0,y0)-cy;best=(0,)
    for s in np.linspace(-.02,.02,41):
        M=np.float32([[1,-s*0,0],[0,1,0]])
        xs=np.arange(2*R)[None]+8+(s*ys)[:,None]
        r=cv2.remap(w,xs.astype(np.float32),np.repeat(np.arange(n,dtype=np.float32)[:,None],2*R,1),cv2.INTER_LINEAR)
        r=np.minimum(r,60).mean(0);r=np.convolve(r,[.5,1,.5],'same')
        k=int(r[2:-2].argmax())+2
        if r[k]>best[0]:
            d=(r[k-1]-r[k+1])/(2*(r[k-1]-2*r[k]+r[k+1])-1e-9);best=(float(r[k]),k+8+x0+float(np.clip(d,-1,1)),float(s),float(np.median(r)))
    return best
out={}
if __name__=='__main__':
    for k,(f,x0,px0,x1,px1,y0,py0,y1,py1) in SH.items():
        g=cv2.imread(f'{S}src/{f}.jpg',0);bh=cv2.morphologyEx(g,cv2.MORPH_BLACKHAT,np.ones((11,11),np.uint8))
        H,W=g.shape;pts=[]
        for X in range(x0-1 if k in('jdc','nx') else x0,x1+(1 if k in('jw','bs') else 2)):
            for Y in range(min(y0,y1),max(y0,y1)+1):
                cx=5*(px0+(X-x0)*(px1-px0)/(x1-x0));cy=5*(py0+(Y-y0)*(py1-py0)/(y1-y0))
                if not(100<cx<W-100): continue
                v=line(bh,cx,cy,1);h=line(bh,cx,cy,0)
                x=v[1];y=h[1]
                for _ in range(3): x,y=v[1]+v[2]*(y-cy),h[1]+h[2]*(x-cx)
                pts.append((X,Y,x,y,v[0]/(v[3]+1),h[0]/(h[3]+1)))
        P=np.array(pts);good=(P[:,4]>1.8)&(P[:,5]>1.8)
        def basis(X,Y,o):
            X=X-(x0+x1)/2;Y=Y-(y0+y1)/2;b=[np.ones_like(X),X,Y]
            if o>1: b+=[X*Y,X*X,Y*Y]
            return np.stack(b,1)
        for o in(1,2):
            m=good.copy()
            for _ in range(8):
                A=basis(P[:,0],P[:,1],o);C,_r,_,_=np.linalg.lstsq(A[m],P[m,2:4],rcond=None)
                e=np.hypot(*(A@C-P[:,2:4]).T);m=good&(e<max(3*np.median(e[m]),2.5))
            print(k,'阶',o,'用点',m.sum(),'/',len(P),'中位残差px %.2f 最大 %.2f'%(np.median(e[m]),e[m].max()))
            if o==1: print('   每公里px',np.hypot(*C[1]),np.hypot(*C[2]),'倾斜度',np.degrees(np.arctan2(C[1][1],C[1][0])),np.degrees(np.arctan2(C[2][0],-C[2][1])))
        print('   剔除',[(int(p[0]),int(p[1]),round(float(q),1),round(p[4],1),round(p[5],1)) for p,q,z in zip(P,e,m) if not z])
        out[k]=dict(file=f,c=[(x0+x1)/2,(y0+y1)/2],coef=C.tolist(),res=float(np.median(e[m])),mx=float(e[m].max()),n=int(m.sum()),pts=[list(map(float,p))+[bool(z)] for p,z in zip(P,m)])
    json.dump(out,open(S+'tmp/fit.json','w'))
