"""接缝误差：接缝两侧 6~22 像素处找深色线条(路、河、界)，直线外推到接缝，两侧配对，看错开多少"""
import cv2,numpy as np,json
from scipy.signal import find_peaks
b=cv2.imread('/tmp/w_map2/out/base.png',0)
def side(a):  # a: 行=离接缝距离(1..), 列=沿接缝位置
    a=cv2.medianBlur(a,3).astype(np.float32);bg=cv2.blur(a,(61,31));d=np.clip(bg-a,0,80)
    def pk(i): p=d[i-2:i+3].mean(0);p=np.convolve(p,[.25,.5,.25],'same');return find_peaks(p,height=9,distance=5,prominence=7)[0]
    A,B,C=pk(7),pk(14),pk(21);out=[]
    for x in A:
        for y in B:
            if abs(y-x)>9: continue
            z=[c for c in C if abs((c-y)-(y-x))<=2]
            if z: out.append((x-(z[0]-x)/14*7,(z[0]-x)/14));break
    return out
res={};allp={}
for nm,up,dn in(('横缝 羅店鎮/劉家行',b[4500-30:4500,2250:8000][::-1],b[4500:4530,2250:8000]),('横缝 婁塘鎮/嘉定城',b[4470:4500,0:2250][::-1],b[4500:4530,0:2250]),
 ('竖缝 婁塘鎮/羅店鎮',b[0:4500,2220:2250].T[::-1],b[0:4500,2250:2280].T),('竖缝 嘉定城/劉家行',b[4500:6750,2220:2250].T[::-1],b[4500:6750,2250:2280].T)):
    U,D=side(up),side(dn);m=[]
    for x,s in U:
        c=[(abs(x-y),y-x,x) for y,t in D if abs(s+t)<.45]   # 两侧斜率应相反(距离轴方向相反)
        if c and min(c)[0]<14: m.append((min(c)[1],x))
    un=[round(x) for x,s in U if not any(abs(x-y)<14 and abs(s+t)<.45 for y,t in D)];print('一侧找到',len(U),'条，配上',len(m),'条，没配上的位置',un)
    e=np.array([q[0] for q in m]);res[nm]=dict(n=len(e),shift_m=round(float(np.median(e)*2),1),abs_med_m=round(float(np.median(abs(e))*2),1),p90_m=round(float(np.percentile(abs(e),90)*2),1))
    print(nm,res[nm]);bins=np.array([q[1] for q in m])//1125;print('   分段中位(米)',[round(float(np.median(e[bins==i])*2),1) for i in np.unique(bins)])
json.dump(res,open('/tmp/w_map2/tmp/seam.json','w'),ensure_ascii=False)
