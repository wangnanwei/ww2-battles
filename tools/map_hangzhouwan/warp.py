from fit import *
C0=cv2.imread('C0.jpg')[:,:1336];s=C.shape[1]/ (1488*.0+1354) # both near .9
# put the top of the sheet above the lower picture
sc=[];g=cv2.cvtColor(C[120:420,60:660],cv2.COLOR_BGR2GRAY)
best=None
for z in np.arange(.97,1.05,.002):
    q=cv2.cvtColor(cv2.resize(C0,None,fx=z,fy=z,interpolation=cv2.INTER_AREA),cv2.COLOR_BGR2GRAY);r=cv2.matchTemplate(q,g,cv2.TM_CCOEFF_NORMED);_,v,_,p=cv2.minMaxLoc(r)
    if best is None or v>best[0]:best=(v,z,p)
v,z,p=best;dx,dy=p[0]-60,p[1]-120;print('C0',v,z,dx,dy)
q=cv2.resize(C0,None,fx=z,fy=z,interpolation=cv2.INTER_AREA);CC=np.full((dy+C.shape[0],C.shape[1]+dx,3),235,np.uint8);CC[:q.shape[0],:min(q.shape[1],CC.shape[1])]=q[:,:CC.shape[1]];CC[dy:,dx:]=C
cv2.imwrite('CC.png',CC)
from scipy.optimize import minimize
def lines(im,pts,Es,Ns):
    g=cv2.GaussianBlur(bh(im).clip(0,60),(0,0),1.);P=np.array(pts,float);H_,W_=im.shape[:2]
    M=np.linalg.lstsq(np.c_[np.ones(len(P)),P[:,0]-330,P[:,1]-3440],P[:,2:],rcond=None)[0]
    e=np.arange(296,366,.25);n=np.arange(3380,3500,.25)
    a=[np.c_[np.full(len(n),E),n] for E in Es]+[np.c_[e,np.full(len(e),k)] for k in Ns]
    def score(m,b):
        m=m.reshape(3,2);t=0
        for q in a:
            uv=np.c_[np.ones(len(q)),q[:,0]-330,q[:,1]-3440]@m;ok=(uv[:,0]>1)&(uv[:,0]<W_-2)&(uv[:,1]>1)&(uv[:,1]<H_-2)
            if ok.sum()<40:continue
            x=cv2.remap(b,uv[ok,0].astype(np.float32)[None],uv[ok,1].astype(np.float32)[None],1);t+=x.mean()
        return -t
    for sg in(5,3,1.5,.7):
        b=cv2.GaussianBlur(g,(0,0),sg);S=np.array([3,3,.06,.06,.06,.06]);x0=M.ravel();sim=np.vstack([x0]+[x0+np.eye(6)[i]*S[i]*sg/1.5 for i in range(6)])
        r=minimize(score,x0,args=(b,),method='Nelder-Mead',options=dict(initial_simplex=sim,maxiter=1500,xatol=1e-4,fatol=1e-5));M=r.x.reshape(3,2);print(sg,-r.fun)
    print(M.round(3).tolist());return M
Mn=lines(N,[(310,3450,183,638),(320,3450,426,633),(320,3460,430-7,381),(310,3460,176,386)],range(310,360,10),range(3440,3480,10))
Mc=lines(CC,[(320,3400,550+dx,760+dy),(330,3400,803.3+dx,754.7+dy),(330,3410,798.7+dx,504.7+dy),(320,3410,548+dx,511+dy)],range(310,360,10),range(3400,3440,10))
PX=25.;E0,N1=301.,3477.;w,h=int(52000/PX),int(81000/PX)
X,Y=np.meshgrid(E0+(np.arange(w)+.5)*PX/1000,N1-(np.arange(h)+.5)*PX/1000)
def rm(im,M):
    u=M[0,0]+M[1,0]*(X-330)+M[2,0]*(Y-3440);v=M[0,1]+M[1,1]*(X-330)+M[2,1]*(Y-3440)
    return cv2.remap(im,u.astype(np.float32),v.astype(np.float32),cv2.INTER_CUBIC,borderValue=(0,0,0))
a=rm(N,Mn);c=rm(CC,Mc)
from pyproj import Transformer
t=Transformer.from_crs(32651,4326,always_xy=True);lo,la=t.transform(X*1000,Y*1000)
np.save('la.npy',la.astype(np.float32));out=np.where((la>31.0002)[...,None],a,c);cv2.imwrite('base.png',out)
cv2.imwrite('b1.jpg',out[:1100],[1,90]);cv2.imwrite('b2.jpg',out[1000:2150],[1,90]);cv2.imwrite('b3.jpg',out[2050:],[1,90]);print(out.shape)
