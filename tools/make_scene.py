import cairosvg, random, math, numpy as np
from PIL import Image, ImageFilter
random.seed(7); W,H=1920,1140
R=lambda x,y,w,h,f,o=1,rx=0:f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{f}" opacity="{o}" rx="{rx}"/>'
s=[R(0,0,W,H,'#d3c498')]
for _ in range(900):
    s.append(f'<ellipse cx="{random.random()*W:.0f}" cy="{random.random()*800:.0f}" rx="{random.uniform(8,60):.0f}" ry="{random.uniform(4,20):.0f}" fill="{random.choice(["#c9b986","#dccfa8","#cdbf90"])}" opacity=".35"/>')
# streets
hs=[95,270,455,650]; vs=[70,330,760,1120,1480,1850]
for y in hs: s.append(R(0,y-19,W,38,'#a99a72',.55)+R(0,y-15,W,30,'#e9dfc0'))
for x in vs: s.append(R(x-17,0,34,775,'#a99a72',.55)+R(x-13,0,26,775,'#e9dfc0'))
for y in hs: s.append(R(0,y-15,W,30,'#e9dfc0'))
s.append(R(0,727,W,48,'#b8aa84')+R(0,770,W,12,'#7b6f55'))   # quay
keep=[(120,120,270,290),(110,480,300,160),(380,180,360,270),(380,480,420,170),(800,480,560,170),(1130,180,340,270),(1500,110,340,330),(900,540,200,110)]
def free(x,y,w,h): return all(x+w<a or x>a+c or y+h<b or y>b+d for a,b,c,d in keep)
roofs=[('#8b6a55','#6f5242'),('#77797a','#5c5e60'),('#9a7257','#7b5843'),('#6d6f73','#54565b')]
ys=[(0,76),(114,251),(289,436),(474,631),(669,722)]; xs=[(0,53),(87,313),(347,743),(777,1103),(1137,1463),(1497,1833),(1867,1920)]
for a,b in ys:
    for c,d in xs:
        y=a+8
        while y+24<b-3:
            x=c+8
            while x<d-22:
                w=random.choice([30,38,46,58]); w=min(w,d-8-x)
                if w>18 and random.random()<.9 and free(x,y,w,24):
                    l,k=random.choice(roofs)
                    s.append(R(x+4,y+5,w,24,'#4a3f2a',.38)+R(x,y,w,12,l)+R(x,y+12,w,12,k)+R(x,y+11,w,1.6,'#c2ab8e',.6))
                    if random.random()<.3: s.append(R(x+w*.6,y+3,5,6,'#3c332a'))
                x+=w+4
            y+=31
for _ in range(150):
    x,y=random.random()*W,random.random()*715
    if any(abs(y-h)<26 for h in hs) or any(abs(x-v)<24 for v in vs) or not free(x-8,y-8,16,16): continue
    s.append(f'<circle cx="{x+3:.0f}" cy="{y+4:.0f}" r="9" fill="#4a3f2a" opacity=".3"/><circle cx="{x:.0f}" cy="{y:.0f}" r="8.5" fill="#6f8150"/><circle cx="{x-2.5:.0f}" cy="{y-2.5:.0f}" r="4.5" fill="#8d9e68"/>')
s.append('<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5b8792"/><stop offset="1" stop-color="#3f6877"/></linearGradient></defs>'+R(0,782,W,358,'url(#g)')+R(0,782,W,16,'#2f4f5a',.45))
for _ in range(230):
    x,y=random.random()*W,random.uniform(806,1132); w=random.uniform(16,70)
    s.append(f'<path d="M{x:.0f} {y:.0f} q{w/4:.0f} -4 {w/2:.0f} 0 t{w/2:.0f} 0" fill="none" stroke="#a9c8cb" stroke-width="1.6" opacity="{random.uniform(.18,.5):.2f}"/>')
for x in (300,980,1690): s.append(R(x,770,74,64,'#6d5a40')+''.join(R(x,772+i*10,74,1.5,'#453824') for i in range(6)))
r=92
for j in range(9):
    for i in range(14):
        cx=i*r*math.sqrt(3)+(j%2)*r*math.sqrt(3)/2; cy=j*r*1.5
        if cy<770: s.append('<path d="M'+' L'.join(f'{cx+r*math.cos(math.radians(60*k+30)):.1f} {cy+r*math.sin(math.radians(60*k+30)):.1f}' for k in range(6))+'z" fill="none" stroke="#5a4c2e" stroke-width="1.3" opacity=".23"/>')
svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}">'+''.join(s)+'</svg>'
cairosvg.svg2png(bytestring=svg.encode(),write_to='assets/field.png',output_width=W*2)
# grade to an aged, overcast look
import cv2
im=np.asarray(Image.open('assets/field.png').convert('RGB')).astype(np.float32)/255; H_,W_=im.shape[:2]; rg=np.random.default_rng(5)
def nz(*sc):
    o=np.zeros((H_,W_),np.float32)
    for q,k in sc: o+=cv2.resize(rg.standard_normal((H_//q+3,W_//q+3)).astype(np.float32),(W_,H_),interpolation=cv2.INTER_CUBIC)*k
    return o
g=im.mean(2,keepdims=True); im=g+(im-g)*.55
edge=g[...,0]; rel=cv2.Sobel(cv2.GaussianBlur(edge,(0,0),1.6),cv2.CV_32F,1,0)+cv2.Sobel(cv2.GaussianBlur(edge,(0,0),1.6),cv2.CV_32F,0,1)
im*=(.77+.05*nz((160,.6),(44,.5),(11,.4),(3,.35)))[...,None]; im-=(np.clip(rel,-.6,.6)*.05)[...,None]
im=im*np.array([1.0,.975,.93],np.float32); Image.fromarray((im.clip(0,1)*255).astype(np.uint8)).save('assets/field.png')
# soft particle sprites
n=256; y,x=np.mgrid[-1:1:n*1j,-1:1:n*1j].astype(np.float32); d=np.hypot(x,y)
def fbm(seed):
    r_=np.random.default_rng(seed); o=np.zeros((n,n),np.float32)
    for q,k in((5,.5),(10,.28),(21,.16),(43,.09)): o+=cv2.resize(r_.random((q,q)).astype(np.float32),(n,n),interpolation=cv2.INTER_CUBIC)*k
    return o
for k in range(4):
    f=fbm(k*3+1); a_=np.clip((f-.30-.66*np.clip(d-.05,0,1)**1.25)*3.2,0,1); a_=cv2.GaussianBlur(a_*a_*(3-2*a_),(0,0),4); gx,gy=np.gradient(cv2.GaussianBlur(f*a_,(0,0),3)); lit=np.clip(.80-(gx+gy)*16,.42,1.15)
    Image.fromarray(np.dstack([np.clip(lit*225,0,255)]*3+[a_*225]).astype(np.uint8),'RGBA').save(f'assets/smoke{k}.png')
g=np.clip(1-d,0,1)**2.2; Image.fromarray(np.dstack([np.full((n,n),255)]*3+[g*255]).astype(np.uint8),'RGBA').save('assets/glow.png')
# muzzle flame, points right, root at the left edge
u=(x+1)/2; wd=.62*np.sqrt(np.clip(u,0,1))*np.clip(1-u,0,1)**.8+.02
for k in range(3):
    f=fbm(40+k); q=np.clip(1-np.abs(y+(f-.5)*.5*u)/(wd*(.7+f*.9)),0,1); a_=np.clip(q*1.7*(1.25-u),0,1)*np.clip((1-u)*6,0,1)*np.clip(u*30,0,1); c=np.clip(q*(1.35-u),0,1)[...,None]
    col=np.array([1,.42,.10])*(1-c)+np.array([1,.90,.66])*c; Image.fromarray(np.dstack([col*255,a_*255]).astype(np.uint8),'RGBA').save(f'assets/flame{k}.png')
