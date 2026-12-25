import cv2,sys
for n in ['pr128bg8106','fx645sg0520','vr953yy0146','vk928tb9377']:
    im=cv2.imread(f'/tmp/w_map2/src/{n}.jpg');print(n,im.shape)
    cv2.imwrite(f'/tmp/w_map2/tmp/{n}_s.jpg',cv2.resize(im,None,fx=.2,fy=.2,interpolation=cv2.INTER_AREA))
