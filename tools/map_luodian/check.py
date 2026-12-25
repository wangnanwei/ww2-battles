"""检查图：六角格+地点+描线；整体缩略图；接缝特写；地形图"""
import cv2,json,math,numpy as np,sys
from PIL import Image,ImageDraw,ImageFont
sys.path.insert(0,'/tmp/w_map2/tools');from ov import draw
from grid6 import *
O=S0+'out/';F=lambda n:ImageFont.truetype('/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc' if __import__('os').path.exists('/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc') else '/usr/share/fonts/opentype/noto/NotoSansCJK-Black.ttc',n)
g=json.load(open(O+'grid.json'));pl=json.load(open(O+'places.json'));b=cv2.imread(O+'base.png')
def save(im,n,L=2000):
    h,w=im.shape[:2];s=min(1,L/max(h,w));im=cv2.resize(im,None,fx=s,fy=s,interpolation=cv2.INTER_AREA) if s<1 else im
    cv2.imwrite(O+n,im,[cv2.IMWRITE_JPEG_QUALITY,88]);print(n,im.shape)
def hexpts(c,r): x,y=cen(c,r);return np.array([f2b(x+R*math.sin(math.radians(60*i)),y-R*math.cos(math.radians(60*i))) for i in range(6)])
def text(im,L):  # L: (x,y,字,号,色)
    p=Image.fromarray(cv2.cvtColor(im,cv2.COLOR_BGR2RGB));d=ImageDraw.Draw(p)
    for x,y,t,n,c in L: d.text((x,y),t,font=F(n),fill=c,stroke_width=max(2,n//9),stroke_fill=(255,255,255),anchor='mm')
    return cv2.cvtColor(np.array(p),cv2.COLOR_RGB2BGR)
save(b,'检查1_拼图全貌.jpg')
col={'W':(200,150,90),'B':(130,215,245),'T':(70,70,200),'R':(60,120,235),'C':(225,170,70),'V':(110,190,120),'A':(190,225,225)}
s=.25;dr=draw()
def grid(im,fillA,s,num=False):
    o=cv2.resize(im,None,fx=s,fy=s,interpolation=cv2.INTER_AREA);lay=o.copy()
    for r in range(ROWS):
        for c in range(COLS): cv2.fillPoly(lay,[np.round(hexpts(c,r)*s).astype(np.int32)],col[g['terrain'][r][c]])
    o=cv2.addWeighted(lay,fillA,o,1-fillA,0) if fillA else o
    for r in range(ROWS):
        for c in range(COLS): cv2.polylines(o,[np.round(hexpts(c,r)*s).astype(np.int32)],True,(70,70,70),1,cv2.LINE_AA)
    x0,y0=XL*s,YT*s;cv2.rectangle(o,(int(x0),int(y0)),(int(x0+FW/K*s),int(y0+FH/K*s)),(0,0,0),2)
    if num:
        for c in range(0,COLS,2): x,y=np.array(f2b(*cen(c,0)))*s;cv2.putText(o,str(c),(int(x)-6,int(YT*s)+9),0,.38,(0,0,200),1,cv2.LINE_AA)
        for r in range(0,ROWS,2): x,y=np.array(f2b(*cen(0,r)))*s;cv2.putText(o,str(r),(2,int(y)+4),0,.38,(0,0,200),1,cv2.LINE_AA)
    return o
def names(s,n=17): return [(p['scan'][0]*s,p['scan'][1]*s-14,p['name'],n if p['level']==1 else n-4,(150,0,0) if p['kind'] not in('河','堤') else (0,50,160)) for p in pl if 'scan' in p and p['level']<=2]
a=grid(dr,0,s,True)
for p in pl:
    if 'scan' in p and p['kind'] not in('河','堤'): cv2.circle(a,(int(p['scan'][0]*s),int(p['scan'][1]*s)),4,(0,0,255),-1)
save(text(a,names(s)),'检查2_六角格_描线_地点.jpg')
a=grid(dr,.62,s,True);leg=[('长江','W'),('江滩','B'),('镇','T'),('公路','R'),('较宽河浜','C'),('村庄','V'),('农田','A')]
x=1290;ll=[]
for t,k in leg: cv2.rectangle(a,(x,30),(x+26,52),col[k],-1);cv2.rectangle(a,(x,30),(x+26,52),(0,0,0),1);ll.append((x+13,68,t+' %.0f%%'%g['percent_all'].get(k,0),14,(0,0,0)));x+=100
save(text(a,names(s,16)+ll),'检查3_地形初判.jpg')
# 局部：罗店、江岸、月浦  1:1
def part(x,y,w,h,n,z=1.0):
    o=dr[y:y+h,x:x+w].copy()
    for r in range(ROWS):
        for c in range(COLS): cv2.polylines(o,[np.round(hexpts(c,r)-[x,y]).astype(np.int32)],True,(60,60,60),2,cv2.LINE_AA)
    L=[(p['scan'][0]-x,p['scan'][1]-y-24,p['name'],30,(150,0,0)) for p in pl if 'scan' in p and x<p['scan'][0]<x+w and y<p['scan'][1]<y+h and p['kind']!='河']
    save(text(o,L),n)
part(2600,3500,2000,1700,'检查4_罗店局部.jpg');part(3600,0,2000,1500,'检查5_登陆江岸局部.jpg');part(6000,3000,2000,1700,'检查6_月浦局部.jpg')
# 接缝
def seam(r,n): save(np.vstack([np.vstack([cv2.resize(q,None,fx=1.6,fy=1.6,interpolation=cv2.INTER_CUBIC),np.full((8,int(q.shape[1]*1.6),3),255,np.uint8)]) for q in r]),n)
seam([b[4400:4600,3000:4100],b[4400:4600,5600:6700],np.ascontiguousarray(np.rot90(b[200:1300,2150:2350])),np.ascontiguousarray(np.rot90(b[4300:5400,2150:2350]))],'检查7_接缝特写.jpg')
