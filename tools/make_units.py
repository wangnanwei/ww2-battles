"""Unit artwork, version 2: realistic proportions, volumetric shading, weathering.
Every part is a flat vector shape; the script turns each part into a rounded, lit surface."""
import cairosvg, io, math, zlib, numpy as np, cv2
from PIL import Image
OUT='assets/units/'; S=4
rng=np.random.default_rng(37)
def limb(x1,y1,x2,y2,w1,w2,f):
    a=math.atan2(y2-y1,x2-x1); n=(-math.sin(a),math.cos(a)); r1,r2=w1/2,w2/2
    return (f'<path d="M{x1+n[0]*r1:.1f} {y1+n[1]*r1:.1f} L{x2+n[0]*r2:.1f} {y2+n[1]*r2:.1f} A{r2} {r2} 0 0 0 {x2-n[0]*r2:.1f} {y2-n[1]*r2:.1f} L{x1-n[0]*r1:.1f} {y1-n[1]*r1:.1f} A{r1} {r1} 0 0 0 {x1+n[0]*r1:.1f} {y1+n[1]*r1:.1f}z" fill="{f}"/>')
P=lambda d,f:f'<path d="{d}" fill="{f}"/>'
C=lambda x,y,r,f:f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{f}"/>'
R=lambda x,y,w,h,f,rx=0:f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{f}"/>'
def noise(h,w,scales=((90,.5),(28,.3),(7,.2))):
    o=np.zeros((h,w),np.float32)
    for s,k in scales: o+=cv2.resize(rng.standard_normal((h//s+3,w//s+3)).astype(np.float32),(w,h),interpolation=cv2.INTER_CUBIC)*k
    return o
def raster(body,w,h):
    svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{body}</svg>'
    return np.asarray(Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(),output_width=w*S,output_height=h*S))).convert('RGBA')).astype(np.float32)/255
def build(name,w,h,layers,dust=0.0,out=3,keep=False):
    """layer = (svg, bevel radius, metal 0..1, options). The noise is drawn from a seed of the picture's name, so that
    the same man drawn again with another face differs from the first only in the face (see make_faces).
    keep: return the picture (RGBA, 8 bit) instead of saving it."""
    global rng; rng=np.random.default_rng(zlib.crc32(name.encode()))
    H,W=h*S,w*S; col=np.zeros((H,W,3),np.float32); al=np.zeros((H,W),np.float32); L=np.array([-.45,-.72,.53]); L/=np.linalg.norm(L)
    for ly in layers:
        body,bev,metal=ly[:3]; o=ly[3] if len(ly)>3 else {}
        im=raster(body,w,h); a=im[...,3]; c=np.where(a[...,None]>0,im[...,:3],0)
        if 'camo' in o:
            n1=noise(H,W,((60,1),)); n2=noise(H,W,((75,1),))
            base=c.copy(); lum=base.mean(2,keepdims=True)
            for n_,cc in((n1,o['camo'][0]),(n2,o['camo'][1])):
                m=cv2.GaussianBlur((n_>.55).astype(np.float32),(0,0),1.6)[...,None]; c=c*(1-m)+np.array(cc,np.float32)*(lum/.42)*m
        d=cv2.distanceTransform((a>.5).astype(np.uint8),cv2.DIST_L2,5); b=bev*S; hgt=np.sqrt(np.maximum(b*b-(b-np.minimum(d,b))**2,0)); hgt=cv2.GaussianBlur(hgt,(0,0),max(1.2,b*.16))+noise(H,W,((14,.5),(5,.35)))*(.55 if metal<.5 else .3)
        gx=cv2.Sobel(hgt,cv2.CV_32F,1,0,ksize=3)/8; gy=cv2.Sobel(hgt,cv2.CV_32F,0,1,ksize=3)/8; nz=1/np.sqrt(gx*gx+gy*gy+1); nx,ny=-gx*nz,-gy*nz
        lam=np.clip(nx*L[0]+ny*L[1]+nz*L[2],0,1); spec=np.clip(nx*-.3+ny*-.5+nz*.81,0,1)**24*metal
        sh=(.36+.98*lam)*(1+.07*noise(H,W))
        c=np.clip(c*sh[...,None]+spec[...,None]*.26,0,1)
        if metal>.5: # chipped edges
            e=((d>0)&(d<2.2)&(noise(H,W,((9,1),))>.8))[...,None]; c=np.where(e,c*.4+.36,c)
        if o.get('shadow',True) and al.any():
            sm=cv2.GaussianBlur(np.roll(np.roll(a,int(2.2*S),0),int(1.4*S),1),(0,0),2.2*S)*.55; col*=(1-sm*(1-a))[...,None]
        col=col*(1-a[...,None])+c*a[...,None]; al=al*(1-a)+a
    if dust:
        yy=np.linspace(0,1,H,dtype=np.float32)[:,None]; m=np.clip((yy-.45)*1.6+noise(H,W)*.35,0,1)*dust; col=col*(1-m[...,None])+np.array([.47,.41,.31],np.float32)*m[...,None]*(.55+.6*col.mean(2,keepdims=True))
    g=col.mean(2,keepdims=True); col=np.clip((g+(col-g)*.82-.02)*1.06,0,1); col*=(1+rng.standard_normal((H,W,1)).astype(np.float32)*.022)
    pm=np.dstack([np.clip(col,0,1)*al[...,None],al]); pm=cv2.resize(pm,(int(w*out),int(h*out)),interpolation=cv2.INTER_AREA); aa=pm[...,3:]
    pic=(np.dstack([np.where(aa>1e-3,pm[...,:3]/np.maximum(aa,1e-3),0),aa]).clip(0,1)*255).astype(np.uint8)
    if keep: return pic
    Image.fromarray(pic,'RGBA').save(OUT+name+'.png')

# ---- faces (docs/改动记录.md, "近景特写") ----
# A man's face in profile, looking right, in the same measure as the head of soldier() and man(). Up close the player
# should read how the man is: 'tense' (holding, under fire; the face painted into every picture), 'shout' (attacking,
# charging), 'hurt' (wounded: eye squeezed shut, teeth clenched, a field dressing round the jaw) and 'tired' (heavy
# lids, slack mouth, grime and stubble). Always three layers, whatever the face: the skin, what lies on the skin (the
# dressing), and the features. So the noise of build() is drawn the same way for every face, and the pictures of one
# man differ only round the face.
FACES=('tense','shout','hurt','tired')
SKIN_PATH='M124 42 Q150 36 154 51 L158 59 L154 61 Q154 65 152 70 Q146 76 137 73 Q125 70 123 58z'
def mix(a,b,t): return '#%02x%02x%02x'%tuple(int(int(a[i:i+2],16)*(1-t)+int(b[i:i+2],16)*t) for i in(1,3,5))
def poly(pts,f,op=1): return f'<path d="M{" L".join(f"{x:.2f} {y:.2f}" for x,y in pts)}z" fill="{f}" fill-opacity="{op}"/>'
def face(expr,skin,head):
    dark='#1e1510'; crease=mix(skin,'#24130b',.72); lip=mix(skin,'#3a1a10',.6)
    brow=lambda x0,y0,x1,y1,w0,w1,c='#2a1d15': limb(x0,y0,x1,y1,w0,w1,c)        # thick at the back, thinner towards the nose
    skin_path=SKIN_PATH; back=''; f=''
    strap=head in('m35','jp','jpn','brodie','douli')
    if expr=='tense':        # brows drawn down towards the nose, eyes narrowed, mouth shut tight
        f+=brow(144.6,53.2,153.6,54.8,2.6,1.9)
        f+=poly([(148.0,56.7),(150.6,55.6),(153.5,56.0),(150.8,57.5)],dark)+limb(147.8,55.2,153.2,54.9,.8,.6,crease)
        f+=limb(155.0,60.6,151.8,64.2,.9,.6,crease)+limb(149.4,66.5,154.4,65.5,1.5,1.2,lip)+limb(149.0,67.0,150.1,66.4,.9,.9,lip)
    elif expr=='shout':      # the jaw dropped, mouth wide open, brows hard down, eyes wide
        skin_path='M124 42 Q150 36 154 51 L158 59 L154 61 Q154.8 62.6 153.8 63.4 L149.4 65.6 L153.4 71 Q154 75 151 77 Q144 80.5 136 75.5 Q125 70 123 58z'
        f+=poly([(153.8,63.4),(149.4,65.6),(153.4,71.0),(155.6,70.2),(156.2,64.4)],'#2b1410')
        f+=poly([(153.7,63.7),(150.3,65.3),(150.9,66.1),(155.0,64.5)],'#d3c8b3')+poly([(152.6,70.6),(151.0,69.4),(152.0,69.0),(154.8,70.0)],'#c5baa4')
        f+=brow(144.2,52.4,153.8,55.6,3.0,2.2,'#241811')+limb(153.8,52.4,154.4,54.8,.9,.7,crease)
        f+=poly([(147.6,57.0),(150.2,55.1),(153.8,55.8),(151.4,58.4)],'#d9ceb8')+C(152.3,56.5,1.25,dark)+limb(147.4,56.9,153.8,55.5,.9,.8,dark)
        f+=limb(155.3,60.4,150.8,64.8,1.2,.8,crease)+limb(149.0,59.0,152.8,59.5,.8,.6,crease)
    elif expr=='hurt':       # pale, a field dressing wound over the head and one eye, teeth clenched
        skin=mix(skin,'#bcae9c',.38); crease=mix(skin,'#24130b',.65)
        f+=poly([(149.2,64.9),(154.6,64.4),(154.7,67.2),(149.4,67.4)],'#d5cab6')+limb(149.2,64.9,154.6,64.4,.9,.9,'#3a2018')+limb(149.4,67.4,154.7,67.2,.9,.9,'#3a2018')+limb(149.3,66.1,154.6,65.8,.6,.6,'#6a4a3a')
        f+=limb(155.2,60.4,151.4,64.0,1.0,.7,crease)+limb(148.4,61.0,145.0,63.2,.8,.5,crease)
        band='#ddd5c3'; fold='#a39a85'
        f+=poly([(133.0,61.5),(136.4,55.0),(146.0,51.4),(157.0,49.6),(157.6,56.4),(147.6,59.4),(138.6,63.6)],band)
        f+=limb(137.4,60.6,146.6,56.0,.9,.7,fold)+limb(146.0,53.4,155.8,51.8,.9,.7,fold)
    elif expr=='tired':      # heavy lids, dark under the eyes, mouth slack, grime and stubble
        f+=brow(144.6,54.0,153.6,53.4,2.2,1.6,'#2e2118')
        f+=f'<ellipse cx="150.6" cy="58.8" rx="3.6" ry="1.7" fill="#3a2418" fill-opacity=".55"/>'
        f+=poly([(148.4,57.2),(153.3,56.8),(151.2,58.2)],dark)+C(151.6,57.4,.8,dark)+limb(147.8,56.7,153.8,56.2,2.0,1.6,mix(skin,'#3a2216',.35))
        f+=poly([(150.4,66.0),(154.4,65.3),(154.6,67.2),(150.6,67.0)],'#3a2018')+limb(150.6,67.6,154.4,67.8,1.0,.8,lip)
        f+=limb(154.8,61.0,152.0,64.6,.9,.6,crease)
        r_=np.random.default_rng(11)
        dots=''.join(C(r_.uniform(136,156),r_.uniform(61,76),r_.uniform(.22,.36),'#3e2f25') for _ in range(110))
        f+=f'<clipPath id="fc"><path d="{skin_path}"/></clipPath><g clip-path="url(#fc)" opacity=".5">{dots}<ellipse cx="146" cy="69" rx="7" ry="4.5" fill="#4a3a2c" fill-opacity=".4"/><ellipse cx="140" cy="60" rx="4" ry="6" fill="#4a3a2c" fill-opacity=".3"/></g>'
    if strap: f+=P('M126 56 L142 72 L139.5 74 L123 59z','#33271a')
    return [(P(skin_path,skin),9,0),(back,2.5,0),(f,.8,0,dict(shadow=False))]


# ---- what tells the armies apart (docs/改动记录.md, "一眼认出各军") ----
# head: 'm35' German helmet; 'jp' / 'jpn' Japanese Type 90 helmet with the army's star / the navy's anchor; 'brodie' the
# flat British "saucer" helmet; 'peaked' the Northeast Army's peaked cap with a stiff crown; 'cap' soft cloth cap with a
# short peak; 'douli' a wide conical bamboo hat (斗笠) worn on the head. vest: canvas ammunition pouches on the chest and
# stick grenades in the belt (德械师); collar: the sailor's white undershirt at the neck (海军陆战队); dadao: a broadsword
# (大刀) strapped across the back. All of these are drawn in the measure of the standing man of soldier(), head and body
# as they are before any turning.
def head_layers(head,helm,shade):
    L=[]
    if head=='cap':     # soft cloth cap with a short peak
        L.append((P('M120 54 Q118 38 124 32 L152 30 Q157 36 157 48 L168 51 Q160 55 150 54 Q136 56 120 54z',helm),10,.1)); L.append((limb(121,52,156,50,3,3,shade(.7))+C(149,41,2.4,'#8a7a4a'),1,.3,dict(shadow=False)))
    elif head=='peaked':     # stiff crown wider at the top, dark band, black peak, badge
        L.append((P('M121 52 L119 40 Q112 34 116 28 Q138 22 162 27 Q166 33 158 40 L157 51 Q138 54 121 52z',helm),9,.1))
        L.append((P('M121 44 L158 42 L157 51 Q138 54 121 52z','#2f2b20')+P('M154 48 Q168 49 173 55 Q162 56 152 53z','#151412')+C(150,36,3.0,'#c9b36a')+C(150,36,1.4,'#4a5a8a'),2,.5,dict(shadow=False)))
    elif head=='brodie':     # a shallow dome on a wide flat brim
        L.append((P('M108 50 Q110 46 122 45 Q122 26 139 25 Q156 26 157 44 Q170 45 172 50 Q168 55 140 55 Q112 55 108 50z',helm),12,.4))
        L.append((limb(110,51,170,51,1.6,1.6,shade(.6))+C(139,30,1.3,'#2c302b'),.8,.4,dict(shadow=False)))
    elif head=='douli':      # a wide cone of split bamboo, worn low
        L.append((P('M92 56 Q100 50 116 40 Q132 26 139 18 Q147 26 162 39 Q178 50 188 56 Q182 60 140 59 Q98 60 92 56z','#b39858'),10,0))
        L.append((''.join(limb(139,19,92+k*12,57,1.0,1.4,'#8a7342') for k in range(9))+limb(96,56,184,56,2.2,2.2,'#7d6838')+limb(112,40,166,40,1.2,1.2,'#9c844c'),1,0,dict(shadow=False)))
    elif head=='m35':
        L.append((P('M117 62 Q109 30 134 25 Q157 26 159 45 L166 50 L147 50 Q138 52 135 63 Q126 66 117 62z',helm),13,.4)); L.append((C(131,43,1.6,'#2c302b')+limb(118,60,134,61,1.3,1.3,'#2c302b'),.8,.4,dict(shadow=False)))
    else:                    # Japanese: the army's five-pointed star or the navy's anchor on the front
        L.append((P('M116 53 Q112 25 137 24 Q159 26 160 47 L167 52 Q142 51 112 57z',helm),13,.35))
        if head=='jpn':
            badge=limb(153,34,153,46,1.6,1.6,'#c9a94e')+limb(149,36,157,36,1.4,1.4,'#c9a94e')+P('M147.5 42 Q153 50 158.5 42 L157 41.6 Q153 47 149 41.6z','#c9a94e')
        else:
            badge='<polygon points="'+' '.join(f'{153+(3.4 if k%2==0 else 1.4)*math.sin(k*math.pi/5):.2f},{40-(3.4 if k%2==0 else 1.4)*math.cos(k*math.pi/5):.2f}' for k in range(10))+'" fill="#b8994e"/>'
        L.append((badge,1,.8,dict(shadow=False)))
    return L
def back_layers(dadao):
    """Drawn behind the body, after the pack: the broadsword across the back, hilt over the shoulder."""
    if not dadao: return []
    blade=P('M80 76 L90 77 L80 150 Q72 162 64 156 L70 76z','#6f7376')+limb(86,78,76,152,1.4,1.4,'#b2b6b6')+limb(70,78,64,152,2,2,'#5d6062')
    hilt=limb(102,26,85,74,7,7,'#3a2a1c')+limb(74,74,94,78,5,5,'#5a5040')+'<circle cx="104" cy="21" r="6" fill="none" stroke="#6b6050" stroke-width="2.6"/>'+limb(104,26,96,42,3.4,1.8,'#9a2b22')+limb(106,27,108,44,3,1.6,'#8a2b22')
    return [(blade,2.5,.7),(hilt,2.5,.3)]
def chest_layers(vest,collar):
    L=[]
    if collar: L.append((P('M127 71 L141 73 L134 84z','#e4e0d4'),1.5,0))
    if vest:
        L.append((R(126,92,24,44,'#8e8667',4)+R(100,98,18,34,'#857d5f',3),4,0))
        L.append((''.join(limb(127,95+i*11,149,95+i*11,1.2,1.2,'#5e573f') for i in range(4))+limb(101,113,117,113,1.2,1.2,'#5e573f'),.8,0,dict(shadow=False)))
        L.append((limb(110,152,108,124,4,4,'#6b4a2c')+R(104,146,11,16,'#3d4034',2)+limb(119,152,119,126,4,4,'#6b4a2c')+R(114,147,11,16,'#3d4034',2),3,.4))
    return L
def soldier(name,uni,uni2,helm,wrap,shoe,skin,m35,rifle_len,pose,head=None,sandals=False,straw=False,carry='aim',pack=True,expr='tense',keep=False,vest=False,collar=False,dadao=False,nopack=False):
    pack=pack and not nopack
    """head: 'm35' (German helmet), 'jp' or 'cap' (soft cloth cap with a short peak); sandals: straw sandals on bare feet;
    straw: a straw hat hung on the back; carry 'slung': rifle on the shoulder, arm swinging (marching)."""
    head=head or ('m35' if m35 else 'jp')
    shade=lambda k:'#%02x%02x%02x'%tuple(min(255,int(int(uni[i:i+2],16)*k)) for i in(1,3,5)); dk=shade(.7); LY=[]; A=LY.append
    kneel=pose!='stand'
    if kneel: hip=(112,212); kb,fb=(98,284),(44,301); kf,ff=(166,222),(168,298)
    else:     hip=(114,176); kb,fb=(88,240),(56,303); kf,ff=(152,236),(154,303)
    dy=hip[1]-176; T=lambda x,y:(x,y+dy)
    def fold(x,y,w,ang,c): # short darker crease
        a_=math.radians(ang); return limb(x,y,x+w*math.cos(a_),y+w*math.sin(a_),3.4,1.2,c)
    boot=lambda f:P(f'M{f[0]-8} {f[1]-4} L{f[0]+7} {f[1]-6} Q{f[0]+10} {f[1]+2} {f[0]+22} {f[1]+6} Q{f[0]+26} {f[1]+13} {f[0]+20} {f[1]+14} H{f[0]-8} Q{f[0]-12} {f[1]+6} {f[0]-8} {f[1]-4}z',shoe)
    if sandals:      # bare foot on a straw sole, two straps
        boot=lambda f:(P(f'M{f[0]-7} {f[1]-4} L{f[0]+6} {f[1]-5} Q{f[0]+12} {f[1]+3} {f[0]+21} {f[1]+7} Q{f[0]+24} {f[1]+11} {f[0]+18} {f[1]+11} H{f[0]-7} Q{f[0]-10} {f[1]+4} {f[0]-7} {f[1]-4}z',skin)
            +R(f[0]-10,f[1]+10,34,4.5,'#b49a5e',2)+limb(f[0]+2,f[1]-2,f[0]+12,f[1]+10,2.4,2.4,'#8a7444')+limb(f[0]-5,f[1]-3,f[0]-6,f[1]+10,2.4,2.4,'#8a7444'))
    A((boot(fb),4,.25)); A((limb(*kb,*fb,22,13,wrap),6,0)); A((limb(*hip,kb[0],kb[1],36,25,dk),11,0)); A((fold(kb[0]-8,kb[1]-6,17,15,shade(.5))+fold(hip[0]-16,hip[1]+22,18,40,shade(.52)),1.6,0,dict(shadow=False)))
    if pack:
        A((P(f'M74 {92+dy} Q74 {84+dy} 82 {83+dy} L108 {82+dy} L110 {134+dy} L84 {137+dy} Q76 {136+dy} 75 {128+dy}z','#584d36')+limb(*T(78,84),*T(106,80),15,15,'#6b5f44'),8,0))
        A((limb(*T(80,77),*T(80,92),3,3,'#352a1c')+limb(*T(100,74),*T(100,90),3,3,'#352a1c'),1.5,.2))
    if straw:        # a wide straw hat hung on the back by its cord
        A((f'<ellipse cx="86" cy="{100+dy}" rx="17" ry="34" fill="#b99c5c"/>',7,0)); A((f'<ellipse cx="86" cy="{100+dy}" rx="7" ry="14" fill="#a3874c"/>'+''.join(f'<ellipse cx="86" cy="{100+dy}" rx="{k*4}" ry="{k*8}" fill="none" stroke="#8e7543" stroke-width="1.2"/>' for k in (2,3,4)),2,0,dict(shadow=False)))
        A((limb(*T(92,68),*T(118,78),2,2,'#6d5a33'),1,0,dict(shadow=False)))
    for ly in back_layers(dadao): A((f'<g transform="translate(0,{dy})">{ly[0]}</g>',)+ly[1:])
    if carry=='slung':      # rifle on the shoulder, muzzle up behind the head
        A((limb(*T(70,150),*T(150,8),7,5,'#523520')+limb(*T(112,82),*T(152,4),4.5,4,'#2a2b2c'),3,.6))
    A((boot(ff),4,.25)); A((limb(*kf,*ff,23,13,wrap),6,0)); A((''.join(limb(kf[0]+(ff[0]-kf[0])*t-9,kf[1]+(ff[1]-kf[1])*t+3,kf[0]+(ff[0]-kf[0])*t+9,kf[1]+(ff[1]-kf[1])*t-3,1.6,1.6,'#4a4538') for t in(.25,.42,.59,.76)),.8,0,dict(shadow=False)))
    A((limb(hip[0]+8,hip[1],*kf,38,26,uni),11,0)); A((fold(kf[0]-14,kf[1]-9,20,25,shade(.55))+fold(hip[0]+12,hip[1]+14,20,30,shade(.55)),1.6,0,dict(shadow=False)))
    if carry=='slung': A((limb(*T(126,90),*T(146,122),23,18,dk)+limb(*T(146,122),*T(132,98),17,12,dk),7,0))
    else: A((limb(*T(126,90),*T(166,116),23,18,dk)+limb(*T(166,116),*T(206,103),17,12,dk),7,0))
    A((P(f'M100 {80+dy} Q112 {66+dy} 134 {70+dy} Q152 {78+dy} 153 {102+dy} Q153 {126+dy} 146 {146+dy} L150 {186+dy} Q126 {197+dy} 94 {188+dy} L97 {146+dy} Q90 {112+dy} 100 {80+dy}z',uni),17,0))
    A((fold(122,132+dy,24,-12,shade(.6))+fold(104,140+dy,22,14,shade(.6))+fold(128,166+dy,16,70,shade(.62))+fold(108,166+dy,18,95,shade(.62))+fold(136,108+dy,16,35,shade(.62)),1.8,0,dict(shadow=False)))
    A((P(f'M95 {147+dy} L147 {146+dy} L148 {155+dy} L95 {157+dy}z','#33271a')+R(128,141+dy,13,15,'#46351f',2)+R(113,142+dy,13,15,'#46351f',2)+limb(*T(104,82),*T(140,146),4.4,4.4,'#33271a')+R(143,147+dy,5,7,'#7d7050',1),3,.25))
    for ly in chest_layers(vest,collar): A((f'<g transform="translate(0,{dy})">{ly[0]}</g>',)+ly[1:])
    A((R(88,160+dy,24,27,uni2,4)+R(88,160+dy,24,10,shade(.8),3),5,0)); A((C(106,181+dy,10,'#4a4836')+R(103,168+dy,6,6,'#2f2c20',1),6,.2))
    A((limb(*T(125,78),*T(134,62),21,19,skin),7,0)); A((P(f'M108 {76+dy} Q124 {68+dy} 140 {74+dy} L142 {81+dy} Q124 {77+dy} 108 {84+dy}z',shade(.88)),4,0))
    for ly in face(expr,skin,head): A((f'<g transform="translate(0,{dy})">{ly[0]}</g>',)+ly[1:])
    for ly in head_layers(head,helm,shade): A((f'<g transform="translate(0,{dy})">{ly[0]}</g>',)+ly[1:])
    if carry=='slung':        # near arm swings back, hand on the sling
        A((limb(*T(124,90),*T(114,132),23,18,uni)+limb(*T(114,132),*T(122,166),17,12,uni),8,0)); A((C(124,170+dy,7,skin),4,0))
        A((fold(118,110+dy,16,80,shade(.58)),1.5,0,dict(shadow=False)))
    elif kneel and pose!='kneel':
        A((limb(*T(120,92),*T(148,130),24,18,uni)+limb(*T(148,130),*T(192,120),17,11,uni),8,0)); A((C(197,119+dy,6.5,skin),4,0))
    else:
        x0=126; m=x0+rifle_len; y0,y1=93+dy,82+dy; yl=lambda x:y0+(y1-y0)*(x-x0)/(m-x0)
        A((P(f'M{x0-6} {y0-6} L{x0+30} {yl(x0+30)-2} L{m-26} {yl(m-26)-1} L{m-26} {yl(m-26)+4.4} L{x0+62} {yl(x0+62)+7.5} L{x0+36} {yl(x0+36)+9} L{x0} {y0+14}z','#523520'),4,.25))
        A((P(f'M{x0+34} {yl(x0+34)-3.6} L{m} {yl(m)-2.2} L{m} {yl(m)+1.4} L{x0+34} {yl(x0+34)+.8}z','#2a2b2c')+R(m-8,yl(m)-6,2.4,5,'#2a2b2c')+limb(x0+42,yl(x0+42)-2,x0+45,yl(x0+42)+8,3,4,'#3a3b3c')+limb(x0+36,yl(x0+36)+9,x0+44,yl(x0+36)+9,2,2,'#2a2b2c'),1.8,1))
        A((P(f'M200 {yl(204)+1} q10 -5 16 1 q3 8 -4 11 q-10 2 -14 -4z',skin),4,0))
        A((limb(*T(120,92),*T(136,130),25,19,uni)+limb(*T(136,130),*T(158,107),18,13,uni),8,0)); A((fold(126,112+dy,16,20,shade(.58))+fold(134,132+dy,15,-30,shade(.58))+fold(116,98+dy,14,60,shade(.62)),1.5,0,dict(shadow=False))); A((P(f'M154 {yl(158)+3} q8 -5 13 0 q2 8 -4 11 q-8 2 -11 -4z',skin),4,0))
    return build(name,360,322,LY,dust=.3,keep=keep)
cn=dict(uni='#74796b',uni2='#6a6448',helm='#4d554e',wrap='#62665a',shoe='#2a2521',skin='#b08562',m35=True,rifle_len=186)
jp=dict(uni='#8b7f55',uni2='#77704e',helm='#605a3b',wrap='#958b6e',shoe='#2f2720',skin='#b48b66',m35=False,rifle_len=212)
# ---- the armies' own looks (docs/改动记录.md, "各军的样子"): Guangxi troops in earth-yellow with a soft cap and a straw
# hat on the back; Sichuan troops in blue-grey with a soft cap and straw sandals; and men on the march with the rifle slung
gx=dict(cn,uni='#9a8449',uni2='#86744a',helm='#8b7746',wrap='#8a7b56',m35=False,head='cap',straw=True)
# ---- every army its own look (docs/改动记录.md, "一眼认出各军"; what is sourced and what is 【推定】 is written there) ----
de=dict(cn,uni='#7e8279',uni2='#70705e',wrap='#6c7064',vest=True)    # 德械师, 税警总团: grey, German helmet, ammunition pouches, stick grenades
cn=dict(cn,uni='#88854f',uni2='#757046',helm='#545b49',wrap='#77745a')            # other Central Army: yellow-green, M35
cnc=dict(cn,m35=False,head='cap',helm='#807d4b')                                  # ... and the men of it in cloth caps
db=dict(cn,uni='#6b6641',uni2='#5f5a3d',helm='#67623f',wrap='#5e5a44',m35=False,head='peaked')       # 东北军
xiang=dict(cn,uni='#6c7482',uni2='#626a72',helm='#646c7a',wrap='#727680',m35=False,head='cap',straw=True)   # 湘军
yue=dict(cn,uni='#958f62',uni2='#857f58',helm='#5c6047',wrap='#8a8565',m35=False,head='brodie')      # 粤军
sc=dict(cn,uni='#55607a',uni2='#545a66',helm='#4c5361',wrap='#666a72',m35=False,head='douli',sandals=True,rifle_len=204)
scd=dict(sc,dadao=True)        # 川军 with a broadsword on the back
bao=dict(cn,uni='#3f4552',uni2='#3c404a',helm='#3a3f4c',wrap='#4a4e58',m35=False,head='cap',rifle_len=200,nopack=True)   # 保安队
jpn=dict(jp,uni='#5d6a49',uni2='#56603f',helm='#525a3c',wrap='#6b7458',head='jpn',collar=True)   # 海军陆战队

# ---- more poses for the men of a company (docs/改动记录.md, "兵活起来") ----
# The same parts as soldier() above, but the body can lean, the head turn and the arms reach anywhere: each part is drawn
# in an SVG group turned about the hip, the neck or the shoulder. So men can lie, run, point, throw and step.
import json, os
MEN={}            # picture -> where the muzzle and the chest are, as fractions of the picture (read by unit_layer.gd)
class Tr:
    def __init__(s,ops=()): s.ops=list(ops)
    def __add__(s,o): return Tr(s.ops+o.ops)
    def svg(s): return ' '.join(f'translate({o[1]:.2f},{o[2]:.2f})' if o[0]=='t' else f'rotate({o[1]:.2f},{o[2]:.2f},{o[3]:.2f})' for o in s.ops)
    def __call__(s,p):
        x,y=p
        for o in reversed(s.ops):
            if o[0]=='t': x,y=x+o[1],y+o[2]
            else:
                a=math.radians(o[1]); dx,dy=x-o[2],y-o[3]; x,y=o[2]+dx*math.cos(a)-dy*math.sin(a),o[3]+dx*math.sin(a)+dy*math.cos(a)
        return (x,y)
    def g(s,body): return f'<g transform="{s.svg()}">{body}</g>' if s.ops else body
def mv(dx,dy): return Tr([('t',dx,dy)])
def turn(a,cx=0,cy=0): return Tr([('r',a,cx,cy)])
def elbow(s,h,l1,l2,hint):
    dx,dy=h[0]-s[0],h[1]-s[1]; d0=max(math.hypot(dx,dy),1e-3); d=min(max(d0,abs(l1-l2)+.01),l1+l2-.01)
    ux,uy=dx/d0,dy/d0; a=(l1*l1-l2*l2+d*d)/(2*d); hh=math.sqrt(max(l1*l1-a*a,0)); mx,my=s[0]+ux*a,s[1]+uy*a
    c1=(mx-uy*hh,my+ux*hh); c2=(mx+uy*hh,my-ux*hh)
    return c1 if (c1[0]-mx)*hint[0]+(c1[1]-my)*hint[1]>=0 else c2
def lerp(a,b,t): return (a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t)
def rifle_parts(L,bayonet=0):
    """The rifle of the aiming men, laid along +x from the butt (0,0)."""
    wood=P(f'M-6 -6 L30 -2 L{L-26} -1 L{L-26} 4.4 L62 7.5 L36 9 L0 14z','#523520')
    metal=P(f'M34 -3.6 L{L} -2.2 L{L} 1.4 L34 .8z','#2a2b2c')+R(L-8,-6,2.4,5,'#2a2b2c')+limb(42,-2,45,8,3,4,'#3a3b3c')+limb(36,9,44,9,2,2,'#2a2b2c')
    if bayonet: metal+=P(f'M{L-6} .8 L{L+bayonet} -.4 L{L+bayonet-7} 2.8 L{L-6} 3.6z','#5d6062')
    return wood,metal
def lmg_parts(jp_):
    """A light machine gun along +x from the butt: the Czech ZB-26 of the Chinese army (curved magazine on top),
    or the Japanese Type 11 (hopper on the left side, finned barrel). Returns wood, metal, length."""
    L=208
    if jp_:
        wood=P('M-4 -6 L44 -4 L50 2 L46 9 L0 15z','#5a3b22')+limb(50,6,46,20,7,6,'#5a3b22')
        metal=(R(48,-7,54,14,'#2b2c2b',2)+R(56,-24,30,18,'#3a3c35',2)+R(54,-26,34,4,'#2b2c2b',1)+R(102,-2.6,L-102,5.2,'#2a2b2c')
               +''.join(R(104+i*6.2,-6.5,3.4,13,'#353634',1) for i in range(11))+R(L-4,-4,8,8,'#2a2b2c',1)+limb(62,7,66,14,2,2,'#2a2b2c'))
    else:
        wood=P('M-4 -8 L40 -5 L52 -4 L52 6 L40 8 L0 16z','#523520')+limb(48,6,44,20,7,6,'#523520')
        metal=(R(50,-6,48,13,'#2b2c2b',2)+P('M64 -6 L80 -6 Q84 -28 96 -42 L82 -46 Q70 -28 64 -6z','#33342f')+R(98,-3,L-98,5.6,'#2a2b2c')
               +R(98,3,74,3.4,'#2a2b2c')+limb(110,-5,132,-5,3,3,'#2a2b2c')+limb(110,-5,112,-12,2.4,2.4,'#2a2b2c')+limb(132,-5,128,-12,2.4,2.4,'#2a2b2c')
               +R(L-6,-4.4,11,8.6,'#2a2b2c',1)+limb(58,7,62,14,2,2,'#2a2b2c'))
    return wood,metal,L
def hmg_parts(jp_):
    """A heavy machine gun along +x from the spade grips: the Chinese Type 24 (a Maxim: thick water jacket, cloth belt)
    or the Japanese Type 92 (finned barrel, feed strip from the left). Returns wood, metal, length."""
    if jp_:
        L=212
        wood=limb(0,-6,0,8,4,4,'#5a3b22')+limb(-4,-6,6,-6,3,3,'#5a3b22')
        metal=(R(4,-11,58,22,'#2b2c2b',2)+R(20,-14,26,4,'#3a3c35',1)+R(62,-4,L-62,8,'#2a2b2c')+''.join(R(66+i*5.2,-9.5,2.8,19,'#353634',1) for i in range(20))
               +R(L-6,-5,10,10,'#2a2b2c',1)+R(26,10,24,6,'#8a7a4a',1)+''.join(R(28+i*5,8,2,10,'#b0a060') for i in range(4)))
    else:
        L=196
        wood=limb(-2,-8,-2,8,4,4,'#4a3424')+limb(-6,-8,4,-8,3,3,'#4a3424')+limb(-6,8,4,8,3,3,'#4a3424')
        metal=(R(2,-11,52,22,'#2b2c2b',2)+R(54,-12,L-76,24,'#3b3d37',8)+R(58,-9,L-84,3,'#55574f',1)+R(L-22,-6,16,12,'#2b2c2b',2)+R(L-8,-3.2,10,6.4,'#2a2b2c',1)
               +C(L-40,12,4,'#2b2c2b')+R(18,10,10,22,'#7a6a48',1)+''.join(R(19,12+i*5,8,2,'#a89060') for i in range(4)))
    return wood,metal,L
GROUND=304          # where the soles stand, as in soldier()
# Each pose: canvas width, hip, lean of the body (degrees, forward = +), turn of the head, the legs (knee, foot, foot
# angle for the far leg, then the near leg; foot angle + lifts the heel) and what the arms do.
POSES={
 'ready':  dict(w=360,hip=(116,178),lean=3,legs=((102,242),(88,303),4,(142,240),(150,303),0),arms='port',butt=(104,164),ang=-50),
 'crouch': dict(w=360,hip=(112,212),lean=8,legs=((98,284),(44,301),0,(166,222),(168,298),0),arms='port',butt=(106,160),ang=-62),
 'prone':  dict(w=480,hip=(176,298),lean=72,head=-44,arot=-70,legs=((104,298),(36,290),84,(112,304),(44,296),80),arms='aim',pack=True),
 'mg':     dict(w=480,hip=(170,298),lean=72,head=-44,arot=-70,legs=((98,298),(30,290),84,(106,304),(38,296),80),arms='mg',pack=False),
 'advance':dict(w=400,hip=(122,196),lean=24,legs=((84,246),(44,290),30,(170,238),(178,300),-10),arms='port',butt=(110,150),ang=-42,bayonet=40),
 'advance2':dict(w=400,hip=(122,196),lean=24,legs=((160,234),(166,298),-8,(92,246),(54,284),36),arms='port',butt=(110,150),ang=-42,bayonet=40),
 'hmg':    dict(w=480,hip=(170,298),lean=72,head=-44,arot=-70,legs=((98,298),(30,290),84,(106,304),(38,296),80),arms='mg',pack=False,heavy=True),
 'mortar': dict(w=360,hip=(116,236),lean=32,head=-14,legs=((92,296),(30,300),0,(164,250),(168,300),0),arms='mortar',pack=True),
 'officer':dict(w=360,hip=(114,176),lean=2,legs=((92,240),(66,303),6,(146,238),(150,303),0),arms='point',pack=False),
 'throw':  dict(w=360,hip=(118,180),lean=-10,legs=((86,240),(46,303),18,(164,232),(180,303),-6),arms='throw',pack=True),
 'walk1':  dict(w=360,hip=(114,176),lean=2,legs=((88,240),(56,303),14,(152,236),(154,303),-6),arms='slung',nh=(110,164)),
 'walk2':  dict(w=360,hip=(114,172),lean=2,legs=((118,238),(114,299),0,(136,236),(114,286),24),arms='slung',nh=(122,168)),
 'walk3':  dict(w=360,hip=(114,176),lean=2,legs=((146,238),(154,303),-6,(96,240),(60,300),16),arms='slung',nh=(146,160)),
}
def man(name,k,pose,uni,uni2,helm,wrap,shoe,skin,m35,rifle_len,head=None,sandals=False,straw=False,expr='tense',keep=False,vest=False,collar=False,dadao=False,nopack=False):
    q=POSES[pose]; W=q['w']; hip=q['hip']; head=head or ('m35' if m35 else 'jp'); jp_=k in('jp','jpn')
    shade=lambda f:'#%02x%02x%02x'%tuple(min(255,int(int(uni[i:i+2],16)*f)) for i in(1,3,5)); dk=shade(.7); LY=[]; A=LY.append
    T=mv(hip[0]-114,hip[1]-176)+turn(q['lean'],114,176)          # the body
    Hd=T+turn(q.get('head',0),128,84)                              # the head, about the neck
    Ar=T+turn(q.get('arot',0),124,90)                              # the arms, about the shoulder (aiming lying down)
    arms=q['arms']; pack=q.get('pack',arms not in('point',)) and not nopack
    def fold(x,y,w,ang,c): a_=math.radians(ang); return limb(x,y,x+w*math.cos(a_),y+w*math.sin(a_),3.4,1.2,c)
    def boot(f,ang):
        if sandals:
            b=(P(f'M{f[0]-7} {f[1]-4} L{f[0]+6} {f[1]-5} Q{f[0]+12} {f[1]+3} {f[0]+21} {f[1]+7} Q{f[0]+24} {f[1]+11} {f[0]+18} {f[1]+11} H{f[0]-7} Q{f[0]-10} {f[1]+4} {f[0]-7} {f[1]-4}z',skin)
               +R(f[0]-10,f[1]+10,34,4.5,'#b49a5e',2)+limb(f[0]+2,f[1]-2,f[0]+12,f[1]+10,2.4,2.4,'#8a7444')+limb(f[0]-5,f[1]-3,f[0]-6,f[1]+10,2.4,2.4,'#8a7444'))
        else: b=P(f'M{f[0]-8} {f[1]-4} L{f[0]+7} {f[1]-6} Q{f[0]+10} {f[1]+2} {f[0]+22} {f[1]+6} Q{f[0]+26} {f[1]+13} {f[0]+20} {f[1]+14} H{f[0]-8} Q{f[0]-12} {f[1]+6} {f[0]-8} {f[1]-4}z',shoe)
        return turn(ang,*f).g(b)
    def leg_fold(a,b,c):
        m=lerp(a,b,.5); ang=math.degrees(math.atan2(b[1]-a[1],b[0]-a[0]))+40; r_=math.radians(ang); return fold(m[0]-6*math.cos(r_),m[1]-6*math.sin(r_),12,ang,c)
    def bands(kn,ft):
        d=(ft[0]-kn[0],ft[1]-kn[1]); n_=math.hypot(*d); u=(d[0]/n_,d[1]/n_); nn=(-u[1],u[0]); out=''
        for t in(.25,.42,.59,.76):
            c=lerp(kn,ft,t); out+=limb(c[0]-nn[0]*9+u[0]*3,c[1]-nn[1]*9+u[1]*3,c[0]+nn[0]*9-u[0]*3,c[1]+nn[1]*9-u[1]*3,1.6,1.6,'#4a4538')
        return out
    kb,fb,ab,kf,ff,af=q['legs']
    # far leg
    A((boot(fb,ab),4,.25)); A((limb(*kb,*fb,22,13,wrap),6,0)); A((limb(*hip,*kb,36,25,dk),11,0)); A((leg_fold(hip,kb,shade(.52)),1.6,0,dict(shadow=False)))
    if pack:
        A((T.g(P('M74 92 Q74 84 82 83 L108 82 L110 134 L84 137 Q76 136 75 128z','#584d36')+limb(78,84,106,80,15,15,'#6b5f44')),8,0))
        A((T.g(limb(80,77,80,92,3,3,'#352a1c')+limb(100,74,100,90,3,3,'#352a1c')),1.5,.2))
    if straw:
        A((T.g('<ellipse cx="86" cy="100" rx="17" ry="34" fill="#b99c5c"/>'),7,0)); A((T.g('<ellipse cx="86" cy="100" rx="7" ry="14" fill="#a3874c"/>'+''.join(f'<ellipse cx="86" cy="100" rx="{k_*4}" ry="{k_*8}" fill="none" stroke="#8e7543" stroke-width="1.2"/>' for k_ in (2,3,4))),2,0,dict(shadow=False)))
        A((T.g(limb(92,68,118,78,2,2,'#6d5a33')),1,0,dict(shadow=False)))
    for ly in back_layers(dadao): A((T.g(ly[0]),)+ly[1:])
    if arms in('slung','throw'):          # rifle on the shoulder, muzzle up behind the head
        A((T.g(limb(70,150,150,8,7,5,'#523520')+limb(112,82,152,4,4.5,4,'#2a2b2c')),3,.6))
    if arms=='point' and jp_:            # the officer's sword hangs on the far hip
        A((T.g(limb(110,150,40,232,7,6,'#2a2420')+limb(40,232,36,240,6,4,'#8a7a4a')+limb(110,150,126,134,6,6,'#3b352a')+limb(126,134,134,126,5,5,'#8a7a4a')),3,.5))
    # near leg
    A((boot(ff,af),4,.25)); A((limb(*kf,*ff,23,13,wrap),6,0)); A((bands(kf,ff),.8,0,dict(shadow=False)))
    A((limb(hip[0]+8*math.cos(math.radians(q['lean'])),hip[1]+8*math.sin(math.radians(q['lean'])),*kf,38,26,uni),11,0)); A((leg_fold(hip,kf,shade(.55)),1.6,0,dict(shadow=False)))
    # far arm, behind the body
    tip=None; later=[]
    if arms=='aim':
        A((Ar.g(limb(126,90,166,116,23,18,dk)+limb(166,116,206,103,17,12,dk)),7,0))
    elif arms=='mg':
        G_=mv(126,93)+turn(-3.4)
        h=G_((24,-10)); e=elbow((126,90),h,46,42,(0,1)); A((Ar.g(limb(126,90,*e,23,18,dk)+limb(*e,*h,17,12,dk)),7,0))
    elif arms=='mortar':           # the knee mortar: base on the ground in front, tube raised towards the enemy
        base=(180,GROUND-2); mz=(208,212); h=lerp(base,mz,.78); s0=T((126,90)); e=elbow(s0,h,48,44,(0,1))
        A((limb(*s0,*e,23,18,dk)+limb(*e,*h,17,12,dk),7,0))
    elif arms=='port':
        G_=mv(*q['butt'])+turn(q['ang']); h=G_((86,2)); e=elbow((126,90),h,48,44,(0,1))
        A((T.g(limb(126,90,*e,23,18,dk)+limb(*e,*h,17,12,dk)),7,0))
    elif arms=='slung':
        A((T.g(limb(126,90,146,122,23,18,dk)+limb(146,122,132,98,17,12,dk)),7,0))
    elif arms=='point':
        h=(156,152) if not jp_ else (120,140); e=elbow((126,90),h,46,42,(-1,.3))
        A((T.g(limb(126,90,*e,23,18,dk)+limb(*e,*h,17,12,dk)),7,0))
        if not jp_:      # a Mauser pistol held low, muzzle forward and down
            A((T.g(turn(28,*h).g(R(h[0]-4,h[1]-7,34,7,'#262728',1)+R(h[0]+2,h[1]-9,14,11,'#2b2b2a',1)+P(f'M{h[0]-4} {h[1]-2} L{h[0]+4} {h[1]-2} L{h[0]-2} {h[1]+14} L{h[0]-10} {h[1]+12}z','#4a3020'))),2,.8))
            tip=T(turn(28,*h)((h[0]+30,h[1]-4)))
        A((T.g(C(h[0],h[1],7,skin)),4,0))
    elif arms=='throw':
        h=(196,108); e=elbow((126,90),h,48,44,(0,1)); A((T.g(limb(126,90,*e,23,18,dk)+limb(*e,*h,17,12,dk)+C(h[0]+3,h[1]-1,7,skin)),7,0))
    # body
    A((T.g(P('M100 80 Q112 66 134 70 Q152 78 153 102 Q153 126 146 146 L150 186 Q126 197 94 188 L97 146 Q90 112 100 80z',uni)),17,0))
    A((T.g(fold(122,132,24,-12,shade(.6))+fold(104,140,22,14,shade(.6))+fold(128,166,16,70,shade(.62))+fold(108,166,18,95,shade(.62))+fold(136,108,16,35,shade(.62))),1.8,0,dict(shadow=False)))
    A((T.g(P('M95 147 L147 146 L148 155 L95 157z','#33271a')+R(128,141,13,15,'#46351f',2)+R(113,142,13,15,'#46351f',2)+limb(104,82,140,146,4.4,4.4,'#33271a')+R(143,147,5,7,'#7d7050',1)),3,.25))
    for ly in chest_layers(vest,collar): A((T.g(ly[0]),)+ly[1:])
    if arms=='point': A((T.g(R(86,158,26,30,'#5a4630',3)+R(86,158,26,8,'#4a3a28',3)),4,.1))     # map case
    else: A((T.g(R(88,160,24,27,uni2,4)+R(88,160,24,10,shade(.8),3)),5,0)); A((T.g(C(106,181,10,'#4a4836')+R(103,168,6,6,'#2f2c20',1)),6,.2))
    A((Hd.g(limb(125,78,134,62,21,19,skin)),7,0)); A((T.g(P('M108 76 Q124 68 140 74 L142 81 Q124 77 108 84z',shade(.88))),4,0))
    for ly in face(expr,skin,head): A((Hd.g(ly[0]),)+ly[1:])
    for ly in head_layers(head,helm,shade): A((Hd.g(ly[0]),)+ly[1:])
    # near arm, in front
    if arms=='aim':
        G_=Ar+mv(126,93)+turn(-3.4); wood,metal=rifle_parts(rifle_len); A((G_.g(wood),4,.25)); A((G_.g(metal),1.8,1))
        A((G_.g(C(78,1,7,skin)),4,0)); A((Ar.g(limb(120,92,136,130,25,19,uni)+limb(136,130,158,107,18,13,uni)),8,0)); A((Ar.g(C(161,105,7,skin)),4,0))
        tip=G_((rifle_len,-.4))
    elif arms=='mg':
        G_=Ar+mv(126,93)+turn(-3.4); wood,metal,L=(hmg_parts if q.get('heavy') else lmg_parts)(jp_)
        if q.get('heavy'):     # tripod: one leg forward, two back, all to the ground
            b0=G_((66,10)); b1=G_((44,10))
            A((limb(*b0,b0[0]+44,GROUND-1,4.4,3.6,'#2a2b2c')+limb(*b1,b1[0]-30,GROUND-1,4.4,3.6,'#2a2b2c')+limb(*b1,b1[0]-6,GROUND-1,4,3.4,'#33342f')+R(b0[0]-14,b0[1]-6,30,10,'#2b2c2b',2),1.8,.9))
        else:   # bipod: from under the barrel down to the ground, splayed
            b0=G_((L-36,3)); A((limb(*b0,b0[0]+10,GROUND-2,3.4,3,'#2a2b2c')+limb(*b0,b0[0]-8,GROUND-1,3.4,3,'#2a2b2c'),1.5,.9))
        A((G_.g(wood),4,.25)); A((G_.g(metal),1.8,1)); A((G_.g(C(26,-8,7,skin)),4,0))
        A((Ar.g(limb(120,92,138,132,25,19,uni)+limb(138,132,170,113,18,13,uni)),8,0)); A((Ar.g(C(172,112,7,skin)),4,0))
        tip=G_((L+5,0))
    elif arms=='mortar':
        base=(180,GROUND-2); mz=(208,212)
        A((P(f'M{base[0]-16} {base[1]+2} Q{base[0]} {base[1]-10} {base[0]+16} {base[1]+2}z','#2b2c2b')+limb(*base,*mz,13,11,'#3a3c35')+limb(*lerp(base,mz,.1),*lerp(base,mz,.32),16,15,'#2b2c2b')+limb(*lerp(base,mz,.86),*mz,15,15,'#2b2c2b')+R(mz[0]-4,mz[1]-3,8,5,'#22231f',1),2.5,.9))
        h=lerp(base,mz,.93); s0=T((120,92)); e=elbow(s0,h,42,40,(0,1))
        A((limb(*s0,*e,25,19,uni)+limb(*e,*h,18,13,uni)+C(h[0],h[1],7,skin)+C(*lerp(base,mz,.78),7,skin),8,0))
        tip=lerp(base,mz,1.04)
    elif arms=='port':
        G_=T+mv(*q['butt'])+turn(q['ang']); wood,metal=rifle_parts(rifle_len,q.get('bayonet',0)); A((G_.g(wood),4,.25)); A((G_.g(metal),1.8,1))
        A((G_.g(C(86,2,7,skin)),4,0))
        L_=mv(*q['butt'])+turn(q['ang']); h=L_((30,6)); e=elbow((120,92),h,42,40,(-.2,1))
        A((T.g(limb(120,92,*e,25,19,uni)+limb(*e,*h,18,13,uni)+C(h[0],h[1],7,skin)),8,0))
        tip=G_((rifle_len,-.4))
    elif arms=='slung':
        h=q['nh']; e=elbow((124,90),h,44,40,(-1,0)); A((T.g(limb(124,90,*e,23,18,uni)+limb(*e,*h,17,12,uni)),8,0)); A((T.g(C(h[0],h[1]+3,7,skin)),4,0))
        tip=T((156,96))
    elif arms=='point':
        h=(192,56); e=elbow((120,92),h,42,40,(0,1)); A((T.g(limb(120,92,*e,25,19,uni)+limb(*e,*h,18,13,uni)),8,0))
        A((T.g(C(h[0]+2,h[1],7,skin)+limb(h[0]+4,h[1]-2,h[0]+17,h[1]-8,4.4,3,skin)),4,0))
        if tip is None: tip=T((h[0]+17,h[1]-8))
    elif arms=='throw':
        h=(72,30); e=elbow((120,92),h,42,40,(-1,1))
        if jp_: gren=C(h[0]-4,h[1]-9,7.5,'#3d4034')+R(h[0]-7,h[1]-19,6,5,'#2b2b2a',1)
        else: gren=limb(h[0],h[1],h[0]-6,h[1]-30,5,5,'#6b4a2c')+limb(h[0]-6,h[1]-30,h[0]-9,h[1]-47,13,13,'#3d4034')
        A((T.g(gren),3,.5)); A((T.g(limb(120,92,*e,25,19,uni)+limb(*e,*h,18,13,uni)+C(h[0],h[1],7,skin)),8,0))
        tip=T(h)
    MEN[name]={'tip':[round(tip[0]/W,4),round(tip[1]/322,4)],'chest':[round(T((128,118))[0]/W,4),round(T((128,118))[1]/322,4)]}
    if not os.environ.get('NOBUILD'): return build(name,W,322,LY,dust=.3,out=1.5,keep=keep)      # NOBUILD=1: only men.json
JPK=('jp','jpn')
def kit_poses(k_): return [p_ for p_ in POSES if p_!='mortar' or k_ in JPK]
def make_men():
    for k_,d_ in KITS.items():
        for p_ in kit_poses(k_): man(f'{k_}_{p_}',k_,p_,**d_)
    # the old pictures, 360 x 322 drawn three times as large: muzzle and chest, as soldier() draws them
    for k_,d_ in KITS.items():
        L=d_['rifle_len']
        MEN[k_+'_rifle']={'tip':[round((126+L)/360,4),round(82/322,4)],'chest':[round(128/360,4),round(118/322,4)]}
        MEN[k_+'_kneel']={'tip':[round((126+L)/360,4),round(118/322,4)],'chest':[round(128/360,4),round(154/322,4)]}
        if k_ not in JPK: MEN[k_+'_march']={'tip':[round(156/360,4),round(96/322,4)],'chest':[round(128/360,4),round(118/322,4)]}
    open(OUT+'men.json','w').write('{\n'+',\n'.join(f' "{k_}": {json.dumps(v_)}' for k_,v_ in sorted(MEN.items()))+'\n}\n')
# ---- the faces (docs/改动记录.md, "近景特写"): every man's picture is drawn once with each face. The picture with the
# tense face is the one saved; of the others only the part round the face that differs is kept, packed for each army
# into assets/units/faces_<kit>.png. men.json says for each picture and face where that part goes on the man and where it
# lies in the sheet: "face": {"shout": [x, y, width, height, x in the sheet, y in the sheet], ...}. The game draws the
# part over the man when he shouts, is wounded or worn out.
# python3 tools/make_units.py faces            all the men, with every face (about an hour on four cores)
# python3 tools/make_units.py faces hurt       only the wounded faces drawn anew; the men's pictures as they are, the
#                                              other faces taken from the sheets as they are
KITS={'de':de,'cn':cn,'cnc':cnc,'db':db,'xiang':xiang,'yue':yue,'gx':gx,'sc':sc,'scd':scd,'bao':bao,'jp':jp,'jpn':jpn}
def _face_pictures():
    out=[(k_,p_,'man') for k_ in ONLY for p_ in kit_poses(k_)]
    out+=[(k_,p_,'old') for k_ in ONLY for p_ in ('rifle','kneel')]+[(k_,'march','old') for k_ in ONLY if k_ not in JPK]
    return out
def _draw(kit,pose,kind,expr):
    d_=KITS[kit]; n_=f'{kit}_{pose}'
    if kind=='man': return man(n_,kit,pose,expr=expr,keep=True,**d_)
    return soldier(n_,pose='kneel' if pose=='kneel' else 'stand',carry='slung' if pose=='march' else 'aim',expr=expr,keep=True,**d_)
def _face_job(a):
    kit,pose,kind,which=a
    if which==FACES[1:]:
        base=_draw(kit,pose,kind,'tense'); Image.fromarray(base,'RGBA').save(OUT+f'{kit}_{pose}.png')
    else: base=np.asarray(Image.open(OUT+f'{kit}_{pose}.png').convert('RGBA'))
    parts={}
    for e in which:          # only what changed; the rest of the box is left clear, so the man shows through
        v=_draw(kit,pose,kind,e); m=np.any(v!=base,axis=2); ys,xs=np.nonzero(m)
        x0,y0=max(xs.min()-2,0),max(ys.min()-2,0); x1,y1=min(xs.max()+3,base.shape[1]),min(ys.max()+3,base.shape[0])
        c=v[y0:y1,x0:x1].copy(); c[...,3]=np.where(m[y0:y1,x0:x1],c[...,3],0); parts[e]=((int(x0),int(y0)),c)
    return f'{kit}_{pose}',parts
ONLY=list(KITS)     # KITS=de,cn python3 tools/make_units.py faces: only these armies drawn anew, the others kept as they are
if os.environ.get('KITS'): ONLY=os.environ['KITS'].split(',')
def make_faces(which=FACES[1:]):
    from multiprocessing import Pool
    which=tuple(which)
    old={}           # the faces not drawn anew, from the sheets as they are
    before=json.load(open(OUT+'men.json')) if os.path.exists(OUT+'men.json') else {}
    if which!=FACES[1:]:
        for kit in ONLY:
            sheet=np.asarray(Image.open(OUT+f'faces_{kit}.png').convert('RGBA'))
            for name,v_ in before.items():
                if name.startswith(kit+'_') and 'face' in v_:
                    for e,(x,y,w_,h_,cx,cy) in v_['face'].items():
                        if e not in which: old.setdefault(name,{})[e]=((x,y),sheet[cy:cy+h_,cx:cx+w_].copy())
    os.environ['NOBUILD']='1'; make_men(); del os.environ['NOBUILD']          # muzzles and chests for men.json
    with Pool(min(4,os.cpu_count() or 1)) as pool: res=pool.map(_face_job,[p_+(which,) for p_ in _face_pictures()])
    res=[(name,{**old.get(name,{}),**parts}) for name,parts in res]
    PAD=8; W_=1024
    for name,v_ in before.items():        # the armies not drawn anew, and pictures that are not men (the gun crews)
        if name.split('_')[0] not in ONLY or name not in MEN: MEN[name]=v_
    for kit in ONLY:
        x=y=row=PAD; place=[]
        for name,parts in res:
            if not name.startswith(kit+'_'): continue
            for e in FACES[1:]:
                h_,w_=parts[e][1].shape[:2]
                if x+w_+PAD>W_: x=PAD; y+=row+PAD; row=0
                place.append((name,e,x,y)); x+=w_+PAD; row=max(row,h_)
        sheet=np.zeros((y+row+PAD,W_,4),np.uint8)
        for (name,e,x,y) in place:
            (at,c)=dict(res)[name][e]; sheet[y:y+c.shape[0],x:x+c.shape[1]]=c
            MEN[name].setdefault('face',{})[e]=[at[0],at[1],c.shape[1],c.shape[0],x,y]
        Image.fromarray(sheet,'RGBA').save(OUT+f'faces_{kit}.png')
    open(OUT+'men.json','w').write('{\n'+',\n'.join(f' "{k_}": {json.dumps(v_)}' for k_,v_ in sorted(MEN.items()))+'\n}\n')
import sys
if sys.argv[1:2]==['men']:          # only the new poses: python3 tools/make_units.py men [kit] [pose]
    if len(sys.argv)>2:
        POSES={p_:v_ for p_,v_ in POSES.items() if len(sys.argv)<4 or p_==sys.argv[3]}
        d_={'cn':cn,'gx':gx,'sc':sc,'jp':jp}[sys.argv[2]]
        for p_ in POSES: man(f'{sys.argv[2]}_{p_}',sys.argv[2],p_,**d_)
    else: make_men()
    sys.exit()
if sys.argv[1:2]==['faces']:        # the men with their faces: python3 tools/make_units.py faces [shout hurt tired]
    make_faces(sys.argv[2:] or FACES[1:]); sys.exit()
for s_ in ONLY:
    soldier(s_+'_rifle',pose='stand',**KITS[s_]); soldier(s_+'_kneel',pose='kneel',**KITS[s_])
    if s_ not in JPK: soldier(s_+'_march',pose='stand',carry='slung',**KITS[s_])
if sys.argv[1:]==['looks']: sys.exit()
for s_,d_ in(('cn',de),('jp',jp)):          # the gun crews keep the look they always had (the Chinese one: as the 德械师)
    soldier(s_+'_crew',pose='prone_crew',**dict(d_,vest=False))

# ---- Vickers 6-ton, single turret ----
G='#6c7154'; D='#4c4f3d'; K='#25261f'
trk=P('M20 128 Q14 104 42 100 H304 Q338 101 340 122 Q340 134 322 147 Q312 155 294 155 H78 Q38 154 20 128z',K)
LY=[(trk,9,.6),(P('M32 127 Q28 110 46 108 H302 Q328 109 330 122 Q328 131 314 141 Q306 147 292 147 H80 Q46 146 32 127z','#1a1b17'),3,.3)]
LY.append((''.join(R(24+i*9.6,98.5,5.6,4.2,'#3b3c34') for i in range(31))+''.join(R(80+i*9.6,152.5,5.6,4.2,'#3b3c34') for i in range(23)),1.5,.8))
LY.append((''.join(C(84+i*27.5,138,11.4,'#54573f') for i in range(8)),5,.6)); LY.append((''.join(C(84+i*27.5,138,4,'#33342a') for i in range(8))+''.join(P(f'M{84+i*55} 126 L{111.5+i*55} 126 L{104+i*55} 119 H{91+i*55}z','#54573f') for i in range(4)),2,.7))
LY.append((C(316,121,14,'#54573f')+C(44,124,12,'#54573f')+''.join(C(106+i*52,107,5,'#54573f') for i in range(4)),4,.6)); LY.append((C(316,121,5,K)+C(44,124,4.5,K)+''.join(C(316+9.5*math.cos(k*1.05),121+9.5*math.sin(k*1.05),1.6,K) for k in range(6)),1.5,.6))
cam=dict(camo=((.35,.27,.19),(.52,.48,.34)))
LY.append((P('M16 99 L20 90 L330 92 L344 99z',D),2.5,.8,cam))
LY.append((P('M30 90 L34 72 L92 68 L104 55 H232 L242 71 L322 78 L328 91z',G),5,.75,cam))
LY.append((P('M242 71 L322 78 L323 82 L243 76z M34 72 L92 68 L92 72 L35 76z','#7d8266')+R(262,80,24,7,'#1c1d18',1)+''.join(R(42,76+i*4,40,2,'#34362a') for i in range(3)),1,.6))
LY.append((''.join(C(108+i*12,86,1.3,'#8b8f72') for i in range(11))+''.join(C(110+i*12,60,1.2,'#8b8f72') for i in range(10))+limb(96,64,150,60,3,3,'#3a3b30')+R(152,72,46,10,'#3b3227',2),1,.7))
LY.append((P('M136 56 L141 22 Q142 18 146 18 H208 Q212 18 213 22 L219 56z',G),9,.8,cam))
LY.append((P('M156 18 Q157 11 163 11 H188 Q194 11 195 18z',D)+P('M206 32 H220 Q225 32 225 37 V46 Q225 51 220 51 H208z',D),4,.8)); LY.append((R(168,31,18,4,'#171813',1)+''.join(C(147+i*9.5,51,1.2,'#8b8f72') for i in range(8)),1,.5))
build('cn_tank',360,160,LY,dust=.42)
build('cn_tank_gun',96,16,[(R(0,2,20,12,D,2),4,.8),(R(16,5,70,6.4,'#40422f'),3,.95),(R(82,3.6,9,9.2,'#2c2d24',1.5),3,.95)])

# ---- naval landing force armoured car ----
G='#767052'; D='#565139'
LY=[(''.join(C(x,140,25,'#1c1c1a') for x in(76,232,286)),8,.35),(''.join(C(x,140,15,'#5d583f') for x in(76,232,286)),5,.6),(''.join(C(x,140,5.5,'#2f2d22')+''.join(C(x+10*math.cos(k*1.05),140+10*math.sin(k*1.05),1.5,'#2f2d22') for k in range(6)) for x in(76,232,286)),2,.6)]
LY.append((P('M24 132 L28 116 H330 L334 132 H314 Q310 112 286 112 Q264 112 259 126 Q254 112 232 112 Q208 112 205 132 H103 Q100 112 76 112 Q52 112 49 132z',D),3,.8))
LY.append((P('M26 118 L31 90 L112 82 L120 48 H242 L256 80 L326 88 L332 118z',G),5,.75))
LY.append((P('M120 48 H242 L245 54 H119z M31 90 L112 82 L111 87 L30 94z M256 80 L326 88 L327 92 L257 85z','#8d8767')+''.join(R(x,62,26,6,'#171611',1) for x in(134,196))+R(166,60,24,52,D,1)+''.join(R(272,97+i*5,44,2,'#2e2b1f') for i in range(4)),1,.7))
LY.append((''.join(C(40+i*13,112,1.3,'#99936f') for i in range(22))+''.join(C(126+i*12,55,1.2,'#99936f') for i in range(10)),1,.7))
LY.append((P('M140 48 Q140 14 184 14 Q228 14 228 48z',G),13,.8)); LY.append((P('M172 14 Q172 8 184 8 Q196 8 196 14z',D)+''.join(C(148+i*10.4,44,1.3,'#99936f') for i in range(8)),2,.8))
build('jp_car',360,168,LY,dust=.38)
build('jp_car_gun',72,14,[(R(0,1,16,12,D,2),4,.8),(R(14,5,50,4,'#1f1f1c'),2,.95),(R(20,3,26,8,'#2c2b26',3),3,.9)])

# ---- 150 mm sFH 18 ----
G='#656b55'; D='#474c3c'
sp=''.join(limb(182+9*math.cos(k*math.pi/6),142+9*math.sin(k*math.pi/6),182+32*math.cos(k*math.pi/6),142+32*math.sin(k*math.pi/6),6,5,G) for k in range(12))
LY=[(limb(12,174,160,122,12,18,G),6,.75),(P('M4 166 L18 158 L30 184 L20 190z',D),3,.8),(limb(60,160,86,151,20,20,D),3,.7),(P('M126 98 L206 108 L212 130 L136 134z',G),5,.75),(C(182,142,43,'#1d1d1a'),6,.4),(C(182,142,36,D),3,.7),(C(182,142,31,'#22231d'),2,.3),(sp,2.5,.7),(C(182,142,11,G),5,.8),(C(182,142,4.5,'#2a2c22'),2,.8),(R(120,92,26,8,D,2)+C(128,96,9,'#33362a'),3,.7)]
build('cn_howitzer',240,192,LY,dust=.36)
build('cn_howitzer_gun',256,44,[(R(0,9,46,24,D,3),6,.8),(P('M40 12 L236 16.5 L236 25.5 L40 30z',G),7,.85),(R(232,14,16,14,D,3),5,.85),(R(34,31,110,8,D,3),3,.8),(R(96,11,5,21,D)+R(160,13,4,17,D),2,.8)])

# ---- armoured cruiser Izumo ----
G='#6b7377'; D='#4b5256'; LT='#7f888c'
LY=[(P('M8 150 L30 148 L36 142 H872 L914 134 L906 168 Q898 196 868 204 H60 Q26 198 16 172z',G),10,.6)]
LY.append((P('M12 186 H899 Q888 200 868 204 H60 Q28 199 12 186z','#4d2a24')+P('M10 183 H902 L901 187 H11z','#1b1d1e'),3,.5)); LY.append((P('M36 142 H872 L914 134 L913 138 L872 147 H33z',LT)+''.join(C(90+i*19,163,1.8,'#15181a') for i in range(41))+''.join(limb(60+i*180,186,130+i*180,182,2,4,'#5a4a3e') for i in range(5)),1,.5))
LY.append((R(212,122,498,20,G),4,.6)); LY.append((R(212,121,498,3,LT)+''.join(R(232+i*66,127,30,11,D,2) for i in range(7)),2,.6)); LY.append((''.join(R(250+i*66,131,30,3,'#2a2e30',1) for i in range(7)),1.4,.9))
for x in(334,438,542): LY.append((P(f'M{x} 122 L{x+3} 40 H{x+39} L{x+42} 122z',G),16,.6)); LY.append((P(f'M{x+2.4} 54 L{x+3} 40 H{x+39} L{x+39.6} 54z','#191b1c')+R(x+1,58,40,2,D)+R(x+.6,84,41,2,D)+limb(x+21,40,x+21,30,3,2,D),2,.5))
LY.append((R(640,92,70,30,G,2)+R(238,100,50,22,G,2),4,.6)); LY.append((R(632,88,86,5,D,1)+R(646,76,54,13,G,2)+R(650,98,52,6,'#16191b',1)+R(232,97,62,4,D),2,.6))
LY.append((limb(672,90,668,-2,6,3,'#4a463e')+limb(262,98,264,4,6,3,'#4a463e')+limb(646,28,694,28,2.4,2.4,'#4a463e')+limb(242,34,286,34,2.4,2.4,'#4a463e'),2,.4)); LY.append((R(660,42,20,12,D,2)+R(253,46,20,11,D,2)+''.join(R(300+i*92,112,26,7,'#8d8a7c',3) for i in range(4)),2.5,.5))
LY.append((''.join(limb(*a,.8,.8,'#2a2c2d') for a in((668,2,264,8),(668,2,890,138),(264,8,40,146),(672,40,740,140),(262,44,190,142))),.6,0,dict(shadow=False)))
LY.append((R(738,130,78,12,D,2)+R(112,130,78,12,D,2),3,.7)); LY.append((P('M744 130 Q744 106 768 106 H790 Q808 107 812 130z M186 130 Q186 106 162 106 H140 Q122 107 118 130z',G),10,.7))
build('jp_izumo',920,212,LY,out=2)
build('jp_naval_gun',92,12,[(P('M0 1.5 L84 3.6 V8.4 L0 10.5z',D),4,.9),(R(82,2.6,7,6.8,'#2b2f31',1),2,.9)],out=2)

# ---- flags of 1937 ----
def flag(name,w,h,body):
    svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{body}</svg>'; im=np.asarray(Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(),output_width=w*6))).convert('RGB')).astype(np.float32)/255
    H,W=im.shape[:2]; im*=(1+.03*noise(H,W))[...,None]; im*=(1+.02*np.sin(np.arange(W)*1.6))[None,:,None]; Image.fromarray((im.clip(0,1)*255).astype(np.uint8)).save(f'assets/{name}.png')
star=' '.join(f'{22.5+(11.25 if k%2==0 else 5.82)*math.sin(k*math.pi/12):.3f},{15-(11.25 if k%2==0 else 5.82)*math.cos(k*math.pi/12):.3f}' for k in range(24))
flag('flag_cn',90,60,R(0,0,90,60,'#b3202a')+R(0,0,45,30,'#1b2f6b')+f'<polygon points="{star}" fill="#ece7da"/>'+C(22.5,15,6.375,'#1b2f6b')+C(22.5,15,5.625,'#ece7da'))
flag('flag_jp',90,63,R(0,0,90,63,'#ece7da')+C(44.1,31.5,18.9,'#a81f2b'))

# ---- bases: earth and rubble on a metal tray with a thin side-coloured rim ----
for n_,rim in(('cn','#35526f'),('jp','#7a3328')):
    el=lambda rx,ry,f,cy=52:f'<path d="M{170-rx} {cy} C{170-rx} {cy-ry*1.18} {170-rx*.62} {cy-ry} 170 {cy-ry} C{170+rx*.62} {cy-ry} {170+rx} {cy-ry*1.18} {170+rx} {cy} C{170+rx} {cy+ry*1.18} {170+rx*.62} {cy+ry} 170 {cy+ry} C{170-rx*.62} {cy+ry} {170-rx} {cy+ry*1.18} {170-rx} {cy}z" fill="{f}"/>'
    rub=''.join(R(170+(rng.random()-.5)*250,52+(rng.random()-.5)*44,3+rng.random()*7,2+rng.random()*4,['#6f675a','#4b4338','#7d5a48'][int(rng.integers(3))],1) for _ in range(46))
    build('base_'+n_,340,106,[(el(166,40,'#1f1e1c',60),5,.7),(el(164,39,rim),4,.8),(el(152,33,'#6a604a'),3,0),(rub,1.6,.1)])
# ---- concrete strongpoint ----
def hq(name,dmg):
    W_='#827d70'; LY=[(P('M20 196 V66 H304 V196z',W_),2,.1),(P('M304 66 L334 82 V196 H304z','#55524a'),1.5,.1),(P('M116 66 V24 H206 V66z',W_)+P('M206 24 L222 33 V66 H206z','#55524a'),2,.1),(R(16,62,290,7,'#9a9586')+R(112,20,96,7,'#9a9586')+R(18,190,288,6,'#6a665b'),2,.1)]
    win=lambda x,y,w=15,h=18:R(x,y,w,h,'#15140f')
    LY.append((''.join(win(36+i*30,y) for y in(84,113,142) for i in range(9))+win(132,38,17,11)+win(172,38,17,11)+R(148,170,26,26,'#15140f')+''.join(P(f'M{312+i*10} {y+i*4} h5 v15 h-5z','#15140f') for y in(92,121,150) for i in range(2)),1,0))
    LY.append((''.join(R(34+i*30,y+18,19,3,'#9a9586') for y in(84,113,142) for i in range(9)),1,.1))
    if dmg:
        LY.append((P('M20 64 H98 L88 88 L104 98 L80 116 L92 134 L56 126 L42 146 L20 134z','#1c1a16'),3,0)); LY.append((P('M112 20 H156 L146 38 L156 50 L134 62 L112 66z','#1c1a16'),3,0))
        LY.append((''.join(limb(26+i*13,66+i*2,32+i*12,92+(i*7)%24,2.4,1.4,'#4a3d30') for i in range(6))+P('M96 64 l9 28 l-10 22 l12 26 l-6 30 M95 64 l7 28 l-10 22 l12 26 l-8 30z','#1c1a16')+P('M250 66 l-9 24 l13 20 l-11 32 l3 0 l11 -32 l-13 -20 l9 -24z','#1c1a16'),1,.2))
        LY.append((''.join(R(2+rng.random()*110,176+rng.random()*24-(16 if i%3==0 else 0),6+rng.random()*17,5+rng.random()*10,['#8c8778','#6b675c','#4d4a42'][i%3],1) for i in range(46)),2.5,.1))
    LY.append((''.join(f'<ellipse cx="{30+i*23}" cy="{199-(i%2)*2}" rx="14" ry="7" fill="#7f7354"/>' for i in range(13)),6,0)); LY.append((''.join(f'<ellipse cx="{42+i*23}" cy="{189-(i%2)*2}" rx="13" ry="6.5" fill="#8a7d5b"/>' for i in range(11) if not 110<42+i*23<190),6,0))
    build(name,344,212,LY,dust=.35); os.replace(OUT+name+'.png',f'assets/{name}.png')
import os
hq('hq',0); hq('hq_hit',1)
build('sandbags',176,60,[(''.join(f'<ellipse cx="{20+i*27}" cy="46" rx="16" ry="9" fill="#7f7354"/>' for i in range(6)),8,0),(''.join(f'<ellipse cx="{33+i*27}" cy="32" rx="16" ry="9" fill="#887b5a"/>' for i in range(5)),8,0),(''.join(f'<ellipse cx="{47+i*27}" cy="18" rx="15" ry="8.5" fill="#8d8060"/>' for i in range(4)),8,0)]); os.replace(OUT+'sandbags.png','assets/sandbags.png')
make_faces()
