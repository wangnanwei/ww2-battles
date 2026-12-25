"""文字/村庄分类：正例=排线很明确的块，反例=模板确认的字。HOG 特征 + 小型分类器，逐窗打分。输出 tmp/ptext.npy(1/4分辨率，是文字的概率)"""
import cv2,numpy as np
from water import *
rng=np.random.default_rng(1);N=40
f=np.load(S+'tmp/vill.npz');q=np.abs(f['q'].astype(np.float32));en=f['en'];bl=f['bl'];sl=f['slash'];del f
text=np.load(S+'tmp/text.npy');b=cv2.cvtColor(cv2.imread(S+'out/base.png'),cv2.COLOR_BGR2GRAY);H,W=b.shape
hog=cv2.HOGDescriptor((N,N),(16,16),(8,8),(8,8),9)
def feat(cx,cy):
    x=np.clip(np.asarray(cx)-N//2,0,W-N-1).astype(int);y=np.clip(np.asarray(cy)-N//2,0,H-N-1).astype(int)
    F=np.empty((len(x),hog.getDescriptorSize()+12),np.float32)
    for i,(a,c) in enumerate(zip(x,y)):
        w=b[c:c+N,a:a+N];h=hog.compute(w).ravel();g=w.astype(np.float32);ink=(g<g.max()-60)
        r=ink.mean(1);k=ink.mean(0)
        F[i,:-12]=h;F[i,-12:]=[ink.mean(),r.max(),k.max(),r.std(),k.std(),ink[:8].mean(),ink[-8:].mean(),ink[:,:8].mean(),ink[:,-8:].mean(),ink[12:28,12:28].mean(),g.std()/50,(g<g.max()-90).mean()]
    return F
# 反例：文字框中心附近
k,l,s,c=cv2.connectedComponentsWithStats((text&bl).astype(np.uint8));t=[c[i] for i in range(1,k) if s[i][4]>300 and s[i][2]<60 and s[i][3]<60]
t=np.array(t);t=t[q[t[:,1].astype(int),t[:,0].astype(int)]<.4];t=np.concatenate([t+rng.normal(0,4,t.shape) for _ in range(3)])
m=bl&(q>.45)&(en>900)&~text;ed=cv2.erode(m.astype(np.uint8),E(3));ys,xs=np.nonzero(ed);j=rng.choice(len(xs),min(14000,len(xs)),False);p=np.stack([xs[j],ys[j]],1)
X=np.concatenate([feat(*t.T),feat(*p.T)]);Y=np.r_[np.ones(len(t)),np.zeros(len(p))]
print('字',len(t),'村',len(p))
from sklearn.ensemble import HistGradientBoostingClassifier as C
i=rng.permutation(len(Y));n=len(i)*4//5
m1=C(max_iter=200,learning_rate=.1,class_weight='balanced').fit(X[i[:n]],Y[i[:n]]);print('验证准确率',m1.score(X[i[n:]],Y[i[n:]]))
gy,gx=np.mgrid[4:H:8,4:W:8];ok=cv2.dilate(bl.astype(np.uint8),E(3))[gy,gx]>0;xs,ys=gx[ok],gy[ok];print('窗',len(xs))
pr=np.zeros(gx.shape,np.float32);w=ok.astype(np.float32)
v=np.concatenate([m1.predict_proba(feat(xs[a:a+20000],ys[a:a+20000]))[:,1] for a in range(0,len(xs),20000)]);pr[ok]=v
pr=cv2.GaussianBlur(pr*w,(0,0),1.1)/(cv2.GaussianBlur(w,(0,0),1.1)+1e-3)
np.save(S+'tmp/ptext.npy',pr)
B=cv2.imread(S+'out/base.png');o=B//2+122;P=cv2.resize(pr,(W,H),interpolation=cv2.INTER_LINEAR)
o[bl&(P>.5)]=(0,170,0);o[bl&(P<=.5)]=(0,100,255);o[b<110]=(50,50,50)
cv2.imwrite(S+'tmp/v.png',np.vstack([np.hstack([o[y:y+900,x:x+1000] for x,y in r]) for r in(((5200,5000),(3100,4000)),((400,2600),(6600,3700)))]))
