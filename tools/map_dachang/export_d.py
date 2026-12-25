"""field.png -> tiles, and map.json for the game. Run where render.py was run; argument: the battle folder."""
import cv2,json,math,sys,os
O=sys.argv[1];os.makedirs(O+'/map',exist_ok=True)
im=cv2.imread('field.png');H,W=im.shape[:2];half=cv2.resize(im,(W//2,H//2),interpolation=cv2.INTER_AREA)
for tag,a in(('a',im),('b',half)):
    h,w=a.shape[:2]
    for j in range(math.ceil(h/1024)):
        for i in range(math.ceil(w/1024)):cv2.imwrite(f'{O}/map/{tag}_{i}_{j}.webp',a[j*1024:j*1024+1032,i*1024:i*1024+1032],[cv2.IMWRITE_WEBP_QUALITY,92])
Q=json.load(open('cells.json'));G=json.load(open('geo.json'));K=Q['k'];LX,LY=Q['left_top'];OX,OY=Q['origin'];S=320;R=S/3**.5;COLS,ROWS=Q['cols'],Q['rows'];T=Q['terrain']
def cell(x,y):return list(min(((OX+S*(c+.5*(r&1))-x)**2+(OY+R*1.5*r-y)**2,c,r) for r in range(ROWS) for c in range(COLS))[1:])
f=lambda x,y:[round((x-LX)*K,1),round((y-LY)*K,1)]
SHOW=[ # id, name, kind, level, x, y (base pixels), tag, note
('dachang','大场镇','集镇',1,4680,3215,'史实','走马塘边的商业镇，四条公路在这里会合。守住大场，上海市区的中国军队才有退路。10月26日失守。'),
('tangqiao','塘桥','桥',1,3990,1185,'史实','沪太公路在这里过蕰藻浜。老地图写作“唐桥”。'),
('jijiaqiao','纪家桥','桥',1,6600,275,'史实','蕰藻浜下游的桥，从这里往南经庙行一带到江湾。'),
('chenjiahang','陈家行','集镇',1,1830,1905,'史实','蕰藻浜上游的小镇，双方反复争夺的要点。广西部队反攻时曾一度夺回。'),
('dunwusi','顿悟寺','庙',1,2130,1750,'史实','陈家行东面的寺庙和村子。10月21日夜反攻的争夺点。'),
('gejiapailou','葛家牌楼','村庄',1,3830,2400,'推定','10月14日夜起在这里激战五昼夜。老地图上只有“葛家神楼宅”，推定就是这里。'),
('heidahuang','黑大黄宅','村庄',1,3660,1550,'史实','蕰藻浜南岸，紧靠塘桥。10月上旬日军过河后争夺的村子。'),
('zhaojiajiao','东西赵家角','村庄',1,3090,1865,'史实','蕰藻浜南岸相邻的两个小村，10月上旬起反复争夺。'),
('taoyuanbang','桃园浜','村庄',1,2620,2270,'史实','分南北两村，在陈家行和大场之间。'),
('guangfu','广福','集镇',1,1060,585,'史实','刘行以西的小镇，中国军队左翼的要点。'),
('miaohang','庙行镇','集镇',1,6300,1710,'史实','大场以东的小镇，1932年“一·二八”时也打过恶战。'),
('jiangwan','江湾镇','集镇',1,7600,3225,'史实','市区以北的大镇，走马塘穿镇而过。'),
('zhenru','真如镇','集镇',1,3940,6180,'史实','京沪铁路以南的集镇，从大场往南撤退必须经过这一带。'),
('jiangqiao','江桥镇','集镇',1,1230,5610,'史实','吴淞江支流边的集镇，往南可到北新泾。'),
('beixinjing','北新泾镇','集镇',1,2650,7930,'史实','苏州河南岸的集镇。部队过河以后在这里集合。'),
('beixinjingqiao','北新泾桥','桥',1,2621,7765,'推定','公路过苏州河的地方。1932年的图上公路只到北岸，桥的位置是推定的。'),
('zhongshanqiao','中山路桥','桥',1,4479,7570,'史实','中山路过苏州河的桥，沪杭铁路桥就在旁边。'),
('beizhan','上海北站','车站',1,7330,6230,'史实','京沪铁路的终点，闸北守军的核心阵地。'),
('zhabei','闸北','街区',1,7480,5560,'史实','第88师从8月起一直坚守的街区。10月26日夜奉命撤出。'),
('sihang','四行仓库','仓库',1,7228,6655,'史实','苏州河北岸的钢筋水泥仓库，对岸就是公共租界。10月26日夜起由第88师第524团第1营留守。'),
('british','公共租界','租界',1,6500,7100,'史实','英美等国军队驻守，双方都不能进入。'),
('pengpu','彭浦镇','集镇',2,6030,4830,'史实','大场和闸北之间的小镇。'),
('hujiazhuang','胡家庄','村庄',2,5150,1040,'史实','蕰藻浜北岸较大的村子。老地图写作“胡家庄”。'),
('maqiaozhai','马桥宅','村庄',2,4290,2235,'史实','沪太公路边，塘桥和大场的正中间。'),
('majiazhai','马家宅','村庄',2,4420,2520,'史实','大场以北的公路边。'),
('laoluzhai','老陆宅','村庄',2,1530,1130,'史实','陈家行以北的村子。'),
('tangjiaqiao','唐家桥','村庄',2,1350,2195,'史实','陈家行西南，蕰藻浜在这里拐弯。'),
('tanjiatou','谈家头','村庄',2,2250,2280,'史实','桃园浜西面的村子。'),
('xujiaxiang','徐家巷','村庄',2,2780,2690,'史实','走马塘以北较大的村子。'),
('yangjing','杨泾','村庄',2,3530,3190,'史实','走马塘南岸，大场以西约2公里。老地图写作“杨子泾”。'),
('xiaonanxiang','小南翔','集镇',2,650,3200,'史实','蕰藻浜和走马塘在这一带会合，往西就是南翔。'),
('luoyangqiao','洛阳桥','村庄',2,2235,4040,'史实','南翔到真如的公路边。'),
('lijialou','李家楼','村庄',2,5180,1890,'史实','大场东北的村子。'),
('weicunqiao','魏村桥','村庄',2,6930,3400,'史实','江湾镇西口，公路从这里折向南。'),
('yangjiaqiao','杨家桥','村庄',2,3700,5180,'史实','真如车站旁，铁路和几条公路在这里交叉。'),
('tanziwan','潭子湾','街区',2,5640,5850,'史实','闸北西头，铁路在这里分岔。老地图写作“潭子港”。'),
('caojiadu','曹家渡','街区',2,5080,7330,'史实','苏州河南岸的工厂区，紧靠租界。')]
pl=[]
for i,n,k,l,x,y,t,note in SHOW:
    x,y=f(x,y);pl.append({'id':i,'name':n,'kind':k,'level':l,'pos':[x,y],'cell':cell(x,y),'tag':t,'note':note})
for i,n,x,y,note in [('to_liuhang','往刘行',2965,300,'沪太公路往北通刘行、罗店，日军从这里来。'),('to_nanxiang','往南翔',130,3700,'公路往西通南翔、苏州，援军从这里来。'),('to_wusong','往吴淞',7000,300,'蕰藻浜往东流到吴淞入黄浦江。'),('to_hongqiao','往虹桥',2470,7985,'往南通虹桥、青浦，撤下来的部队从这里走。')]:
    x,y=f(x,y);pl.append({'id':i,'name':n,'kind':'路口','level':1,'pos':[x,y],'cell':cell(x,y),'tag':'史实','note':note})
H,W=cv2.imread('field.png').shape[:2]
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

SH={'沪太公路':['沪太公路北段','沪太公路南段'],'大场—真如公路':['大场—真如公路'],'大场—江湾公路':['大场—江湾公路'],'真如—北新泾公路':['真如—北新泾公路'],'真如—南翔公路':['真如—南翔公路'],'中山路':['中山路']}
roads=[{'name':n,'at':[a for k in ks for a in lab(G['motor'][k],2600)]} for n,ks in SH.items()]
roads+=[{'name':'京沪铁路','at':lab(G['rail']['京沪铁路'],3400)},{'name':'淞沪铁路','at':lab(G['rail']['淞沪铁路'],3000)}]
for n,ks in {'蕰藻浜':['蕰藻浜东段','蕰藻浜西段'],'苏州河':['苏州河西段','苏州河东段'],'走马塘':['走马塘'],'荻泾':['荻泾'],'俞泾浦':['俞泾浦'],'彭越浦':['彭越浦'],'泗塘':['泗塘']}.items():
    roads.append({'name':n,'water':True,'at':[a for k in ks for a in lab(G['wide'][k]['line'][:30] if k=='荻泾' else G['wide'][k]['line'],2600)]})
TY={'R':{'name':'公路','infantry':1,'vehicle':1,'cover':0,'shell':True},'D':{'name':'大路','infantry':1,'vehicle':1,'cover':0,'shell':True},'Q':{'name':'桥','infantry':1,'vehicle':1,'cover':0,'shell':True},
'A':{'name':'农田和小河浜','infantry':2,'vehicle':0,'cover':10,'shell':True},'C':{'name':'较宽的河浜','infantry':3,'vehicle':0,'cover':0,'shell':True},
'V':{'name':'村庄、竹林','infantry':2,'vehicle':0,'cover':30,'shell':True},'T':{'name':'集镇','infantry':2,'vehicle':2,'cover':30,'shell':True},
'L':{'name':'街区','infantry':2,'vehicle':2,'cover':40,'shell':True},'W':{'name':'大河','infantry':0,'vehicle':0,'cover':0,'shell':True},
'X':{'name':'公共租界、法租界','infantry':0,'vehicle':0,'cover':0,'shell':False}}
json.dump({'名称':'淞沪会战：蕰藻浜与大场','底图':'日军1:25000航测图《上海近傍》刘家行、大场镇、法华镇、江湾、宝山五幅，1932年；《大上海新地图》，1937年。斯坦福大学图书馆收藏，公有领域','底图网址':'https://purl.stanford.edu/cb341wy2516',
'size':[W,H],'cols':COLS,'rows':ROWS,'hex':S,'origin':[OX,OY],'meters_per_hex':500,'types':TY,'terrain':T,'places':pl,'roads':roads,'forbidden':[],'bridges':[b[:2] for b in Q['bridges']]},open(O+'/map.json','w'),ensure_ascii=False,indent=1)
c={}
for p in pl:
    if p['level']==1:c.setdefault(tuple(p['cell']),[]).append(p['name'])
print('同一格',[v for v in c.values() if len(v)>1]);print({p['name']:(p['cell'],T[p['cell'][1]][p['cell'][0]]) for p in pl});print([(r['name'],len(r['at'])) for r in roads])
