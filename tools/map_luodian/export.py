"""field.png -> tiles, and map.json for the game. Run where render.py was run; argument: the battle folder."""
import cv2,json,math,sys,os
O=sys.argv[1];os.makedirs(O+'/map',exist_ok=True)
im=cv2.imread('field.png');H,W=im.shape[:2];half=cv2.resize(im,(W//2,H//2),interpolation=cv2.INTER_AREA)
for tag,a in(('a',im),('b',half)):
    h,w=a.shape[:2]
    for j in range(math.ceil(h/1024)):
        for i in range(math.ceil(w/1024)):cv2.imwrite(f'{O}/map/{tag}_{i}_{j}.webp',a[j*1024:j*1024+1032,i*1024:i*1024+1032],[cv2.IMWRITE_WEBP_QUALITY,92])
Q=json.load(open('grid.json'));G=json.load(open('geo.json'));CE=json.load(open('cells.json'));K=Q['base_to_field']['k'];LX,LY=Q['base_to_field']['left_top_base_px']
OX,OY=Q['origin'];S=320;R=S/3**.5
def cell(x,y):return list(min(((OX+S*(c+.5*(r&1))-x)**2+(OY+R*1.5*r-y)**2,c,r) for r in range(30) for c in range(31))[1:])
raw=json.load(open('places.json'));raw=raw if isinstance(raw,list) else raw['places'];P={p['id']:p for p in raw if p.get('scan')}
f=lambda x,y:[round((x-LX)*K,1),round((y-LY)*K,1)]
SHOW=[ # id, name, kind, level, tag, note
('luodian','罗店镇','集镇',1,'史实','沿练祁河的商业镇，沪太、罗嘉两条公路在镇西交会。双方反复争夺的中心。'),
('chuanshazhen','川沙镇','集镇',1,'史实','江堤边的小镇，川沙河从镇旁入江。这是宝山的川沙镇，不是浦东的川沙县城。'),
('chuanshakou','川沙口','江口',1,'史实','川沙河入长江的地方。8月23日日军第11师团在川沙镇一带登陆。'),
('xiaochuansha','小川沙口','江口',1,'史实','川沙口西北的小河口。也有资料说日军在这里登陆。'),
('shidongkou','石洞口','江口',1,'史实','江堤上的水闸，顾泾塘从这里入江。'),
('yuepu','月浦镇','集镇',1,'史实','罗店与宝山之间的要点，后来也成为战场。'),
('xinzhen','新镇','集镇',1,'史实','马路塘边的小镇，在罗店与月浦之间。'),
('shengqiao','盛桥','集镇',1,'史实','顾泾塘上的小镇，三条大路在这里交会。老地图写作“盛家桥”。'),
('shixianggong','施相公庙','庙',1,'史实','罗嘉公路边，罗店以西约2.8公里。'),
('caowang','曹王庙','庙',1,'史实','罗店西北约4公里。'),
('lujiazhai','陆家宅','村庄',1,'推定','沪太公路边。第67师第201旅曾在陆家宅与日军交战。附近有好几处同名，位置是推定的。'),
('nantangkou','南塘口','村庄',1,'史实','马路塘南岸，罗店以东约2公里。北塘口就在对岸。'),
('zhujiazhai','朱家宅','村庄',2,'推定','镇北有两处朱家宅，这是靠近长街的一处。'),
('panzhai','潘宅','村庄',2,'史实','罗店以东约1公里。镇东几个村子曾反复争夺。'),
('mengzhai','孟宅','村庄',2,'史实','罗店以东约1公里，紧挨潘宅。'),
('tuzhuyuan','土竹阁','村庄',2,'史实','罗店以东约1.5公里。有的资料写作“土竹园”，这里照老地图。'),
('beitangkou','北塘口','村庄',2,'史实','马路塘北岸，和南塘口隔河相对。'),
('mushao','木杓镇','集镇',2,'史实','罗店以北约5公里，只有村子大小。'),
('beitu','西金家村','村庄',2,'推定','资料说9月4日中国军队曾攻占“西金家村一带”，位置是推定的。'),
('yangjiaqiao','杨家桥','村庄',2,'推定','老地图上至少有三处杨家桥，这里取离罗店最近的一处。'),
('nanzhudian','南朱店','村庄',2,'史实','罗店东南约4公里。'),
('shenjiaqiao','沈家桥','村庄',2,'史实','西北面较大的村子。'),
('dacunzhai','大村宅','村庄',2,'史实','江堤内侧最大的村子。'),
('linjiaqiao','林家桥','桥',2,'史实','盛桥到月浦的大路在这里过练祁河。'),
('xiqianqiao','西钱桥','桥',2,'史实','练祁河上的桥。'),
('dingjiazhai','丁家宅','村庄',2,'史实','罗店以南约3公里，南面较大的村子。')]
pl=[]
for i,n,k,l,t,note in SHOW:
    x,y=f(*P[i]['scan'])
    if i=='shidongkou':x,y=x-60,y+95       # onto the bank
    pl.append({'id':i,'name':n,'kind':k,'level':l,'pos':[x,y],'cell':cell(x,y),'tag':t,'note':note})
for i,n,x,y,note in [('to_liuhe','往浏河',2110,60,'沪太公路往西北通浏河。'),('to_jiading','往嘉定',150,6790,'罗嘉公路往西南通嘉定，援军从这里来。'),('to_liuhang','往刘家行',5330,8210,'沪太公路往南通刘家行、大场，援军从这里来。'),('to_baoshan','往宝山',9850,5450,'从月浦往东通宝山县城。')]:
    pl.append({'id':i,'name':n,'kind':'路口','level':1,'pos':[x,y],'cell':cell(x,y),'tag':'史实','note':note})
pl.append({'id':'yangtze','name':'长江','kind':'江河','level':0,'pos':[8300,900],'cell':cell(8300,900),'tag':'史实','note':'日军军舰停在江上，舰炮能打到岸上。'})
def lab(q,every,first=None):
    q=[f(*p) for p in q];q=[p for p in q if 60<p[0]<W-60 and 60<p[1]<H-60];L=[math.dist(a,b) for a,b in zip(q,q[1:])];T=sum(L);out=[];n=max(1,round(T/every))
    for i in range(n):
        d=T*(i+.5)/n;acc=0
        for j,l in enumerate(L):
            if acc+l>=d:
                a,b=q[max(0,j-6)],q[min(len(q)-1,j+7)];an=math.atan2(b[1]-a[1],b[0]-a[0])
                if an>math.pi/2:an-=math.pi
                if an<=-math.pi/2:an+=math.pi
                p=q[j];nx,ny=-math.sin(an),math.cos(an);out.append([round(p[0]+nx*34),round(p[1]+ny*34),round(an,3)]);break
            acc+=l
    return out
roads=[{'name':n,'at':lab(q,2600)} for n,q in G['named'].items() if n in('沪太公路','罗嘉公路')]
WN={k:v['line'] for k,v in G['wide_named'].items()}
for n,ks in {'练祁河':['练祁河西段','练祁河东段'],'顾泾塘':['顾泾塘'],'川沙河':['川沙河'],'荻泾':['荻泾'],'界泾河':['界泾河'],'马路塘':['马路塘西段','马路塘东段']}.items():
    roads.append({'name':n,'water':True,'at':[a for k in ks for a in lab(WN[k],2600)]})
TY={'R':{'name':'公路','infantry':1,'vehicle':1,'cover':0,'shell':True},'D':{'name':'大路','infantry':1,'vehicle':0,'cover':0,'shell':True},
'A':{'name':'农田和小河浜','infantry':2,'vehicle':0,'cover':10,'shell':True},'C':{'name':'较宽的河浜','infantry':3,'vehicle':0,'cover':0,'shell':True},
'V':{'name':'村庄、竹林','infantry':2,'vehicle':0,'cover':30,'shell':True},'T':{'name':'集镇','infantry':2,'vehicle':2,'cover':30,'shell':True},
'B':{'name':'江滩','infantry':2,'vehicle':2,'cover':0,'shell':True},'W':{'name':'长江','infantry':0,'vehicle':0,'cover':0,'shell':True}}
json.dump({'名称':'淞沪会战：罗店争夺战','底图':'日军1:25000航测图《上海近傍》罗店镇、刘家行、娄塘镇、嘉定城四幅，1932年，斯坦福大学图书馆收藏，公有领域','底图网址':'https://purl.stanford.edu/pr128bg8106',
'size':[W,H],'cols':31,'rows':30,'hex':S,'origin':[OX,OY],'meters_per_hex':500,'types':TY,'terrain':CE['terrain'],'places':pl,'roads':roads,'forbidden':[],'补的村庄【推定】':CE['added']},open(O+'/map.json','w'),ensure_ascii=False,indent=1)
c={}
for p in pl:
    if p['level']==1:c.setdefault(tuple(p['cell']),[]).append(p['name'])
print('同一格',[v for v in c.values() if len(v)>1]);print({p['name']:(p['cell'],CE['terrain'][p['cell'][1]][p['cell'][0]]) for p in pl});print([(r['name'],len(r['at'])) for r in roads])
