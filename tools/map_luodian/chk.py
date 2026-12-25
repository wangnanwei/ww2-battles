import cv2,numpy as np,json,sys
sys.path.insert(0,'/tmp/w_map2/tools');import way
S='/tmp/w_map2/';b=cv2.imread(S+'out/base.png');o=b//2+122;T=json.load(open(S+'tmp/trace.json'))
P=lambda q:[np.round(np.array(q)).astype(np.int32)]
for k,v in T['wide'].items(): cv2.polylines(o,P(v['line']),False,(255,120,0),6,cv2.LINE_AA)
for k,v in T['motor'].items(): cv2.polylines(o,P(v['line']),False,(0,0,230),7,cv2.LINE_AA)
for k,v in T['solid'].items(): cv2.polylines(o,P(v['line']),False,(200,0,200),4,cv2.LINE_AA)
for k,v in T['path'].items(): cv2.polylines(o,P(v['line']),False,(0,130,0),4,cv2.LINE_AA)
cv2.polylines(o,P(way.OUTER),False,(0,120,255),4);cv2.polylines(o,P(way.INNER),False,(0,160,0),4)
for q in way.DIKE: cv2.polylines(o,P(q),False,(0,100,150),4)
cv2.imwrite(S+'tmp/ov.png',o);s=.5
for i,(x,y) in enumerate([(0,0),(4000,0),(0,3400),(4000,3400)]): cv2.imwrite(f'{S}tmp/ov{i}.png',cv2.resize(o[y:y+3400,x:x+4000],None,fx=s,fy=s,interpolation=cv2.INTER_AREA))
