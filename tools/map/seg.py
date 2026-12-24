import cv2,numpy as np
im=cv2.imread('/home/claude/proj/docs/资料/shanghai_1937_game_area.jpg')
f=cv2.bilateralFilter(cv2.medianBlur(im,5),9,28,5)
lab=cv2.cvtColor(f.astype(np.float32)/255,cv2.COLOR_BGR2LAB)
np.save('lab.npy',lab.astype(np.float16));cv2.imwrite('f.png',f)
for n,p in dict(paper=(1900,1500),paper2=(800,1550),paper3=(4100,3200),pink=(3310,1860),pinkS=(400,3200),river=(3050,2680),riverN=(4180,600),creek=(1395,1600),wroadZ=(925,1830),wroadP=(2085,2580),wroadE=(1290,1780),oroad=(945,1580),yellow=(1250,430+300),yellow2=(1030,2080),green=(1040,1780),greenS=(650,3500),orange=(1300,1930),black=(1900,2400),park=(1650,350)).items():
    a=lab[p[1]-2:p[1]+3,p[0]-2:p[0]+3].reshape(-1,3);print(n,np.median(a,0).round(1))
