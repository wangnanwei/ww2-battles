import cv2,sys
# crop.py x0 y0 w h scale out  (底图像素) 
x,y,w,h=map(int,sys.argv[1:5]);s=float(sys.argv[5]);im=cv2.imread('/tmp/w_map2/out/base.png' if len(sys.argv)<8 else sys.argv[7])[y:y+h,x:x+w]
cv2.imwrite(sys.argv[6],cv2.resize(im,None,fx=s,fy=s,interpolation=cv2.INTER_AREA if s<1 else cv2.INTER_CUBIC))
