"""Writes battles/dachang_1937/sihang/sihang.json: the eight turns at the Sihang Warehouse. Run from the project folder.
Strength of the attacks and all numbers are made for the game; the course of events follows the sources named."""
import json

A = "《四行仓库守卫战》，澎湃"
B = "英文维基百科，引中、日、西方三方记录"
C = "《跟随“八百壮士”的脚步》，澎湃"
turns = [
    dict(date="10月27日　白天", night=False, attack=dict(west=15, north=12, gate=0), guns=0, dig=False, armor=False,
         text="守军在前一夜和清晨陆续进入四行仓库。下午1时左右，日军从北站方向搜索过来，遭到猛烈射击。随后日军从西面的交通银行仓库一带进攻，守军放弃外墙，退进大楼。第3连连长石美豪负伤。", source=A + "；" + B),
    dict(date="10月27日　夜间", night=True, attack=dict(west=4, north=5, gate=0), guns=0, dig=False, armor=False,
         text="闸北大火。日军没有大举进攻，双方零星射击。守军用沙袋和仓库里的粮包堵住门窗。", source=B + "。夜间细节是推定的"),
    dict(date="10月28日　白天", night=False, attack=dict(west=18, north=11, gate=0), guns=2, dig=False, armor=False,
         text="上午日军飞机在上空盘旋，因为怕炸到租界，没有投弹。下午3时起，日军用5门炮和交通银行楼顶的机枪猛攻两个小时。水电被切断，守军定量用水。", source=B),
    dict(date="10月28日　夜间", night=True, attack=dict(west=5, north=8, gate=0), guns=0, dig=False, armor=False,
         text="上海商会送来十多车物资，从新垃圾桥运进仓库，10名重伤员送了出去。这一夜，女童军杨惠敏把一面国旗送到守军手中。", source=B + "；" + C),
    dict(date="10月29日　白天", night=False, attack=dict(west=16, north=14, gate=10), guns=2, dig=False, armor=True,
         text="清晨，国旗在楼顶升起，苏州河对岸聚集了大批民众。下午，日军炮击以后从三面进攻，有轻型战车掩护。", source=A + "；" + B, flag=True, picture="sihang"),
    dict(date="10月29日　夜间", night=True, attack=dict(west=8, north=9, gate=4), guns=0, dig=True, armor=False,
         text="日军用挖掘机向仓库挖地道，想从墙脚下炸开缺口。守军在楼里日夜监听、修补。", source=B + "，据营长杨瑞符的回忆"),
    dict(date="10月30日　白天", night=False, attack=dict(west=17, north=13, gate=8), guns=5, dig=False, armor=True,
         text="早上7时起，日军主要用炮轰，没有窗子的西墙被打出许多大洞，守军把弹洞改成射击孔。公共租界当局担心流弹和附近的煤气罐，要求守军撤离。蒋介石同意撤退。", source=A + "；" + B),
    dict(date="10月30日　夜间", night=True, attack=dict(west=15, north=13, gate=5), guns=3, dig=False, armor=False, last=True,
         text="晚上9时，撤退命令用电话传到。谢晋元起初不愿意撤，最后服从命令。午夜，守军分批冲过新垃圾桥，进入公共租界。营长杨瑞符腿部中弹。", source=A + "；" + B),
]
d = dict(
    id="sihang", place="四行仓库",
    title="四行仓库守卫战", sub="1937年10月27日至31日凌晨",
    intro="历史上，大场失守以后，中国军队撤过苏州河。第88师第524团第1营四百多人，由团附谢晋元、营长杨瑞符率领，留在苏州河北岸的四行仓库，对外称八百人。河对岸和东面都是公共租界，日军不敢用重炮乱轰，也不敢投弹。\n\n守8个回合，到30日夜奉命撤出。这一段按历史经过来打，和你上一场的结果无关，也不影响那一场的胜负。",
    card=dict(date="10月27日至31日凌晨", text="第88师第524团第1营四百多人，留守苏州河北岸的一栋大楼，对岸就是公共租界。你安排四个连守哪一面，守到奉命撤退。",
              facts=["短关卡，约十分钟，8回合", "只有一栋楼，不用六角格地图", "按目标得一到三颗星；和大场那一场的胜负互不影响"]),
    how="先点一个连，再点楼上的一个位置。\n西墙、北面、大门：挡住那一面的进攻。\n楼顶：机枪能照应三面，机枪连放在这里最有用。\n楼里：不参加战斗，把破得最厉害的一面墙修好2点，还能听出日军挖地道。\n哪一面没有人守，或者人太少，日军就会冲到墙下。一共冲破3次，仓库就守不住了。",
    withdraw="今夜撤退。放在楼里的连先过桥，其余的连断后，最后撤。\n过桥的部队会挨打。楼顶和西墙的人越多，过桥的损失越小。",
    units=[
        dict(id="k1", name="第1连", note="连长的名字有“陶杏村”“陶杏春”两种写法。"), dict(id="k2", name="第2连", note="连长邓英。"),
        dict(id="k3", name="第3连", note="连长石美豪，27日负伤，由唐棣接替。"), dict(id="mg", name="机枪连", note="连长雷雄。有几挺马克沁重机枪，其中2挺架在楼顶防空。"),
    ],
    strength=10, wall=10, breaches=3, turns=turns,
    ends=dict(
        held="守了四个昼夜，奉命撤进公共租界。", lost="日军冲进了仓库。历史上守军一直守到奉命撤退。",
        history="守军人数有452人、410到420人几种说法，对外称八百人。伤亡有三种说法：阵亡14人、伤23人；阵亡10人、伤37人；阵亡35人、伤54人。日军的损失，中方和日方的记录相差很大，这里不统计。\n\n守军过桥以后，租界当局收走了武器，把他们关在胶州路的营地里，不让归队。1941年4月24日，谢晋元在营地里被叛变的士兵刺杀。",
        source=A + "；" + B + "；" + C,
        sources=[["《四行仓库守卫战：不到五天却树立了抗战旗帜》，澎湃", "https://www.thepaper.cn/newsDetail_forward_1769654"],
                 ["英文维基百科，Defense of Sihang Warehouse", "https://en.wikipedia.org/wiki/Defense_of_Sihang_Warehouse"],
                 ["《跟随“八百壮士”的脚步，追溯当年的热血沸腾（二）》，澎湃", "https://m.thepaper.cn/baijiahao_25081541"]]),
    # 1 to 3 stars in the list of short levels 【玩法】
    goals=[
        dict(k="held", text="守到奉命撤退"),
        dict(k="men", n=28, text="撤进租界时，还剩兵力28点以上"),
        dict(k="breaches", n=0, text="守到撤退，日军一次也没冲破"),
    ],
    hero="xie_jinyuan",
    count_enemy=False,       # the sources disagree too much about the enemy's losses (see ends.history)
    guns_say="有炮，正对着西墙。西墙上的人会多挨打。", guns_line="日军炮击西墙",
    # where things are on the picture (tools/sihang/paint.py), in its pixels at 1920 x 1080
    scene=dict(
        ground="res://battles/dachang_1937/sihang/ground.webp", zoom=1.3, corner=[60, 249], piece=0.62,
        zones=dict(west=[632, 520, 120, 176], north=[760, 444, 268, 112], roof=[764, 574, 124, 122], inside=[900, 574, 130, 122], gate=[690, 800, 340, 48]),
        spots=dict(west=[[676, 600], [676, 684], [722, 642], [722, 560]], north=[[812, 524], [900, 524], [984, 524], [856, 548]],
                   roof=[[826, 636], [800, 688], [856, 688], [826, 664]], inside=[[964, 636], [936, 688], [996, 688], [964, 664]],
                   gate=[[760, 842], [860, 842], [960, 842], [710, 842]]),
        foes=dict(west=[[440, 560], [440, 660], [350, 610]], north=[[690, 396], [840, 396], [980, 396]], gate=[[520, 838], [420, 838], [1112, 470, -1]]),
        face_left=["west", "gate"], no_cars=["west"],
        breach=dict(west=[-64, 0], north=[0, -44], gate=[-120, -10]),
        tags=dict(west=[616, 594, "right"], north=[894, 408, "center"], roof=[826, 702, "center"], inside=[965, 702, "center"], gate=[860, 856, "center"]),
        support_tag="照应三面", inside_tag="修墙",
        guns=dict(hit=[622, 520, 32, 170], number=[680, 560]),
        flag=[932, 494], dig=[600, 620],
        cross=dict(door=[830, 840], path=[[1106, 846], [1112, 1046]], fire=[1010, 392]),
        labels=[["交通银行仓库", 320, 484, 24], ["闸北（已被日军占领）", 545, 290, 26], ["公共租界", 1196, 640, 24], ["公共租界", 420, 1046, 24],
                ["苏州河", 620, 940, 28, "water"], ["新垃圾桥", 1196, 940, 20], ["西藏路", 1112, 720, 20], ["光复路", 330, 834, 20]],
        ambience=dict(day=dict(water=0.6, wind=0.6, guns=0.9), night=dict(water=0.6, wind=0.3, insects=0.5, guns=0.7)),
    ),
)
json.dump(d, open("battles/dachang_1937/sihang/sihang.json", "w"), ensure_ascii=False, indent=1)
