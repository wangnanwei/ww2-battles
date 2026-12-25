"""Writes battles/dachang_1937/units.json. Run from the project folder: python3 tools/dachang/units.py
Troops, dates and conditions of victory; the sources are in docs/淞沪会战_第三版.md. Positions are pixels of the old map
(docs/资料, 1 px = 2 m), so that they can be checked against it."""
import json, math

F = "battles/dachang_1937/"
m = json.load(open(F + "map.json"))
T, S = m["terrain"], 320
R = S / math.sqrt(3)
OX, OY = m["origin"]


def cell(x, y):
    a, b = (x - 60) * 1.28, (y - 250) * 1.28
    return list(min(((OX + S * (c + .5 * (r & 1)) - a) ** 2 + (OY + R * 1.5 * r - b) ** 2, c, r) for r in range(m["rows"]) for c in range(m["cols"]))[1:])


units, used = [], {}


def add(side, id, name, short, full, at, turn, strength, tag, note, kind="infantry", **more):
    c = cell(*at)
    k = T[c[1]][c[0]]
    assert k not in "WX" and (kind == "infantry" or k in "RDQT"), (id, c, k)
    if turn == 1:
        assert tuple(c) not in used, (id, used.get(tuple(c)), c)
        used[tuple(c)] = id
    units.append(dict(id=id, side=side, name=name, short=short, full=full, kind=kind, strength=strength, cell=c, turn=turn, tag=tag, note=note, **more))
    print(id, c, k, "回合", turn)


cn = lambda *a, **k: add("CN", *a, **k)
jp = lambda *a, **k: add("JP", *a, **k)
WEST, SOUTH = (70, 3790), (3300, 6400)

# ---- 14 October, evening of the third day of the Japanese attack on the south bank
cn("c133", "第133师", "133师", "第20军 第133师（杨汉域）", (1830, 1905), 1, 8, "史实", "川军。10月10日起在陈家行一带作战，16日至18日陆续交防给第48军。全军伤亡约八千人。")
cn("c134", "第134师", "134师", "第20军 第134师（杨汉忠）", (2130, 1750), 1, 8, "史实", "川军。10月14日接防顿悟寺、盛宅，15日夜到17日凌晨反复争夺顿悟寺。")
cn("c1", "第1师", "1师", "第1军 第1师（军长胡宗南）", (2820, 2330), 1, 7, "推定", "第1军10月上旬起在西塘桥、赵家角、张家楼下宅一线作战。开局位置是推定的。")
cn("c78", "第78师", "78师", "第1军 第78师（李文）", (2500, 2120), 1, 7, "推定", "10月8日至19日在北桃园浜附近和日军第7联队激战。开局位置是推定的。")
cn("c55", "第55旅", "55旅", "第19师 第55旅（唐伯寅）", (3830, 2400), 1, 9, "史实", "湘军。10月12日接替税警总团，守季项宅、葛家神楼（葛家牌楼）、黄港。23日夜奉令撤到真如。")
cn("c57b", "第57旅", "57旅", "第19师 第57旅", (3450, 2450), 1, 9, "史实", "湘军。和第55旅一起守葛家牌楼、黄港、湖里宅。")
cn("c3", "第3师", "3师", "第3师（李玉堂）", (4450, 1780), 1, 9, "史实", "10月9日至11日接替第61师，守沪太公路以东、蕰藻浜以南。")
cn("c87", "第87师", "87师", "第87师（王敬久）", (5620, 1200), 1, 8, "史实", "守庙行以北、蕰藻浜以南的唐家宅一带。大场失守以后奉令撤退。")
cn("c36", "第36师", "36师", "第36师（宋希濂）", (6300, 1710), 1, 9, "推定", "守江湾、庙行一线。23日第108旅调到大场以南待命，后来掩护全军撤退。开局位置是推定的。")
cn("c88", "第88师", "88师", "第88师（孙元良）", (7480, 5000), 1, 9, "史实", "从8月起一直守闸北。10月26日夜奉令撤退，留第524团第1营守四行仓库。")
cn("c18a", "第52旅", "52旅", "第18师 第52旅", (4680, 3215), 1, 10, "推定", "湘军，师长朱耀华。先作为第9集团军的预备队，23日起守大场镇到小石桥。")
cn("c18b", "第54旅", "54旅", "第18师 第54旅", (4400, 3420), 1, 10, "推定", "湘军，师长朱耀华。23日起守大场镇到小石桥。开局位置是推定的。")
cn("c57", "第57师", "57师", "第69军 第57师（阮肇昌）", (1530, 1130), 1, 8, "史实", "守陈家行到老陆宅之间，属左翼军。")
cn("ctax", "税警总团", "税警", "税警总团（黄杰）", (2640, 7990), 1, 5, "史实", "10月上旬在蕰藻浜南岸伤亡很重，14日撤到北新泾整补。后来守苏州河南岸。", stay=True)
# ---- those that came later
cn("c26", "第26师", "26师", "第43军 第26师（刘雨卿）", (3830, 4000), 4, 9, "史实", "川军。10月16日接防马桥宅、季项宅。23日交防给第18师。")
cn("c517", "第517旅", "517旅", "第48军 第173师 第517旅", WEST, 4, 10, "史实", "广西部队，师长贺维珍。10月15日夜至16日到陈家行、谈家头一线。")
cn("c519", "第519旅", "519旅", "第48军 第173师 第519旅（庞汉祯）", WEST, 4, 10, "史实", "广西部队。旅长庞汉祯在反攻中阵亡。所属师的写法各书不同，这里照战斗经过。")
cn("c520", "第520旅", "520旅", "第48军 第174师 第520旅", WEST, 7, 10, "史实", "广西部队，师长王赞斌。10月17日到北侯宅、朱宅、新泾桥一带。")
cn("c522", "第522旅", "522旅", "第48军 第174师 第522旅", WEST, 7, 10, "推定", "广西部队，师长王赞斌。到达日期按全师推定。")
cn("c511", "第511旅", "511旅", "第7军 第171师 第511旅（秦霖）", WEST, 9, 10, "史实", "广西部队，师长杨俊昌。旅长秦霖在反攻中阵亡。第508旅没有赶上。")
cn("c176", "第176师先头", "176师", "第48军 第176师 先头部队（区寿年）", WEST, 9, 8, "史实", "广西部队。反攻开始时只有第1051团到达，配属第1020团。21日夜一度攻进顿悟寺。")
cn("c66", "第66军", "66军", "第66军（叶肇）", (300, 1500), 9, 9, "推定", "广东部队。左翼军的反攻部队，从孟家宅、马家宅向东进攻。到达位置是推定的。")
cn("c514", "第514旅", "514旅", "第48军 第176师 第514旅", WEST, 13, 10, "史实", "广西部队。10月22日才到战场。")

third = "10月上旬渡过蕰藻浜，伤亡很重：第34联队10月9日只剩三百多人，后来得到补充。"
jp("j7", "步兵第7联队", "7联", "第9师团 第6旅团 步兵第7联队", (2560, 1500), 1, 8, "推定", "10月9日起攻北桃园浜以西，第2大队长原田隆道被击毙。开局位置是推定的。")
jp("j19", "步兵第19联队", "19联", "第9师团 第18旅团 步兵第19联队", (2150, 1380), 1, 8, "史实", "从10月7日起攻陈家行、顿悟寺。")
jp("j35", "步兵第35联队", "35联", "第9师团 第6旅团 步兵第35联队", (3090, 1865), 1, 9, "推定", "第9师团的一部分已经在南岸的赵家角一带。各联队的位置是推定的。")
jp("j36", "步兵第36联队", "36联", "第9师团 第18旅团 步兵第36联队", (2960, 270), 9, 10, "史实", "师团预备队，10月19日投入中间一线。")
jp("j6", "步兵第6联队", "6联", "第3师团 第5旅团 步兵第6联队", (3560, 1640), 1, 7, "推定", third + "位置是推定的。")
jp("j68", "步兵第68联队", "68联", "第3师团 第5旅团 步兵第68联队", (3870, 1650), 1, 8, "推定", third + "位置是推定的。")
jp("j18", "步兵第18联队", "18联", "第3师团 第29旅团 步兵第18联队", (4050, 1450), 1, 8, "推定", third + "位置是推定的。")
jp("j34", "步兵第34联队", "34联", "第3师团 第29旅团 步兵第34联队", (3870, 930), 1, 7, "推定", third + "位置是推定的。")
jp("j101", "步兵第101联队", "101联", "第101师团 第101旅团 步兵第101联队", (4400, 1000), 1, 7, "推定", "10月上旬在蕰藻浜渡河，伤亡很大，进展很慢。位置是推定的。")
jp("j157", "步兵第157联队", "157联", "第101师团 第102旅团 步兵第157联队", (4900, 980), 1, 8, "推定", "第101师团的右翼队。位置是推定的。")
jp("j149", "步兵第149联队", "149联", "第101师团 第101旅团 步兵第149联队", (5480, 520), 1, 8, "推定", "第101师团的左翼队，联队长津田辰参。位置是推定的。")
jp("j65", "步兵第65联队", "65联", "第13师团 第103旅团 步兵第65联队", (1900, 640), 1, 9, "推定", "第13师团在西面掩护进攻部队的侧翼，也攻过老陆宅一带。位置是推定的。")
jp("j104", "步兵第104联队", "104联", "第13师团 第103旅团 步兵第104联队", (1250, 380), 1, 9, "推定", "第13师团在西面掩护进攻部队的侧翼。位置是推定的。")
jp("j116", "步兵第116联队", "116联", "第13师团 第26旅团 步兵第116联队", (2960, 270), 11, 10, "推定", "第13师团原来是二线部队。投入的日期和地点是推定的。")
tank = "战车第5大队，大队长细见惟雄，配属第3师团。全大队有八九式中战车32辆、九四式轻装甲车15辆。"
jp("jt1", "战车第1中队", "战车1", "战车第5大队 第1中队", (3760, 620), 1, 8, "推定", tank + "各中队的位置是推定的。", kind="tank")
jp("jt2", "战车第2中队", "战车2", "战车第5大队 第2中队", (3560, 580), 1, 8, "推定", tank + "各中队的位置是推定的。", kind="tank")
jp("jt3", "战车第3中队", "战车3", "战车第5大队 第3中队", (2960, 270), 17, 8, "推定", tank + "攻大场时出动四十多辆，见于多篇文章。", kind="tank")

KR = "抗日战争纪念网"
REV = "《以中日双方史料解读抗日战争：淞沪会战藴藻浜反击战》，知乎"
GOV = "上海市政协《苏州河与上海抗战》"
days = [
    (14, "日军连攻六天，南岸的税警总团、第61师、第8师伤亡极重，撤下去整补。第19师、第20军、第1军接防。当夜日军猛扑葛家牌楼。", KR),
    (15, "顿悟寺失守，第20军当夜反击。第21集团军到达上海附近。", "四川抗战史料，" + KR),
    (16, "第26师接防马桥宅。第173师赶到陈家行、谈家头，和日军交战。", REV),
    (17, "葛家牌楼阵地被突破。第174师投入陈家行一带的战斗。第20军伤亡约八千人，陆续撤下。", "《一寸山河一寸血》，澎湃"),
    (20, "第21集团军陆续接防。反攻原定19日，因为部队连日作战，有的刚到，改在21日晚。", "《淞沪会战之防御战（上）》，知乎"),
    (21, "晚上7时炮兵开火，8时反攻开始。一部攻进顿悟寺，但隔着河，后续部队上不去。", "凤凰网《蕰藻浜两岸反攻作战》"),
    (22, "日军在飞机和重炮支援下反击。旅长庞汉祯、秦霖和三位团长先后阵亡。", "今日中国《淞沪会战大事记》"),
    (23, "反攻失利。第21集团军撤到走马塘一线，第18师接防大场。日军第9师团推进到走马塘。", REV),
    (24, "日军准备总攻大场。这一天的详细经过，还没有查到可靠资料。", "待核实"),
    (25, "日军用大量飞机、重炮和四十多辆战车，突破大场以西的胡家宅、塔河桥，走马塘失守。", "百度百科《蕰藻浜战斗》"),
    (26, "大场失守。晚上11时左右，命令下达：南翔以东的部队撤过苏州河。第88师第524团第1营留守四行仓库。", GOV),
]
LOST = ["heidahuang", "zhaojiajiao"]
SHOW = ["dachang", "gejiapailou", "chenjiahang", "dunwusi", "zhaojiajiao", "heidahuang", "miaohang", "zhenru"]
TRACK = SHOW + ["taoyuanbang", "guangfu", "jiangwan", "zhabei", "beixinjingqiao", "zhongshanqiao", "tangqiao"]
BANK = ["chenjiahang", "dunwusi", "zhaojiajiao", "heidahuang", "gejiapailou"]
for i in TRACK:
    assert any(p["id"] == i for p in m["places"]), i

zones = []
jpc = [u["cell"] for u in units if u["side"] == "JP" and u["turn"] == 1]
for y in range(m["rows"]):
    row = ""
    for x in range(m["cols"]):
        # brigades between the creek and Dachang may be placed anew
        row += "C" if 7 <= y <= 15 and 4 <= x <= 20 and T[y][x] not in "WX" else "."
    zones.append(row)
for u in units:
    if u["side"] == "CN" and u["turn"] == 1:
        x, y = u["cell"]
        if zones[y][x] != "C":
            u["zone"] = "F"          # stays where it is
exits = [
    {"id": "bx", "name": "北新泾桥", "cells": [[10, 34], [9, 35], [10, 35]], "limit": 2},
    {"id": "zs", "name": "中山路桥", "cells": [[17, 33], [18, 34]], "limit": 2},
    {"id": "nx", "name": "往南翔的公路", "cells": [[0, 15], [0, 16], [0, 18], [0, 19]], "limit": 2},
]
for e in exits:
    for c in e["cells"]:
        assert T[c[1]][c[0]] not in "WX", (e["name"], c)
D = "历史上反攻分几路同时进行，准备仓促。"
d = {
    "rules": "creek", "month": 10,
    "pause": {"after": 8, "days": 2},
    "field": {
        "air": {"sorties": [2, 3, 3], "more": [0, 1, 2], "more_from": 1024, "soft": 1.4, "fort": 1},
        "battery": {"day": 2, "from": 1014, "late": 4, "late_from": 1024, "soft": 1.6, "fort": 2, "reach": 3},
        "camp": {"west": -1, "from_row": 0, "south": 20, "beds": 3, "rest": 2},
        "pause": {"camp": 3, "front": 1, "regroup": 4, "enemy": 0, "leave": []},
        "line": ["zhenru", "dachang"], "heavy_loss": 2, "raid_cover": 0.5, "town": 1.75,
        "pace": 0.7, "march": 4, "march_free": 3,
        "grenades": 2.0,
        "withdraw_from": 17, "keep": 0.6, "garrison": 6, "assault_fill": [1, 2, 3], "exits": exits,
        "pontoons": [{"cell": [17, 4], "turn": 1}, {"cell": [20, 4], "turn": 5}, {"cell": [22, 2], "turn": 9}],
        "offensive": {"to": 16, "share": 0.25, "most": 3, "back_open": 1.5},
    },
    "units": units, "zones": zones, "objectives": SHOW,
    "owners": {k: "JP" if k in LOST + ["tangqiao"] else "CN" for k in TRACK},
    "days": [{"month": 10, "day": a, "text": b, "weather": "", "source": c} for a, b, c in days],
    "ships": [],
    "support": [
        {"side": "JP", "name": "日军飞机", "note": "每个白天出动3次（简单2次），10月24日起增加。全图都能打。夜间不出动。"},
        {"side": "JP", "name": "日军重炮", "note": "每个白天2次，10月24日起4次。能打日军步兵前面3格以内的目标。"},
        {"side": "CN", "name": "第21集团军的炮兵", "note": "下令总反攻以后，可以开火4次。"},
    ],
    "forts": [{"cell": c, "hp": 2, "side": "CN", "kind": "barricade", "name": "战壕"} for c in
              [next(u["cell"] for u in units if u["id"] == i) for i in ("c133", "c55", "c57b", "c3", "c87", "c1", "c78", "c57", "c88", "c36") if True]
              if T[c[1]][c[0]] not in "TC"],
    "mine_spots": [], "enemy_mines": 0, "player_mines": 4,
    "artillery": {"day": 0, "night": 0, "soft": 3, "armor": 1.5, "fort": 2},
    "naval": {"day": 0, "night": 0, "soft": 0, "armor": 0, "fort": 0, "range": -1},
    "counterattack": [0, 0],
    "victory": {
        "marks": [{"id": "early_loss", "enemy_hold": ["dachang"], "n": 1, "turns": 3, "before": 17, "news": ""}],
        "enough": [], "enough_result": "campaign",
        "at_once": [{"if": {"mark": "early_loss"}, "result": "defeat", "text": "10月24日以前就丢了大场，上海市区的中国军队来不及撤退。"}],
        "at_end": [
            {"if": {"held": ["dachang"] + BANK, "kept": True}, "result": "decisive", "text": "守住了大场，把日军赶回了蕰藻浜北岸，{saved}个部队保住了{kept}个。"},
            {"if": {"held": ["dachang"], "kept": True}, "result": "campaign", "text": "守住了大场，{saved}个部队保住了{kept}个。"},
            {"if": {"held": ["dachang"], "kept_least": 0.45}, "result": "partial", "text": "守住了大场，但保住的部队不够：撤走{gone}个，留守的最多算6个，一共{kept}个，需要{goal}个。"},
            {"if": {"held": ["dachang"]}, "result": "near", "text": "守住了大场，但部队几乎都拼在了阵地上：撤走{gone}个，留守的最多算6个，一共只保住{kept}个。"},
            {"if": {"saved": 0.7}, "result": "partial", "text": "大场失守，但{saved}个部队里有{gone}个安全撤走，主力保住了。"},
            {"if": {"saved": 0.4}, "result": "near", "text": "大场失守，{saved}个部队里有{gone}个撤过了苏州河。"},
            {"if": {}, "result": "defeat", "text": "大场失守，{saved}个部队里只有{gone}个撤出来，大部分被围。"},
        ],
    },
    "ai": {
        "town": "dachang", "line": ["zhenru", "zhongshanqiao", "beixinjingqiao"], "beach": "tangqiao", "assault_from": 1024,
        "groups": [
            {"name": "第9师团", "assault": True, "units": ["j7", "j19", "j35", "j36", "j116"], "aims": ["dunwusi", "chenjiahang", "taoyuanbang", "xujiaxiang", "yangjing", "dachang", "zhenru", "beixinjingqiao"]},
            {"name": "第3师团", "assault": True, "units": ["j6", "j68", "j18", "j34", "jt1", "jt2", "jt3"], "aims": ["gejiapailou", "maqiaozhai", "majiazhai", "dachang", "zhenru", "zhongshanqiao"]},
            {"name": "第101师团", "units": ["j101", "j157", "j149"], "aims": ["lijialou", "miaohang", "jiangwan", "zhabei"]},
            {"name": "第13师团", "units": ["j65", "j104"], "aims": ["laoluzhai", "tangjiaqiao", "xiaonanxiang"]},
        ],
    },
    "variants": [
        {"id": "history", "name": "历史路线", "sub": "10月14日白天开始，共22回合", "hypothesis": False, "first_day": 14, "turns": 22, "shift": 0,
         "offensive": {"from": 9, "guns": 4, "more": 0},
         "text": "日军已经在蕰藻浜南岸占了一块地方。先守住四天，等广西部队到达后反攻一次，最后掩护大部队撤过苏州河。",
         "facts": ["10月20日起可以下令总反攻，只有一次", "24日起部队可以从两座桥和往南翔的公路撤走", "大场守到26日夜，并且保住六成部队，是战役胜利。留在场上的最多算6个，其余要先撤走；守住了但伤亡过重，或者大场丢了但撤出七成，是局部胜利"]},
        {"id": "gather", "name": "集中反攻", "sub": "10月14日白天开始，共22回合", "hypothesis": True, "first_day": 14, "turns": 22, "shift": 0,
         "offensive": {"from": 11, "guns": 7, "more": 0.1},
         "text": D + "这里假设推迟一天，等炮兵和第176师都到齐，再集中打一处。代价是日军也多准备了一天。",
         "facts": ["总反攻最早在10月21日，可以开炮7次，集中进攻的加成更大", "第514旅提前到21日", "日军第116联队提前到20日"],
         "late": {"c514": 11, "j116": 9}},
    ],
}
ids = {u["id"] for u in units}
names = {p["id"] for p in m["places"]}
for g in d["ai"]["groups"]:
    assert set(g["units"]) <= ids and set(g["aims"]) <= names, g
assert ids - {i for g in d["ai"]["groups"] for i in g["units"]} == {u["id"] for u in units if u["side"] == "CN"}
json.dump(d, open(F + "units.json", "w"), ensure_ascii=False, indent=1)
print(len([u for u in units if u["side"] == "CN"]), len([u for u in units if u["side"] == "JP"]))
