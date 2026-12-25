"""field.png -> tiles, and map.json for the game. Run where render.py was run; argument: the battle folder."""
import cv2,json,math,sys,os
O=sys.argv[1];os.makedirs(O+'/map',exist_ok=True)
im=cv2.imread('field.png');H,W=im.shape[:2];half=cv2.resize(im,(W//2,H//2),interpolation=cv2.INTER_AREA)
if '--data' not in sys.argv:
    for tag,a in(('a',im),('b',half)):
        h,w=a.shape[:2]
        for j in range(math.ceil(h/1024)):
            for i in range(math.ceil(w/1024)):cv2.imwrite(f'{O}/map/{tag}_{i}_{j}.webp',a[j*1024:j*1024+1032,i*1024:i*1024+1032],[cv2.IMWRITE_WEBP_QUALITY,92])
Q=json.load(open('cells.json'));G=json.load(open('geo.json'));K=Q['k'];LX,LY=Q['left_top'];OX,OY=Q['origin'];S=320;R=S/3**.5;COLS,ROWS=Q['cols'],Q['rows'];T=Q['terrain'];BR=Q['bridges']
def cell(x,y):return list(min(((OX+S*(c+.5*(r&1))-x)**2+(OY+R*1.5*r-y)**2,c,r) for r in range(ROWS) for c in range(COLS))[1:])
def ctr(c,r):return [round(OX+S*(c+.5*(r&1)),1),round(OY+R*1.5*r,1)]
f=lambda x,y:[round((x-LX)*K,1),round((y-LY)*K,1)]
SHOW=[ # id, name, kind, level, x, y (pixels of the joined sheet) or the cell, tag, note
('jinshanwei','金山卫','集镇',1,1500,3040,'史实','杭州湾边的明代卫城。1937年11月5日清晨，日军第10军在这一带海边登陆。日军随后在镇上和附近屠杀平民，有记载的一千多人。'),
('zhangyan','张堰','集镇',1,1375,2700,'史实','金山卫以北的镇子，日军第6师团由这里往北。'),
('tinglin','亭林','集镇',1,1470,2345,'史实','公路在这里会合，往北可到黄浦江边的得胜港。'),
('songyin','松隐','村庄',1,1185,2300,'史实','日军第6师团经张堰、松隐往黄浦江前进。'),
('zhujing','朱泾','集镇',1,870,2300,'史实','当时金山县政府所在的镇子。'),
('fengjing','枫泾','集镇',1,330,2345,'史实','沪杭铁路上的镇子，在江苏和浙江交界处。日军第18师团攻占这里，切断铁路。'),
('mishidu','米市渡','桥',1,'米市渡','史实','松江以南的黄浦江渡口。11月6日，日军先头部队到达这里。江上没有桥，靠渡船。'),
('desheng','得胜港','桥',1,'得胜港','史实','松江东南的黄浦江渡口。第107师沿江布防时到过这里。'),
('minhang','闵行渡','桥',1,'闵行渡','史实','公路在闵行过黄浦江的渡口。'),
('shihudang','石湖荡铁路桥','桥',1,'石湖荡铁路桥','推定','沪杭铁路过斜塘的桥，战史里叫“30号桥”。第108师第322旅曾在这里和日军争夺。桥的准确位置是推定的。'),
('songjiang','松江','集镇',1,1200,1800,'史实','县城，沪杭铁路和几条公路的会合点。第67军奉命在这里死守三天，掩护大部队后撤。'),
('sheshan','佘山','山',1,1050,1412,'史实','平原上的小山，在松江和青浦之间。山上有天主教堂。'),
('sijing','泗泾','集镇',1,1352,1337,'史实','松江到上海公路上的镇子。'),
('qibao','七宝','集镇',1,1635,1172,'史实','上海西郊的镇子。'),
('qingpu','青浦','集镇',1,712,1184,'史实','县城。上海西面的公路都在这里会合，是撤退的枢纽。第51师在这里阻击日军。'),
('zhujiajiao','朱家角','集镇',1,490,1350,'史实','淀山湖东边的镇子，水路多。'),
('baihe','白鹤港','桥',1,'白鹤港','史实','青浦到安亭的公路在这里过吴淞江，是去昆山必经的路。第67军军长吴克仁、第58师第174旅旅长吴继光先后在这一带阵亡。'),
('zhaotun','赵屯桥','桥',1,'赵屯桥','史实','青浦到昆山的公路在这里过吴淞江。'),
('huangdu','黄渡桥','桥',1,'黄渡桥','推定','黄渡镇边过吴淞江的地方。桥的位置是推定的。'),
('anting','安亭','集镇',1,888,530,'史实','吴淞江以北，京沪铁路旁的镇子。从青浦和南翔来的路在这里合到一起。'),
('nanxiang','南翔','集镇',1,1480,560,'史实','京沪铁路上的大镇，左翼中国军队的要点。'),
('jiading','嘉定','集镇',1,1268,145,'史实','县城，左翼中国军队的后方。'),
('kunshan','昆山','集镇',1,162,128,'史实','撤退的主要出口，往西通苏州。11月15日失守。'),
('beixinjing','北新泾','集镇',1,1735,885,'史实','苏州河南岸的镇子。10月底起，中国军队在这一带挡住过河的日军。'),
('kunshanqiao','青阳港公路桥','桥',2,'青阳港公路桥','史实','昆山以东，公路过青阳港的桥。'),
('kunshantie','青阳港铁路桥','桥',2,'青阳港铁路桥','史实','昆山以东，京沪铁路过青阳港的桥。'),
('caojing','漕泾','村庄',2,1865,2752,'史实','海边的村镇，日军第18师团一部在附近上岸。'),
('jinsi','金丝娘桥','村庄',2,1290,3142,'史实','江苏和浙江交界的海边，日军登陆的地点之一。'),
('ganxiang','干巷','村庄',2,1175,2600,'史实','张堰以西的镇子。'),
('lvxiang','吕巷','村庄',2,955,2600,'史实','朱泾以南的镇子。'),
('xincang','新仓','村庄',2,980,3030,'史实','平湖以东的镇子，第62师补充连驻在这里。'),
('yexie','叶榭','村庄',2,1540,2062,'史实','得胜港以南的镇子。'),
('litahui','李塔汇','村庄',2,948,1965,'史实','松江西南，第108师曾在这一带沿江布防。'),
('huayang','华阳桥','村庄',2,1350,1815,'史实','松江以东的公路边。'),
('tianmashan','天马山','村庄',2,842,1508,'史实','松江到青浦公路边的小山。'),
('guangfulin','广富林','村庄',2,1018,1562,'史实','松江西北的村子。'),
('liantang','练塘','村庄',2,445,1782,'史实','泖湖西岸的镇子。'),
('zhonggu','重固','村庄',2,975,942,'史实','青浦以北的镇子。'),
('zhudi','诸翟','村庄',2,1428,930,'史实','上海西郊的镇子。'),
('jiwang','纪王庙','村庄',2,1338,762,'史实','吴淞江南岸的镇子。'),
('xinzhuang','莘庄','村庄',2,1718,1375,'史实','沪杭铁路边的镇子。'),
('lujiabang','陆家浜','村庄',2,510,455,'史实','昆山东南，公路在这里分岔。图上写作“菉葭浜”。'),
('qiandun','千墩','村庄',2,318,632,'史实','吴淞江以南的镇子，有小路往西通苏州。'),
('waigang','外冈','村庄',2,1000,232,'史实','嘉定以西，公路往北通太仓。')]
pl=[]
for q in SHOW:
    if isinstance(q[4],str):i,n,k,l,b,t,note=q;c=list(BR[b]);p=ctr(*c)
    else:
        i,n,k,l,x,y,t,note=q;p=f(x,y);c=cell(*p)
        if T[c[1]][c[0]] in 'WQF':c=min(((ctr(a,b)[0]-p[0])**2+(ctr(a,b)[1]-p[1])**2,a,b) for b in range(ROWS) for a in range(COLS) if T[b][a] not in 'WQF')[1:]
    pl.append({'id':i,'name':n,'kind':k,'level':l,'pos':p,'cell':list(c),'tag':t,'note':note})
for i,n,c,note in [('to_suzhou','往苏州',(0,1),'公路和铁路往西通苏州、无锡，大部队从这里撤走。'),('to_taicang','往太仓',(10,0),'公路往北通太仓、常熟，左翼的部队可以从这里撤走。'),('to_luzhi','往苏州小路',(0,7),'吴淞江以南往西的小路，走得少。'),('to_shanghai','往上海市区',(23,14),'上海市区。日军从这个方向压过来。')]:
    pl.append({'id':i,'name':n,'kind':'路口','level':1,'pos':ctr(*c),'cell':list(c),'tag':'史实','note':note})
for i,n,p,note in [('bay','杭州湾',(1960,3040),'日军第10军的船队11月4日夜停在外海。'),('dianshan','淀山湖',(200,1290),'大湖，部队过不去。')]:
    pl.append({'id':i,'name':n,'kind':'江河','level':0,'pos':f(*p),'cell':cell(*f(*p)),'tag':'史实','note':note})
def lab(q,every):
    q=[f(*p) for p in q];q2=[]
    for a,b in zip(q,q[1:]):
        n=max(1,int(math.dist(a,b)/40));q2+=[(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n) for i in range(n)]
    q=[p for p in q2 if 60<p[0]<W-60 and 60<p[1]<H-60];L=[math.dist(a,b) for a,b in zip(q,q[1:])];Z=sum(L);out=[];n=max(1,round(Z/every))
    for i in range(n):
        d=Z*(i+.5)/n;acc=0
        for j,l in enumerate(L):
            if acc+l>=d:
                a,b=q[max(0,j-4)],q[min(len(q)-1,j+5)];an=math.atan2(b[1]-a[1],b[0]-a[0])
                if an>math.pi/2:an-=math.pi
                if an<=-math.pi/2:an+=math.pi
                p=q[j];nx,ny=-math.sin(an),math.cos(an);out.append([round(p[0]+nx*34),round(p[1]+ny*34),round(an,3)]);break
            acc+=l
    return out
roads=[{'name':n,'at':lab(q,3200)} for n,q in G['motor'].items() if n not in('米市渡—松江公路',)]+[{'name':n,'at':lab(q,3600)} for n,q in G['rail'].items()]
for r in roads:
    if r['name']=='松隐—米市渡公路':r['name']='松隐—松江公路'
roads+=[{'name':{'吴淞江上游':'吴淞江'}.get(n,n),'water':True,'at':lab(v['line'],2600)} for n,v in G['wide'].items()]
t=lambda n,i,v,c:{'name':n,'infantry':i,'vehicle':v,'cover':c,'shell':True}
TY={'R':t('公路',1,1,0),'D':t('大路、铁路路基',1,1,0),'Q':t('桥',1,1,0),'F':t('渡口',3,0,0),'A':t('农田和小河浜',2,0,10),'C':t('湖荡、宽河浜',3,0,0),'V':t('村庄、竹林',2,0,30),'T':t('集镇',2,2,30),'L':t('街区',2,2,40),'H':t('山林',2,0,40),'B':t('海滩',1,1,0),'W':t('大河、湖、海',0,0,0)}
json.dump({'名称':'淞沪会战：杭州湾登陆与大撤退','底图':'美国陆军制图局 L500 系列 1:250000 地图，NH 51-1（上海西）、NH 51-5（杭州），得克萨斯大学佩里—卡斯塔涅达图书馆','底图网址':'https://maps.lib.utexas.edu/maps/ams/china/',
'size':[W,H],'cols':COLS,'rows':ROWS,'hex':S,'origin':[OX,OY],'meters_per_hex':2000,'types':TY,'terrain':T,'places':pl,'roads':roads,'forbidden':[],'bridges':list(BR.values())},open(O+'/map.json','w'),ensure_ascii=False,indent=1)
c={}
for p in pl:
    if p['level']==1:c.setdefault(tuple(p['cell']),[]).append(p['name'])
print('同一格',[v for v in c.values() if len(v)>1]);print({p['name']:(p['cell'],T[p['cell'][1]][p['cell'][0]]) for p in pl})
