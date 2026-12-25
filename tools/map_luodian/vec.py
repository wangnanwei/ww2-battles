import cv2,numpy as np
from skimage.morphology import skeletonize
from collections import defaultdict
def rm(m,n):  # drop small components
    k,l,s,_=cv2.connectedComponentsWithStats(m.astype(np.uint8),connectivity=8)
    keep=s[:,4]>=n;keep[0]=False;return keep[l]
E=lambda r:cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*r+1,2*r+1))
cl=lambda m,r:cv2.morphologyEx(m.astype(np.uint8),cv2.MORPH_CLOSE,E(r))>0
op=lambda m,r:cv2.morphologyEx(m.astype(np.uint8),cv2.MORPH_OPEN,E(r))>0
def holes(m,n): return ~rm(~m,n)
def graph(mask,spur=14,eps=1.6,merge=7):
    """mask -> list of (polyline, mean half width)"""
    d=cv2.distanceTransform(mask.astype(np.uint8),cv2.DIST_L2,5)
    sk=skeletonize(mask);ys,xs=np.nonzero(sk);P=set(zip(xs.tolist(),ys.tolist()))
    N=lambda p:[(p[0]+i,p[1]+j) for i,j in((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)) if (p[0]+i,p[1]+j) in P]
    nb={p:N(p) for p in P};node={p for p in P if len(nb[p])!=2}
    # cluster junction pixels
    im=np.zeros(mask.shape,np.uint8)
    for x,y in node: im[y,x]=1
    k,l,s,c=cv2.connectedComponentsWithStats(cv2.dilate(im,np.ones((3,3))),connectivity=8)
    cen={p:l[p[1],p[0]] for p in node};edges=[];seen=set()
    for p in node:
        for q in nb[p]:
            if q in node or (p,q) in seen: continue
            path=[p,q]
            while path[-1] not in node:
                nx=[r for r in nb[path[-1]] if r!=path[-2]]
                if not nx: break
                nn=[r for r in nx if r in node and r!=p] or nx
                path.append(nn[0])
                if len(path)>20000: break
            seen.add((path[-1],path[-2]));seen.add((p,q))
            if path[-1] in cen: edges.append((cen[p],cen[path[-1]],path))
    deg=defaultdict(int)
    for a,b,_ in edges: deg[a]+=1;deg[b]+=1
    for _ in range(2):
        ke=[]
        for a,b,pa in edges:
            if (deg[a]==1 or deg[b]==1) and len(pa)<spur: deg[a]-=1;deg[b]-=1
            else: ke.append((a,b,pa))
        edges=ke
    out=[]
    for a,b,pa in edges:
        w=float(np.median([d[y,x] for x,y in pa]));q=np.array(pa,np.float32)
        q[0]=c[a];q[-1]=c[b]
        r=cv2.approxPolyDP(q[:,None],eps,False)[:,0]
        out.append((r,w))
    return out
