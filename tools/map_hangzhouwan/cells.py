"""Puts the hexagons (2 km wide) over geo.json: cells.json."""
import json,math,cv2,numpy as np,random
G=json.load(open('geo.json'));S=80;R=S/math.sqrt(3);LX,LY=98,92;COLS,ROWS=24,44;OX,OY=LX+S/2,LY+R
W,H=int(LX+S*(COLS+.5)),int(math.ceil(OY+R*1.5*(ROWS-1)+R))
def ctr(c,r):return OX+S*(c+.5*(r&1)),OY+R*1.5*r
def cell(x,y):
    q=[(math.dist((x,y),ctr(c,r)),c,r) for r in range(max(0,int((y-OY)/R/1.5)-1),min(ROWS,int((y-OY)/R/1.5)+3)) for c in range(max(0,int((x-OX)/S)-1),min(COLS,int((x-OX)/S)+3))]
    if not q:return None
    d,c,r=min(q);return (c,r) if d<R*1.02 else None
def along(l):
    out=[]
    for a,b in zip(l,l[1:]):
        n=max(1,int(math.dist(a,b)/3))
        for i in range(n+1):
            c=cell(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n)
            if c and (not out or out[-1]!=c):out.append(c)
    return out
lake=np.zeros((3240,2080),np.uint8);cv2.fillPoly(lake,[np.array(p) for p in G['lakes']],1);bay=np.zeros_like(lake);cv2.fillPoly(bay,[np.array(G['bay'])],1)
city=np.zeros_like(lake);cv2.fillPoly(city,[np.array(p) for p in G['city']],1)
def share(m,c,r):
    x,y=ctr(c,r);p=np.array([(x+R*math.cos(math.pi/3*i+math.pi/6),y+R*math.sin(math.pi/3*i+math.pi/6)) for i in range(6)]).round().astype(int);k=np.zeros_like(m[max(0,int(y-50)):int(y+50),max(0,int(x-50)):int(x+50)]);cv2.fillPoly(k,[p-[max(0,int(x-50)),max(0,int(y-50))]],1)
    return (m[max(0,int(y-50)):int(y+50),max(0,int(x-50)):int(x+50)]*k).sum()/k.sum()
T=[['A']*COLS for _ in range(ROWS)];rn=random.Random(37)
for r in range(ROWS):
    for c in range(COLS):
        l,b=share(lake,c,r),share(bay,c,r)
        if b>.5 or l>.5:T[r][c]='W'
        elif l>.16:T[r][c]='C'
        elif share(city,c,r)>.4:T[r][c]='L'
        elif rn.random()<.24:T[r][c]='V'
def nb(c,r):
    o=r&1;return [(c+a,r+b) for a,b in((1,0),(-1,0),(o,-1),(o-1,-1),(o,1),(o-1,1)) if 0<=c+a<COLS and 0<=r+b<ROWS]
for r in range(ROWS):
    for c in range(COLS):
        if T[r][c]!='W' and share(bay,c,r)<=.5 and any(share(bay,*n)>.5 for n in nb(c,r)):T[r][c]='B'
for q in G['path'].values():
    for c,r in along(q):
        if T[r][c] in 'AV':T[r][c]='D'
for q in G['rail'].values():
    for c,r in along(q):
        if T[r][c] in 'AVC':T[r][c]='D'
for q in G['motor'].values():
    for c,r in along(q):
        if T[r][c] in 'AVDC':T[r][c]='R'
for n in('圆泄泾','大泖港','吴淞江上游'):
    for c,r in along(G['wide'][n]['line']):
        if T[r][c] in 'AV':T[r][c]='C'
BIG=('黄浦江','泖湖','吴淞江','青阳港');chain={}
for n in BIG:
    for c,r in along(G['wide'][n]['line']):T[r][c]='W';chain[(c,r)]=n
bridges={}
def put(name,x,y,k,near=None):
    best=min((math.dist((x,y),ctr(c,r)),c,r) for (c,r) in chain if near is None or chain[(c,r)] in near);_,c,r=best;T[r][c]=k;bridges[name]=(c,r);return c,r
print(put('赵屯桥',592,632,'Q'),put('白鹤港',866,616,'Q'),put('黄渡桥',1100,680,'Q'),put('青阳港公路桥',274,212,'Q',('青阳港',)),put('青阳港铁路桥',272,258,'Q',('青阳港',)),put('石湖荡铁路桥',806,1868,'Q',('泖湖',)),put('米市渡',1182,2005,'F'),put('得胜港',1478,1945,'F'),put('闵行渡',1912,1852,'F'),put('北新泾桥',1740,857,'Q'))
towns={'昆山':(162,128),'嘉定':(1268,145),'南翔':(1480,560),'青浦':(712,1184),'松江':(1200,1800),'松江西':(1090,1800),'金山卫':(1500,3040),'枫泾':(330,2345),'朱泾':(870,2300),'亭林':(1470,2345),'张堰':(1375,2700),'泗泾':(1352,1337),'七宝':(1635,1172),'安亭':(888,530),'白鹤江':(858,688),'朱家角':(490,1350),'北新泾':(1735,885)}
for n,p in towns.items():
    c,r=cell(*p)
    if T[r][c] in 'WQF':
        c,r=min((math.dist(p,ctr(*x)),*x) for x in nb(c,r) if T[x[1]][x[0]] not in 'WQF')[1:]
    T[r][c]='T';print(n,(c,r),end=' ')
for n,p in dict(佘山=(1050,1412)).items():
    c,r=cell(*p);T[r][c]='H'
for n,p in dict(练塘=(445,1782),石湖荡=(715,1945),李塔汇=(948,1965),叶榭=(1540,2062),松隐=(1185,2300),华阳桥=(1350,1815),干巷=(1175,2600),吕巷=(955,2600),新仓=(980,3030),漕泾=(1865,2752),千墩=(318,632),纪王庙=(1338,762),重固=(975,942),诸翟=(1428,930),莘庄=(1718,1375),天马山=(842,1508),广富林=(1018,1562)).items():
    c,r=cell(*p)
    if T[r][c] in 'AC':T[r][c]='V'
json.dump(dict(k=4,left_top=[LX,LY],size=[(W-LX)*4,(H-LY)*4],origin=[(OX-LX)*4,(OY-LY)*4],cols=COLS,rows=ROWS,terrain=[''.join(r) for r in T],bridges=bridges),open('cells.json','w'),ensure_ascii=False)
print();[print('%2d %s%s'%(i,' ' if i&1 else '',' '.join(r))) for i,r in enumerate(T)]
v=cv2.imread('base.png')
col=dict(H=(20,90,20),W=(200,90,20),Q=(0,0,255),F=(255,0,255),R=(60,60,230),D=(60,160,230),T=(0,200,255),V=(60,160,60),C=(230,190,90),B=(150,220,240),L=(120,120,120),A=None)
o=v.copy()
for r in range(ROWS):
    for c in range(COLS):
        x,y=ctr(c,r);p=np.array([(x+R*math.cos(math.pi/3*i+math.pi/6),y+R*math.sin(math.pi/3*i+math.pi/6)) for i in range(6)]).round().astype(int)
        if col[T[r][c]]:cv2.fillPoly(o,[p],col[T[r][c]])
        cv2.polylines(v,[p],True,(90,90,90),1)
cv2.imwrite('cells.jpg',cv2.resize(cv2.addWeighted(v,.6,o,.4,0),None,fx=.62,fy=.62,interpolation=cv2.INTER_AREA))
