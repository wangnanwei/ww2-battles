"""Finds the kilometre lines of a sheet: a comb of 630 px over the line-darkness profile."""
import cv2,numpy as np,json
S='/tmp/w_d/'
# frame edges estimated on the thumbnails (full-size px): left km, bottom km, left px, top px, right px, bottom px
I={'jw':('central_3',95,95,118,82,833,652),'dc':('central_9',84,95,120,88,833,661),'fh':('central_10',84,86,122,843-750,836,1398-750),'nx':('central_16',73,95,1033-920,840-750,1755-920,1405-750)}
def prof(bh,ax):
    H,W=bh.shape;out=np.zeros(bh.shape[1-ax])
    a=np.minimum(bh,60).astype(np.float32)
    if ax==0: a=a[H//4:3*H//4]
    else: a=a[:,W//4:3*W//4]
    return a.mean(ax)
for k,(f,x0,y0,l,t,r,b) in I.items():
    g=cv2.imread(S+f'src/{f}.jpg',0);bh=cv2.morphologyEx(g,cv2.MORPH_BLACKHAT,np.ones((11,11),np.uint8));sc=9400/910 if 0 else g.shape[1]/910
    res=[]
    for ax,a,c in((0,l,r),(1,t,b)):
        p=prof(bh,ax);p=np.convolve(p,[1,1,1,1,1],'same');p-=np.convolve(p,np.ones(61)/61,'same');best=(-1,)
        for pitch in np.arange(620,640,.5):
            for off in range(0,int(pitch),2):
                xs=np.arange(off,len(p),pitch).astype(int);xs=xs[(xs>a*sc+40)&(xs<c*sc-40)];v=np.minimum(p[xs],8).mean()
                if v>best[0]:best=(v,pitch,off,xs.tolist())
        res.append(best)
    print(k,g.shape,'sc%.3f'%sc);[print('  ',round(float(q[0]),2),q[1],q[3]) for q in res]
