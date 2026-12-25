import cv2,sys,numpy as np
x,y,w,h,s=[float(v) for v in sys.argv[1:6]];x,y,w,h=map(int,(x,y,w,h));o=sys.argv[6]
b=cv2.imread('/tmp/w_d/tmp/both.png')[y:y+h,x:x+w];c=cv2.resize(b,None,fx=s,fy=s,interpolation=cv2.INTER_AREA)
c=cv2.convertScaleAbs(c,alpha=1.5,beta=-95)
st=200
for u in range((x//st+1)*st,x+w,st):
    X=int((u-x)*s);cv2.line(c,(X,0),(X,c.shape[0]),(60,60,255),1)
    for Y in(12,c.shape[0]//2):cv2.putText(c,str(u),(X+2,Y),0,.45,(0,0,230),1)
for v in range((y//st+1)*st,y+h,st):
    Y=int((v-y)*s);cv2.line(c,(0,Y),(c.shape[1],Y),(60,60,255),1)
    for X in(2,c.shape[1]//2):cv2.putText(c,str(v),(X,Y-3),0,.45,(0,0,230),1)
cv2.imwrite(o,c,[1,90])
