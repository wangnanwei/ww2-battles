import cv2,sys
b=cv2.imread('/tmp/w_map2/out/base.png');H,W=b.shape[:2]
def tile(x,y,w,h,out,s=1.0,st=200,im=None):
    a=(b if im is None else im)[max(0,y):y+h,max(0,x):x+w].copy();x=max(0,x);y=max(0,y)
    a=cv2.resize(a,None,fx=s,fy=s,interpolation=cv2.INTER_CUBIC)
    for X in range((x//st+1)*st,x+a.shape[1],st):
        for Y in range((y//st+1)*st,y+a.shape[0],st):
            p=(int((X-x)*s),int((Y-y)*s));cv2.drawMarker(a,p,(0,0,255),cv2.MARKER_CROSS,14,1)
    for X in range((x//st+1)*st,x+w,st): cv2.putText(a,str(X),(int((X-x)*s)-22,14),0,.5,(0,0,220),1,cv2.LINE_AA)
    for Y in range((y//st+1)*st,y+h,st): cv2.putText(a,str(Y),(1,int((Y-y)*s)+5),0,.5,(0,0,220),1,cv2.LINE_AA)
    cv2.imwrite(out,a)
if __name__=='__main__':
    if len(sys.argv)>1:
        v=sys.argv;tile(*map(int,v[1:5]),v[6],float(v[5]),int(v[7]) if len(v)>7 else 200)
    else:
        for j in range(5):
            for i in range(5): tile(i*1600,j*1350,1600,1350,f'/tmp/w_map2/tmp/t{j}{i}.png')
