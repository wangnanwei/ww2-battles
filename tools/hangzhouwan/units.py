"""Writes battles/hangzhouwan_1937/units.json. Run from the project folder: python3 tools/hangzhouwan/units.py
Troops, dates and conditions of victory; the sources are in docs/淞沪会战_第四版.md. Positions are cells of the map (2 km)."""
import json, sys

F = "battles/hangzhouwan_1937/"
m = json.load(open(F + "map.json"))
T = m["terrain"]
P = {p["id"]: p["cell"] for p in m["places"]}
units, used = [], {}


def add(side, id, name, short, full, c, turn, strength, tag, note, kind="infantry", **more):
    k = T[c[1]][c[0]]
    assert k not in "WX" and not (kind == "column" and k == "F"), (id, c, k)
    if turn == 1:
        assert tuple(c) not in used, (id, used.get(tuple(c)), c)
        used[tuple(c)] = id
    units.append(dict(id=id, side=side, name=name, short=short, full=full, kind=kind, strength=strength, cell=list(c), turn=turn, tag=tag, note=note, **more))


cn = lambda *a, **k: add("CN", *a, **k)
jp = lambda *a, **k: add("JP", *a, **k)
# ---- the brigades that hold on
cn("c62a", "第62师留守部队", "62师留守", "第28军 第62师（陶柳）留守部队", P["jinshanwei"], 1, 2, "史实", "湘军。主力10月28日起调往浦东，海边只留下几百人。11月5日清晨在海边抵抗，几乎全部牺牲。", zone="F")
cn("c187", "第187旅", "187旅", "第28军 第63师 第187旅（李伯蛟）", P["xincang"], 1, 6, "推定", "湘军。原来守乍浦、澉浦，11月5日奉命驰援金山卫。旅长李伯蛟在战斗中中炮，后来牺牲。开局位置是推定的。", zone="F")
cn("cbao", "松江保安队", "保安队", "江苏省第三区保安部队", P["songjiang"], 1, 3, "史实", "松江的地方保安部队，装备差。负责的专员和第67军一起奉命死守松江三天。")
cn("c45", "独立第45旅", "独45旅", "独立第45旅（张銮基）", (21, 30), 1, 7, "推定", "守黄浦江和杭州湾之间。11月11日还在亭林、松隐一带和日军激战。开局位置是推定的。")
cn("c62", "第62师主力", "62师", "第28军 第62师（陶柳）主力", (23, 31), 3, 7, "推定", "从浦东调回来增援。到达的日期和地点是推定的。")
cn("c43", "第43军残部", "43军", "第43军残部（郭汝栋）", (13, 23), 3, 2, "史实", "川军。在上海打了两个多月，到松江时只剩残部，有的资料说五百多人，有的说百余人。也有的写作第40军。")
cn("c321", "第321旅", "321旅", "第67军 第107师 第321旅（朱之荣）", (7, 16), 3, 9, "史实", "东北军，师长金奎璧。刚从河南调来，冒雨急行军赶到松江。旅长朱之荣在城南阵亡。")
cn("c319", "第319旅", "319旅", "第67军 第107师 第319旅（吴骞）", (8, 17), 3, 9, "史实", "东北军，师长金奎璧。在黄浦江北岸的米市渡、得胜港一线布防，旅长吴骞负重伤。")
cn("c322", "第322旅", "322旅", "第67军 第108师 第322旅（刘启文）", (6, 14), 3, 9, "史实", "东北军，师长张文清。6日晚争夺石湖荡以东的30号桥。旅长刘启文阵亡。")
cn("c324", "第324旅", "324旅", "第67军 第108师 第324旅（夏树勋）", (7, 13), 3, 9, "史实", "东北军，师长张文清。在松江西门外的大桥附近激战。")
cn("c151", "第151旅", "151旅", "第74军 第51师（王耀武）第151旅", (10, 6), 8, 7, "推定", "第51师奉命守青浦，掩护大部队后撤，战后上报伤亡两千八百多人。旅的位置是推定的。")
cn("c153", "第153旅", "153旅", "第74军 第51师（王耀武）第153旅", (11, 6), 8, 7, "推定", "第51师奉命守青浦，掩护大部队后撤。旅的位置是推定的。")
cn("c172", "第172旅", "172旅", "第74军 第58师（冯圣法）第172旅", (8, 5), 8, 6, "推定", "第58师守白鹤港一带。旅的位置是推定的。")
cn("c174", "第174旅", "174旅", "第74军 第58师（冯圣法）第174旅（吴继光）", (9, 6), 8, 6, "史实", "守白鹤港，掩护大部队过吴淞江。旅长吴继光在这里阵亡。")
# ---- the columns
S = "10月底起在苏州河南岸作战，伤亡很重。"
N = "在南翔、嘉定一带守左翼。10日晚才接到撤退命令。"
W = "具体位置和撤退路线是推定的。"
col = lambda id, name, short, full, c, n, z, note, tag="推定": cn(id, name, short, full, c, 1, n, tag, note, kind="column", zone=z)
col("m88", "第88师", "88师", "第72军 第88师（孙元良）", (21, 12), 5, "S", S + "第524团第1营留守四行仓库，已经撤进租界。" + W)
col("m87", "第87师", "87师", "第71军 第87师（王敬久）", (20, 12), 5, "S", S + W)
col("m36", "第36师", "36师", "第78军 第36师（宋希濂）", (19, 12), 5, "S", S + "军长宋希濂回忆，9日傍晚先接到再守几天的命令，晚上8时又命令当晚撤走，“这一夜的退却，简直是混乱极了”。" + W, "史实")
col("mtax", "税警总团", "税警", "第8军 税警总团（黄杰）", (18, 12), 4, "S", "在刘家宅、周家桥一带和过河的日军拼杀，几乎打光。" + W)
col("m61", "第61师", "61师", "第61师", (18, 11), 5, "S", S + W)
col("m1", "第1师", "1师", "第1军 第1师（军长胡宗南）", (17, 11), 5, "S", S + W)
col("m78", "第78师", "78师", "第1军 第78师（李文）", (16, 11), 5, "S", S + W)
col("m54", "第54师", "54师", "第54师", (15, 11), 5, "S", S + W)
col("m171", "第171师", "171师", "第7军 第171师（杨俊昌）", (14, 11), 5, "S", "广西部队。10月下旬反攻伤亡很大，后来调到苏州河南岸。" + W)
col("m11", "第11师", "11师", "第18军 第11师", (18, 6), 5, "N", N + W)
col("m98", "第98师", "98师", "第98师（夏楚中）", (17, 5), 5, "N", N + W)
col("m14", "第14师", "14师", "第14师", (15, 3), 5, "N", N + W)
col("m173", "第173师", "173师", "第48军 第173师（贺维珍）", (17, 7), 5, "N", "广西部队。" + N + W)
col("m66", "第66军", "66军", "第66军（叶肇）", (14, 1), 5, "N", "广东部队。" + N + W)

# ---- the Japanese
B = "11月5日清晨在金山卫一带登陆，经张堰、松隐往北打。"
jp("j13", "步兵第13联队", "13联", "第6师团（谷寿夫）步兵第13联队", (18, 42), 1, 10, "推定", B + "各联队上岸的先后和地点是推定的。")
jp("j47", "步兵第47联队", "47联", "第6师团（谷寿夫）步兵第47联队", (21, 39), 1, 10, "推定", B + "9日在佘山一带拦截后撤的中国军队。上岸的先后是推定的。")
jp("j41", "步兵第41联队", "41联", "国崎支队（国崎登）步兵第41联队", (20, 40), 1, 9, "推定", "第5师团抽出的支队。5日夜进入金山县境，9日占领松江。上岸的地点是推定的。")
jp("j23", "步兵第23联队", "23联", "第6师团（谷寿夫）步兵第23联队", (19, 42), 2, 10, "推定", B + "各联队上岸的先后和地点是推定的。")
jp("j45", "步兵第45联队", "45联", "第6师团（谷寿夫）步兵第45联队", (18, 42), 3, 10, "推定", B + "后来用汽艇绕到白鹤港。上岸的先后是推定的。")
Q = "从苏州河北岸压过来。位置是推定的。"
jp("j6", "步兵第6联队", "6联", "第3师团 第5旅团 步兵第6联队", (23, 11), 1, 7, "推定", Q)
jp("j68", "步兵第68联队", "68联", "第3师团 第5旅团 步兵第68联队", (22, 9), 1, 7, "推定", Q)
jp("j7", "步兵第7联队", "7联", "第9师团 第6旅团 步兵第7联队", (18, 9), 1, 7, "推定", Q)
jp("j19", "步兵第19联队", "19联", "第9师团 第18旅团 步兵第19联队", (17, 9), 1, 7, "推定", Q)
jp("j36", "步兵第36联队", "36联", "第9师团 第18旅团 步兵第36联队", (20, 9), 1, 8, "推定", Q)
R = "在南翔、嘉定以东和中国军队的左翼对峙。位置是推定的。"
jp("j44", "步兵第44联队", "44联", "第11师团 第22旅团 步兵第44联队", (22, 6), 1, 8, "推定", R)
jp("j12", "步兵第12联队", "12联", "第11师团 第10旅团 步兵第12联队", (22, 4), 1, 8, "推定", R)
jp("j65", "步兵第65联队", "65联", "第13师团 第103旅团 步兵第65联队", (20, 2), 1, 8, "推定", R)
jp("j104", "步兵第104联队", "104联", "第13师团 第103旅团 步兵第104联队", (20, 0), 1, 8, "推定", R)

DAY = [
    (5, "清晨，日军第10军在金山卫、全公亭、漕泾一带海边登陆。中国守军主力已经调走，海边只剩几百人。", "澎湃《金山卫登陆战》；上海党史网《枫泾古镇见证》"),
    (6, "日军到达黄浦江边的米市渡。第67军冒雨急行军，晚上赶到松江。黄琪翔手令：死守松江三天，“违即军法严惩”。", "松江区《铁血云间：松江抗战记忆》"),
    (7, "拂晓，第107师在城南打退日军。下午日军主力到达，南门外激战，第107师伤亡惨重。", "松江区《铁血云间：松江抗战记忆》；网易《松江三日》"),
    (8, "日军三面包围松江，只剩北门能走。当晚，第三战区下令全线撤退。", "腾讯新闻《淞沪会战之金山卫登陆》；知乎《淞沪会战之大撤退》"),
    (9, "苏州河南岸各部开始后撤。命令来得太晚，道路堵塞，飞机轰炸，许多部队失去掌握。第67军军长吴克仁在白鹤港渡河时中弹殉国。", "新浪《“八佰”背后的淞沪会战（十一）》；人民政协网《谷牧随军参加淞沪抗战》"),
    (10, "第51师在青浦阻击日军第6师团，激战整天。左翼各部当晚才开始西撤。", "知乎《淞沪会战逐日战事（三十三）》"),
    (11, "日军一部乘汽艇绕到白鹤港。守在那里的第174旅旅长吴继光当晚阵亡。上海市长发表告市民书，宣告上海沦陷。", "人民政协网《吴继光》；知乎《淞沪会战逐日战事（三十三）》；机核网《生死地》（四）"),
    (12, "日军第6师团先头部队追到安亭附近。上海失守。", "知乎《淞沪会战逐日战事（三十三）》"),
]
SHOW = ["kunshan", "anting", "baihe", "zhaotun", "qingpu", "songjiang", "nanxiang", "jinshanwei"]
TRACK = SHOW + ["jiading", "huangdu", "beixinjing", "qibao", "sijing", "sheshan", "songyin", "zhangyan", "tinglin", "zhujing", "mishidu", "desheng", "minhang", "shihudang"]
exits = [
    {"id": "ks", "name": "昆山", "cells": [[0, 1], [0, 0], [0, 2]], "limit": 3},
    {"id": "tc", "name": "往太仓的公路", "cells": [[10, 0]], "limit": 1},
    {"id": "sz", "name": "往苏州的小路", "cells": [[0, 7]], "limit": 1},
]
for e in exits:
    for c in e["cells"]:
        assert T[c[1]][c[0]] not in "WX", (e["name"], c)
zones = ["".join("C" if 22 <= y <= 31 and 9 <= x <= 23 and T[y][x] not in "WX" else "." for x in range(m["cols"])) for y in range(m["rows"])]
d = {
    "rules": "retreat", "month": 11, "pause": {"after": 99, "days": 0},
    "field": {
        "air": {"sorties": [1, 2, 2], "more": [1, 1, 1], "more_from": 1109, "soft": 1.3, "fort": 1},
        "battery": {"day": 1, "from": 1107, "late": 2, "late_from": 1109, "soft": 1.5, "fort": 2, "reach": 2},
        "camp": {"west": -1, "from_row": 0, "south": 99, "beds": 0, "rest": 1},
        "pause": {"camp": 0, "front": 0, "regroup": 0, "enemy": 0, "leave": []},
        "line": ["qingpu", "kunshan"], "heavy_loss": 2, "raid_cover": 0.5, "town": 1.5,
        "pace": 0.7, "march": 4, "march_free": 3, "grenades": 2.0,
        "withdraw_from": 99, "assault_fill": [0, 0, 0], "exits": exits, "pontoons": [],
        "offensive": {"to": 0, "share": 0, "most": 0, "back_open": 1},
        "column": {"move": 3, "march": 3, "night": 1, "bridge": 2, "bombed": 1.25},
        "mend": {"bridge": 1, "ferry": 2}, "goal": 0.7,
    },
    "units": units, "zones": zones, "objectives": SHOW,
    "owners": {k: "CN" for k in TRACK},
    "days": [{"month": 11, "day": a, "text": b, "weather": "", "source": c} for a, b, c in DAY],
    "ships": [],
    "support": [
        {"side": "JP", "name": "日军飞机", "note": "白天出动，专炸挤在路上和桥上的部队。夜间不出动。"},
        {"side": "JP", "name": "日军山炮、野炮", "note": "11月7日起跟上来。能打日军步兵前面2格以内的目标。"},
    ],
    "forts": [{"cell": c, "hp": 2, "side": "CN", "kind": "barricade", "name": "战壕"} for c in ([18, 11], [19, 12], [21, 12], [17, 5], [10, 24])],
    "mine_spots": [], "enemy_mines": 0, "player_mines": 3,
    "artillery": {"day": 0, "night": 0, "soft": 0, "armor": 0, "fort": 0},
    "naval": {"day": 0, "night": 0, "soft": 0, "armor": 0, "fort": 0, "range": -1},
    "counterattack": [0, 0],
    "victory": {
        "marks": [], "enough": [], "enough_result": "campaign", "at_once": [],
        "at_end": [
            {"if": {"saved": 0.85, "cover": 0.5}, "result": "decisive", "text": "大部队{all}个部队撤出{main}个，掩护部队也保住了{cover}个。"},
            {"if": {"saved": 0.7}, "result": "campaign", "text": "大部队{all}个部队撤出{main}个，主力保住了。掩护部队保住{cover} / {covers}个。"},
            {"if": {"saved": 0.55}, "result": "partial", "text": "大部队{all}个部队撤出{main}个，一半以上走掉了。掩护部队保住{cover} / {covers}个。"},
            {"if": {"saved": 0.35}, "result": "near", "text": "大部队{all}个部队只撤出{main}个，路上损失惨重。掩护部队保住{cover} / {covers}个。"},
            {"if": {}, "result": "defeat", "text": "大部队{all}个部队只撤出{main}个，大部分被围在上海西面。"},
        ],
    },
    "ai": {
        "town": "kunshan", "line": ["qingpu", "anting"], "beach": "jinshanwei", "assault_from": 9999,
        "groups": [
            {"id": "d6", "name": "第6师团", "units": ["j13", "j47", "j23", "j45"], "aims": ["jinshanwei", "zhangyan", "songyin", "mishidu", "songjiang", "qingpu", "baihe", "anting", "kunshan"]},
            {"id": "ku", "name": "国崎支队", "units": ["j41"], "aims": ["tinglin", "desheng", "songjiang", "sijing"]},
            {"id": "d3", "name": "第3师团", "units": ["j6", "j68"], "aims": ["beixinjing", "qibao", "sijing", "qingpu"]},
            {"id": "d9", "name": "第9师团", "units": ["j7", "j19", "j36"], "aims": ["beixinjing", "huangdu", "baihe", "anting"]},
            {"id": "d11", "name": "第11师团", "units": ["j44", "j12"], "aims": ["nanxiang", "huangdu", "anting", "kunshan"]},
            {"id": "d13", "name": "第13师团", "units": ["j65", "j104"], "aims": ["jiading", "anting", "kunshan"]},
        ],
    },
    "variants": [
        {"id": "history", "name": "历史路线", "sub": "11月5日白天开始，共16回合", "hypothesis": False, "first_day": 5, "turns": 16, "shift": 0,
         "offensive": {"from": 99, "guns": 0, "more": 0}, "go": {"S": 9, "N": 12}, "wake": {"d3": 9, "d9": 9, "d11": 12, "d13": 12},
         "order_text": {"S": "撤退命令到了：苏州河南岸各部向昆山撤退", "N": "左翼各部接到撤退命令"},
         "text": "日军在金山卫登陆，直插上海守军背后。你先用很少的兵拖住他们，等9日撤退命令下来，再让大部队经青浦、白鹤港、安亭从昆山撤走。",
         "facts": ["右翼9日白天、左翼10日夜间才能动身", "一格路上只能有一支部队，一座桥每回合最多过2支纵队", "撤出七成就是战役胜利；不管结果如何，上海还是失守了"]},
        {"id": "early", "name": "早三天下令", "sub": "11月5日白天开始，共16回合", "hypothesis": True, "first_day": 5, "turns": 16, "shift": 0,
         "offensive": {"from": 99, "guns": 0, "more": 0}, "go": {"S": 3, "N": 6}, "wake": {"d3": 4, "d9": 4, "d11": 7, "d13": 7},
         "order_text": {"S": "撤退命令到了：苏州河南岸各部向昆山撤退", "N": "左翼各部接到撤退命令"},
         "text": "前线曾建议及早后撤，最高统帅部因为九国公约会议正在开，要求再撑三天。这里假设5日夜就下令。代价是苏州河一线的日军也会提前追过来。",
         "facts": ["右翼6日白天、左翼7日夜间就能动身", "苏州河北岸的日军7日夜起追击，历史上是9日以后", "松江的守军还没有站稳，大部队就要上路"]},
    ],
}
over = json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}
ids = {u["id"] for u in units}
for g in d["ai"]["groups"]:
    assert set(g["units"]) <= ids and set(g["aims"]) <= set(TRACK), g
assert ids - {i for g in d["ai"]["groups"] for i in g["units"]} == {u["id"] for u in units if u["side"] == "CN"}
json.dump(d, open(F + "units.json", "w"), ensure_ascii=False, indent=1)
print("掩护", sum(u["side"] == "CN" and u["kind"] != "column" for u in units), "纵队", sum(u["kind"] == "column" for u in units), "日军", sum(u["side"] == "JP" for u in units))
print([(u["id"], T[u["cell"][1]][u["cell"][0]]) for u in units])
