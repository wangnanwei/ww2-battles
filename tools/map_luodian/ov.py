"""把 geo.json 叠在底图上"""
import cv2,numpy as np,json,sys
S='/tmp/w_map2/'
P=lambda q:[np.round(np.array(q)).astype(np.int32)]
def draw(s=1.0,dim=True):
    G=json.load(open(S+'out/geo.json'));b=cv2.imread(S+'out/base.png');o=(b//2+122) if dim else b
    lay=o.copy()
    for p in G['river']: cv2.fillPoly(lay,P(p),(210,170,110))
    for p in G['tidal']: cv2.fillPoly(lay,P(p),(120,205,240))
    for p in G['village']: cv2.fillPoly(lay,P(p),(90,190,110))
    for p in G['dense']: cv2.fillPoly(lay,P(p),(60,130,60))
    for p in G['block']: cv2.fillPoly(lay,P(p),(80,80,220))
    o=cv2.addWeighted(lay,.6,o,.4,0)
    for i,(q,w) in enumerate(G['creek']): cv2.polylines(o,P(q),False,(230,110,0) if i<len(G['wide_named']) else (225,160,40),max(2,int(w*2)) if i<len(G['wide_named']) else 3,cv2.LINE_AA)
    for q,w in G['street']: cv2.polylines(o,P(q),False,(0,200,255),3)
    for q in G['dike']: cv2.polylines(o,P(q),False,(0,80,120),9)
    for q in G['minor']: cv2.polylines(o,P(q),False,(200,0,200),4,cv2.LINE_AA)
    for q in G['path']: cv2.polylines(o,P(q),False,(0,130,0),4,cv2.LINE_AA)
    for q in G['hand']: cv2.polylines(o,P(q),False,(0,0,230),8,cv2.LINE_AA)
    for x,y,w,h in G['house']: cv2.rectangle(o,(int(x-w/2),int(y-h/2)),(int(x+w/2),int(y+h/2)),(40,40,40),-1)
    for r in G['bridge']: cv2.circle(o,tuple(r['at']),9,(0,255,255),-1);cv2.circle(o,tuple(r['at']),9,(0,0,0),2)
    return o
if __name__=='__main__':
    o=draw();cv2.imwrite(S+'tmp/ov.png',o)
    for i,(x,y) in enumerate([(0,2700),(4000,2300),(2900,3900),(5000,5000),(6200,900),(1600,5300)]): cv2.imwrite(f'{S}tmp/g{i}.png',o[y:y+1100,x:x+1600])
