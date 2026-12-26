"""Writes battles/baoshan_1937/baoshan.json: the short level at the county town of Baoshan, 1 to 7 September 1937.
Run from the project folder: python3 tools/baoshan/words.py
The strength of the attacks and all numbers are made for the game 【玩法】; the course of events follows the sources named.
The rules are WarehouseState's (scripts/core/warehouse_state.gd); the scene is tools/baoshan/paint.py's picture."""
import json

A = "人民政协网《姚子青率部坚守宝山城》，2024年"
B = "新华网《英勇悍将——姚子青》，2018年"
C = "人民日报《“八一三”淞沪会战：以血荐轩辕》，澎湃转载，2018年"
D = "英文维基百科“淞沪会战”条目"
turns = [
    dict(date="9月1日　白天", night=False, attack=dict(east=0, north=0, west=9, south=6), guns=0, air=0, armor=False,
         text="第98师第583团第3营奉命守宝山县城。城墙是土墙，护城河很浅，挡不住战车。派来增援的第1营在路上被日军飞机炸散，没能按时赶到，营长姚子青决定只用本营守城，一面赶修工事。这一天日军先头部队开始进攻县城，被打退。",
         source=A),
    dict(date="9月2日　白天", night=False, attack=dict(east=0, north=5, west=13, south=0), guns=0, air=2, armor=True,
         text="日军飞机轰炸、扫射城上的阵地。随后日军步兵跟着战车进攻西门，守军出击，把他们打了回去。",
         source=A),
    dict(date="9月3日　白天", night=False, attack=dict(east=9, north=7, west=5, south=12), guns=0, air=0, armor=False,
         text="日军约两千人分东、南、北三路进攻。守军在金家巷设伏，打死打伤日军二百多人，另外两路随即停止进攻。新华网的文章说，这一天日军主攻西门外街和西南城墙，想切断宝山和后方的联系。",
         source=A + "；" + B),
    dict(date="9月4日　白天", night=False, attack=dict(east=13, north=5, west=0, south=8), guns=5, air=0, armor=False,
         text="吴淞口外约30艘日舰炮击县城，炮击以后步兵冲锋，被守军打退。",
         source=A),
    dict(date="9月4日　夜间", night=True, attack=dict(east=0, north=5, west=4, south=0), guns=0, air=0, armor=False,
         text="夜里，姚子青掩埋了阵亡的官兵，给上级发电报：“抱誓与敌皆亡之旨，固守城垣，一息尚存，奋斗到底。”",
         source=A),
    dict(date="9月5日　白天", night=False, attack=dict(east=10, north=7, west=10, south=9), guns=3, air=2, armor=True,
         text="日军又有两千多人登陆，占了县城周围的中国阵地，宝山和主力部队的联系被切断。日军发射硫磺弹，城里起火，步兵跟着战车一次次冲锋。",
         source=A + "；" + B),
    dict(date="9月6日　白天", night=False, attack=dict(east=10, north=7, west=7, south=10), guns=3, air=1, armor=True,
         text="5日、6日两天，日军冲锋十多次，守军打死打伤日军六百多人，自己也伤亡惨重。夜里，姚子青派第9连的魏建臣等士兵冲出城去求援。",
         source=A + "；" + B),
    dict(date="9月7日　拂晓", night=False, attack=dict(east=14, north=5, west=6, south=12), guns=6, air=0, armor=True, last=True,
         text="天还没亮，日舰的炮火轰塌了城墙，日军步兵跟着战车冲进城。上午10时左右，东南角的城墙又被轰开一个缺口。",
         source=A + "；" + B),
]
d = dict(
    id="baoshan", place="宝山县城", title="宝山守城", sub="1937年9月1日至7日",
    intro="9月初，日军已在吴淞、川沙口登陆。宝山县城在长江口，挡在吴淞和罗店的日军之间。第98师第583团第3营约六百人，由营长姚子青率领，奉命死守。日军有军舰、飞机和战车，城墙只是土墙。\n\n历史上，县城在9月7日（一说6日）失守，全营几乎全部殉国。这一关没有“打赢”：看你能守多久，让日军付出多大的代价。",
    card=dict(date="9月1日至7日", text="第98师第583团第3营约六百人，守长江口边的宝山县城。日军从海上、空中和陆上进攻。你安排三个连和迫击炮排守哪一面，守得越久越好。",
              facts=["短关卡，约十分钟，8回合", "只有一座县城，不用六角格地图", "按目标得一到三颗星，记下最好的成绩"]),
    how="先点一个连，再点城上的一个位置。\n东、北、西、南四面城墙：挡住那一面的进攻。\n城里：迫击炮放在这里能照应四面；在城里的人还会把破得最厉害的一面城墙修好2点。\n哪一面没有人守，或者人太少，日军就会冲进城。一共冲进3次，县城就失守了。\n江上的军舰专打东城墙；飞机的炸弹哪里都会落。",
    last_note="这是最后一回合，日舰会集中轰东城墙。挡住这一轮总攻、城不破，就算守到了最后。",
    units=[
        dict(id="k7", name="第7连", note="第3营下面的步兵连。连的番号是按当时一个团九个连的编法推定的。"),
        dict(id="k8", name="第8连", note="第3营下面的步兵连。连的番号是推定的。"),
        dict(id="k9", name="第9连", note="第9连的士兵魏建臣在城破前夜奉命冲出城去求援，见人民政协网的文章。"),
        dict(id="pao", name="迫击炮排", note="全营只有3门迫击炮、20挺轻机枪和几百支旧步枪（人民政协网）。“排”的叫法和兵力是游戏里的设定。"),
    ],
    strength=10, wall=10, breaches=3, lose_at=8, end="stand", guns_on="east", support="inside", support_fire={"pao": 0.4, "*": 0.2}, count_enemy=True,
    sides=["east", "north", "west", "south"], posts=["east", "north", "west", "south", "inside"],
    names=dict(east="东城墙", north="北城墙", west="西城墙", south="南城墙", inside="城里"),
    start=dict(k7="west", k8="south", k9="east", pao="inside"),
    guns_say="江上的日舰正对着东城墙。东城墙上的人会多挨打。", guns_line="日舰炮击东城墙",
    turns=turns,
    goals=[
        dict(k="turns", n=4, text="守过9月4日的舰炮"),
        dict(k="enemy", n=60, text="让日军损失60点以上"),
        dict(k="held", text="挡住9月7日拂晓的总攻，城没有破"),
    ],
    hero="yao_ziqing", photo="baoshan", where="城上",
    ends=dict(
        held_title="坚守到最后", lost_title="县城失守",
        held="你挡住了9月7日拂晓的总攻，县城还在你手里。历史上没有做到。",
        lost="日军冲进了县城。",
        history="9月7日拂晓，日舰轰塌城墙，日军跟着战车冲进城；上午东南角又被轰开。全营大部已经伤亡，电台也被打坏。姚子青带着剩下的二十来人在东门一带巷战，腹部中弹片牺牲，年29岁。新华网的文章说，只有先前负伤送到后方的副营长李义模和两三名士兵活了下来。\n\n9月10日，国民党中央执行委员会和监察委员会发电褒扬，说全营“与孤城并命”。1938年3月12日，毛泽东在延安的纪念大会上也称赞了姚子青等烈士。\n\n日军的损失只有中方的数字：9月3日二百多人，5日、6日六百多人。游戏里的“日军损失”是兵力点数，不是人数。\n\n说法不同的地方：城破的日子，人民政协网和新华网写9月7日，英文维基百科写9月6日，游戏用7日。人民日报的文章把姚子青写成第1营营长，其余资料都说是第3营，游戏用第3营。",
        source="；".join([A, B, C, D]),
        sources=[[A, "https://www.rmzxw.com.cn/c/2024-12-17/3648683.shtml"], [B, "https://www.xinhuanet.com/politics/2018-10/27/c_1123621753.htm"],
                 [C, "https://www.thepaper.cn/newsDetail_forward_2586133"], [D, "https://en.wikipedia.org/wiki/Battle_of_Shanghai"]]),
    scene=dict(
        ground="res://battles/baoshan_1937/ground.webp", zoom=1.0, corner=[0, 0], piece=0.78,
        zones=dict(east=[868, 360, 96, 360], west=[356, 360, 96, 360], north=[494, 226, 340, 92], south=[494, 762, 340, 92], inside=[540, 450, 250, 190]),
        spots=dict(east=[[914, 430], [914, 540], [914, 650], [940, 485]], west=[[404, 430], [404, 540], [404, 650], [380, 485]],
                   north=[[550, 296], [664, 296], [778, 296], [606, 312]], south=[[550, 834], [664, 834], [778, 834], [606, 850]],
                   inside=[[600, 560], [735, 560], [668, 625], [668, 500]]),
        foes=dict(east=[[1010, 440, -1], [1030, 610, -1], [1000, 760, -1]], west=[[230, 470], [240, 640], [120, 560]],
                  north=[[540, 120], [680, 110], [820, 130]], south=[[540, 980], [690, 990], [830, 975]]),
        face_left=["west"], no_cars=["east"],
        breach=dict(east=[50, 0], west=[-50, 0], north=[0, -50], south=[0, 52]),
        tags=dict(east=[990, 300, "left"], west=[330, 300, "right"], north=[664, 168, "center"], south=[664, 902, "center"], inside=[664, 660, "center"]),
        support_tag="迫击炮照应四面", inside_tag="修城墙",
        guns=dict(hit=[940, 300, 60, 480], number=[960, 400]),
        ships=[[1290, 300], [1400, 520], [1270, 800], [1450, 160], [1460, 900]],
        labels=[["宝山县城", 664, 410, 28], ["长江口", 1330, 690, 30, "water"], ["西门外街", 170, 600, 20], ["往月浦、罗店", 110, 520, 20],
                ["往吴淞", 640, 1050, 22]],
        ambience=dict(day=dict(water=0.7, wind=0.6, guns=0.9), night=dict(water=0.7, wind=0.3, insects=0.6, guns=0.5)),
    ),
)
json.dump(d, open("battles/baoshan_1937/baoshan.json", "w"), ensure_ascii=False, indent=1)
