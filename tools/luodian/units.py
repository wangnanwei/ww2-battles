"""Writes battles/luodian_1937/units.json. Run from the project folder: python3 tools/luodian/units.py
Everything about troops, dates and conditions of victory stands here; the sources are in docs/淞沪会战_第二版.md."""
import json

F = "battles/luodian_1937/"
m = json.load(open(F + "map.json"))
# two villages of the line behind the town, named on the map of 1932
new = [
    {"id": "nanzhuzhai", "name": "南朱宅", "kind": "村庄", "level": 1, "pos": [4270.0, 7000.0], "cell": [13, 25], "tag": "史实",
     "note": "罗店以南约2.5公里。老地图上有这个村子；把它当作防线要点是推定的。"},
    {"id": "xiqianzhai", "name": "西钱宅", "kind": "村庄", "level": 1, "pos": [5440.0, 7060.0], "cell": [16, 25], "tag": "史实",
     "note": "沪太公路东侧，罗店以南约2.5公里。老地图上有这个村子；把它当作防线要点是推定的。"},
]
for p in new:
    m["places"] = [q for q in m["places"] if q["id"] != p["id"]]
at = next(i for i, p in enumerate(m["places"]) if p["level"] == 2)
m["places"][at:at] = new
raw = open(F + "map.json").read()
T = m["terrain"]


def key(c):
    return T[c[1]][c[0]]


units = []


def cn(id, name, full, cell, turn, tag, note, **more):
    units.append(dict(id=id, side="CN", name=name, full=full, kind="infantry", strength=more.pop("strength", 10), cell=cell, turn=turn, tag=tag, note=note, **more))


def jp(id, name, full, cell, turn, tag, note):
    units.append(dict(id=id, side="JP", name=name, full=full, kind="infantry", strength=10, cell=cell, turn=turn, tag=tag, note=note, short=name.replace("大队", "")))


cn("c0", "罗店守军", "罗店镇上的少量守军", [13, 20], 1, "待核实", "登陆时镇上守军很少，一说一个连，一说是保安队。番号没有查到。", strength=3, zone="G")
cn("c62", "62团", "第11师31旅 第62团", [15, 24], 1, "推定", "8月23日赶到罗店外围并参加反击。番号有来源；开局位置是推定的。")
cn("c66", "66团", "第11师33旅 第66团", [15, 25], 2, "推定", "团长胡琏。亲历者回忆说8月23日下午攻进罗店，另有说法是当天傍晚由第62团反击。到达时间是推定的。")
cn("c61", "61团", "第11师31旅 第61团", [16, 28], 2, "推定", "第11师四个团都在罗店到新镇一带作战。到达时间是推定的。")
cn("c65", "65团", "第11师33旅 第65团", [16, 28], 3, "推定", "团长朱鼎卿。8月25日前后在月浦、罗店一带。到达时间是推定的。")
cn("c401", "401团", "第67师201旅 第401团", [0, 24], 4, "推定", "旅长蔡炳炎。8月24日夜接防罗店，见于一处网络文章，还没有核对到战史。")
cn("c402", "402团", "第67师201旅 第402团", [0, 24], 4, "推定", "团长李维藩，8月25日在镇北作战时阵亡。到达时间是推定的。")
cn("c584", "584团", "第98师292旅 第584团", [24, 28], 12, "史实", "8月28日夜和第587团从东南面反攻罗店。")
cn("c587", "587团", "第98师 第587团", [25, 28], 12, "史实", "8月28日夜和第584团从东南面反攻罗店。")
cn("c79", "79团", "第14师40旅 第79团", [0, 24], 13, "推定", "团长阙汉骞。8月28日下午从常熟奉命出发；29日到达是推定的。")
cn("c83", "83团", "第14师42旅 第83团", [0, 24], 13, "推定", "团长高魁元。8月28日下午从常熟奉命出发；29日到达是推定的。")
cn("c302", "302团", "第51师151旅 第302团", [0, 24], 15, "推定", "第51师参加罗店作战的是301、302、306三个团。游戏用两个团代表。")
cn("c306", "306团", "第51师153旅 第306团", [0, 23], 15, "推定", "团长邱维达。第51师参加罗店作战的是301、302、306三个团。游戏用两个团代表。")
cn("c172", "58师甲团", "第58师172旅 一个团", [0, 20], 16, "待核实", "第58师在罗店西北作战，9月3日至5日曾越过罗店到浏河的公路。团的番号没有查到。")
cn("c174", "58师乙团", "第58师174旅 一个团", [0, 21], 16, "待核实", "旅长吴继光，11月阵亡。团的番号没有查到。")

land = "联队登陆的日期和地点有来源；各大队的先后是推定的。"
jp("j432", "43联2大队", "第11师团 步兵第43联队 第2大队", [14, 17], 1, "推定", "亲历者回忆说，8月23日占领罗店的就是这个大队。" + land)
jp("j431", "43联1大队", "第11师团 步兵第43联队 第1大队", [15, 12], 1, "推定", "8月23日在川沙镇一带登陆。" + land)
jp("j441", "44联1大队", "第11师团 步兵第44联队 第1大队", [17, 6], 1, "推定", "8月23日在川沙镇一带登陆。" + land)
jp("j433", "43联3大队", "第11师团 步兵第43联队 第3大队", [18, 2], 2, "推定", land)
jp("j442", "44联2大队", "第11师团 步兵第44联队 第2大队", [19, 3], 2, "推定", land)
jp("j443", "44联3大队", "第11师团 步兵第44联队 第3大队", [18, 2], 3, "推定", land)
jp("j221", "22联1大队", "第11师团 步兵第22联队 第1大队", [19, 3], 3, "推定", "第22联队8月24日至25日在川沙镇一带登陆。" + land)
jp("j222", "22联2大队", "第11师团 步兵第22联队 第2大队", [18, 2], 4, "推定", "第22联队8月24日至25日在川沙镇一带登陆。" + land)
jp("j223", "22联3大队", "第11师团 步兵第22联队 第3大队", [19, 3], 5, "推定", "第22联队8月24日至25日在川沙镇一带登陆。" + land)

MUSEUM = "上海淞沪抗战纪念馆（潘德龙）"
JFILES = "江紫辰，据日军档案"
GERMAN = "德国军事顾问报告（滕昕云译介）"
BOOK18 = "《第十八军抗战风云》"
days = [
    (8, 23, "日军第11师团在川沙镇一带登陆，直扑罗店。镇上守军很少，很快失守。傍晚第11师反击，夺回后又失，团长韩应斌阵亡。", MUSEUM),
    (8, 24, "第11师夺回罗店，双方开始拉锯。日军第22联队从这一天起在川沙镇一带上岸。", MUSEUM + "；日本《爱媛县史》"),
    (8, 25, "第67师第201旅在镇北和日军激战。旅长蔡炳炎、第402团团长李维藩阵亡。", MUSEUM + "；" + BOOK18),
    (8, 26, "双方在镇外的村子里对峙。这一天镇上的详细经过，还没有查到可靠资料。", "待核实"),
    (8, 27, "日军飞机和两艘驱逐舰轰击罗店一带。第18军决定从外围进攻。", JFILES + "；" + MUSEUM),
    (8, 28, "早晨起，日军猛烈轰炸和炮击，第43、第44联队进攻。中午12时罗店失守，巷战持续到夜里。当夜第98师从东南面反攻。", JFILES + "；" + MUSEUM),
    (8, 29, "第14师从常熟赶来，向罗店反攻，伤亡很大，没有夺回镇子。", BOOK18),
    (9, 2, "中国军队准备再次围攻。第51、58师已经调到罗店一带。", GERMAN),
    (9, 3, "入夜以后，第14、11师各一半兵力，加上第51、58师，从西面和南面合围罗店。", GERMAN),
    (9, 4, "陈诚下达手令：攻下罗店后，在四周小村布防，镇内不留一兵一卒，以避轰炸。", MUSEUM),
    (9, 5, "第58师越过罗店到浏河的公路，离第14师先头只差约2公里，没有合拢。这是最后一次大规模夺镇。", GERMAN),
]

LINE = ["shixianggong", "nanzhuzhai", "xiqianzhai"]
zones = []
for y in range(m["rows"]):
    row = ""
    for x in range(m["cols"]):
        town = (x, y) in [(12, 20), (13, 20), (13, 21), (12, 21), (12, 19), (13, 19), (14, 20)]
        row += "G" if town else "C" if y >= 23 and x <= 24 else "."
    zones.append(row)

d = {
    "rules": "field",
    "month": 8,
    "pause": {"after": 14, "days": 3},
    "field": {
        "air": {"sorties": [2, 2, 2], "more": [0, 0, 1], "more_from": 827, "soft": 1.75, "fort": 1},
        "battery": {"day": 1, "from": 828, "soft": 2, "fort": 2},
        "camp": {"west": 1, "from_row": 12, "south": 28, "beds": 3, "rest": 2},
        "pause": {"camp": 3, "front": 1, "regroup": 3, "leave": ["j431", "j433"]},
        "line": LINE,
        "heavy_loss": 0.75,
        "wiped_loss": 0.85,
        "raid_cover": 0.5,
        "town": 2.25,
    },
    "units": units,
    "zones": zones,
    "objectives": ["luodian"] + LINE,
    "owners": {"luodian": "CN", **{k: "CN" for k in LINE}},
    "days": [{"month": a, "day": b, "text": c, "weather": "", "source": s} for a, b, c, s in days],
    "ships": [],
    "support": [
        {"side": "JP", "name": "日军飞机", "note": "每个白天出动2次（困难从8月27日起3次），全图都能打。夜间不出动。"},
        {"side": "JP", "name": "江上的军舰", "note": "能打到离长江8格以内，白天2次，夜间1次且伤害减半。打不到罗店。"},
        {"side": "JP", "name": "山炮兵第11联队", "note": "8月28日起，每个白天1次，只能打日军步兵旁边的目标。"},
    ],
    "forts": [], "mine_spots": [], "enemy_mines": 0, "player_mines": 4,
    "artillery": {"day": 0, "night": 0, "soft": 0, "armor": 0, "fort": 0},
    "naval": {"day": 2, "night": 1, "soft": 2, "armor": 2, "fort": 1, "range": 8},
    "counterattack": [0, 0],
    "victory": {
        "marks": [
            {"id": "cut", "cut": 1, "turns": 2, "news": "连续2回合切断了日军的后路。最后罗店在手里，就是决定性胜利"},
            {"id": "held12", "count": "luodian", "turns": 12, "news": "累计坚守罗店满12回合。最后罗店在手里，就是战役胜利"},
            {"id": "held5", "count": "luodian", "turns": 5, "news": "累计坚守罗店满5回合"},
            {"id": "line_lost", "enemy_hold": LINE, "n": 2, "turns": 2, "news": ""},
        ],
        "enough": [], "enough_result": "campaign",
        "at_once": [{"if": {"mark": "line_lost"}, "result": "defeat", "text": "日军占领了镇外防线的两处要点，防线被突破。"}],
        "at_end": [
            {"if": {"held": ["luodian"], "mark": "cut"}, "result": "decisive", "text": "守住了罗店，并且切断过日军通往江滩的后路。"},
            {"if": {"held": ["luodian"], "mark": "held12"}, "result": "campaign", "text": "罗店在手里，累计坚守了{held}回合。"},
            {"if": {"held": ["luodian"]}, "result": "partial", "text": "罗店在手里，但累计只坚守了{held}回合，不到12回合。"},
            {"if": {"mark": "held12"}, "result": "partial", "text": "罗店最后失守，但累计坚守了{held}回合。"},
            {"if": {"mark": "held5", "some": {"n": 2, "of": LINE}}, "result": "near", "text": "罗店失守，但拖住了日军：累计坚守{held}回合，镇外防线还在。"},
            {"if": {"mark": "held5"}, "result": "defeat", "text": "罗店失守，镇外防线只剩{line}处，已经守不住。"},
            {"if": {}, "result": "defeat", "text": "罗店失守，累计只坚守了{held}回合，没有拖住日军。"},
        ],
    },
    "ai": {"town": "luodian", "line": LINE, "beach": "chuanshazhen"},
    "variants": [
        {"id": "history", "name": "历史路线", "sub": "8月23日白天开始，共22回合", "hypothesis": False, "first_day": 23, "turns": 22, "shift": 0,
         "text": "日军已经上岸，先头部队逼近罗店，镇上几乎没有守军。援军会按历史上的日期陆续赶到。",
         "facts": ["开局只有镇上的少量守军和刚赶到的第62团", "第11师当夜和次日到齐，第67师、第98师、第14师随后到达", "罗店最后在手里，累计守满12回合，就是战役胜利；失守了，但守过5回合、镇外防线还在，是接近历史"]},
        {"id": "early", "name": "提前设防", "sub": "8月23日白天开始，共22回合", "hypothesis": True, "first_day": 23, "turns": 22, "shift": 0,
         "text": "历史上日军登陆时，罗店几乎没有设防。这里假设第11师有一个团提前进驻，并且挖好了战壕。",
         "facts": ["开局时第61团已经在罗店，镇外有3处战壕", "第14师晚到2个回合", "其余部队和日军的日期不变，胜负条件相同"],
         "place": {"c61": [13, 20], "c0": [13, 21]}, "trenches": [[13, 18], [14, 20], [15, 19]], "late": {"c79": 15, "c83": 15}},
    ],
}
for u in units:
    print(u["id"], u["cell"], key(u["cell"]), "回合", u["turn"])
for c in d["variants"][1]["trenches"]:
    print("战壕", c, key(c))
json.dump(d, open(F + "units.json", "w"), ensure_ascii=False, indent=1)
json.dump(m, open(F + "map.json", "w"), ensure_ascii=False, indent=1)
