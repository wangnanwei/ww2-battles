# 素材来源和授权

| 素材 | 来源 | 授权 |
|---|---|---|
| `battles/shanghai_1937/map/`（战场画面） | 照《大上海新地图》（1937年，1:20000，斯坦福大学收藏）重新绘制，由 `tools/map/` 里的代码生成 | 底图为公有领域；画面为本项目自制 |
| `docs/资料/shanghai_1937_game_area.jpg` | 同上，<https://purl.stanford.edu/cb341wy2516> | 公有领域 |
| `battles/luodian_1937/map/`（战场画面） | 照下面这份1932年航测图重新绘制，由 `tools/map_luodian/` 里的代码生成 | 底图为公有领域；画面为本项目自制 |
| `docs/资料/luodian_1932_base.jpg` | 日军1:25000航测图《上海近傍》羅店鎮、劉家行、婁塘鎮、嘉定城四幅（1932年，斯坦福大学图书馆），由 `tools/map_luodian/` 拼接。<https://purl.stanford.edu/pr128bg8106>、<https://purl.stanford.edu/fx645sg0520>、<https://purl.stanford.edu/vr953yy0146>、<https://purl.stanford.edu/vk928tb9377> | 公有领域 |
| `battles/dachang_1937/map/`（战场地图）、`docs/资料/dachang_1932_1937_base.jpg` | 日军1:25000航测图《上海近傍》劉家行、大場鎮、法華鎮、江灣、寶山五幅（1932年）和《大上海新地圖》（1937年），斯坦福大学图书馆，由 `tools/map_dachang/` 拼接、重画。<https://purl.stanford.edu/fx645sg0520>、<https://purl.stanford.edu/dh816hm9504>、<https://purl.stanford.edu/cb341wy2516> | 公有领域 |
| `battles/hangzhouwan_1937/map/`（战场地图）、`docs/资料/hangzhouwan_1950s_base.jpg` | 美国陆军制图局 L500 系列 1:250000 地图，NH 51-1（上海西）、NH 51-5（杭州）两幅，1950年代；得克萨斯大学图书馆扫描，<https://maps.lib.utexas.edu/maps/ams/china/>。由 `tools/map_hangzhouwan/` 拼接、重画 | 美国政府制作的地图。图书馆说明馆内扫描的地图大多属于公有领域，可以自由使用（<https://guides.lib.utexas.edu/maps/faq>），请注明 University of Texas Libraries |
| `battles/hangzhouwan_1937/region.json`、`battles/dachang_1937/region.json`、`battles/luodian_1937/region.json` | 同第一场的海岸线（Natural Earth），换算到各场地图 | 公有领域 |
| `battles/theatre/`（战区全图） | 上面两行的老地图，加上寶山、南翔两幅（同一套，斯坦福大学图书馆，<https://purl.stanford.edu/dh816hm9504>），苏州河以南和昆山一带用上面的美国陆军制图局地图。由 `tools/map_theatre/` 重画 | 底图为公有领域；画面为本项目自制 |
| `battles/theatre/outer.webp`（战区全图东边到海、浦东） | 海岸线：Natural Earth 1:10m（公有领域），换算方法同上面的 region.json；纸面颜色取自本项目已画好的战区全图；由 `tools/map_theatre/outer.py` 生成 | 本项目自制 |
| `battles/dachang_1937/sihang/ground.webp`（四行仓库） | 本项目自己画，由 `tools/sihang/paint.py` 生成；房屋是示意 | 本项目自制 |
| `battles/baoshan_1937/ground.webp`（宝山县城） | 本项目自己画，由 `tools/baoshan/paint.py` 生成；城门、街巷、房屋的位置是示意 | 本项目自制 |
| `assets/font_full.otf`、`assets/font.otf` | Noto Serif CJK SC Bold（思源宋体），只保留常用字，<https://github.com/notofonts/noto-cjk> | SIL Open Font License 1.1，可以商用 |
| `assets/music/`（背景音乐） | 本项目自己作曲，由 `tools/make_music.py` 生成；乐器音色来自 FluidR3 GM（Frank Wen） | 乐曲为本项目自制；音色库为 MIT 授权，可以商用 |
| `battles/shanghai_1937/region.json`（开场动画的海岸线） | Natural Earth 1:10m，<https://www.naturalearthdata.com/>；黄浦江上游手工简化 | 公有领域 |
| `assets/units/gx_*`、`sc_*`、`*_march`（桂军、川军、行军的兵） | 本项目自己画，由 `tools/make_units.py` 生成 | 本项目自制 |
| `assets/units/*_ready`、`_crouch`、`_prone`、`_mg`、`_advance*`、`_officer`、`_throw`、`_walk*`（各军的端枪、趴着、机枪手、冲锋、军官、扔手榴弹、迈步的兵）和 `men.json`（枪口位置） | 本项目自己画，由 `tools/make_units.py men` 生成 | 本项目自制 |
| `assets/units/faces_cn.png`、`faces_gx.png`、`faces_sc.png`、`faces_jp.png`（各军的兵喊、受伤包扎、疲惫三种脸，叠在兵的画上）和 `men.json` 里的 `face`；所有兵的画重画了脸（紧绷） | 本项目自己画，由 `tools/make_units.py faces` 生成 | 本项目自制 |
| `assets/units/de_*`、`cn_*`、`cnc_*`、`db_*`、`xiang_*`、`yue_*`、`gx_*`、`sc_*`、`scd_*`、`bao_*`、`jp_*`、`jpn_*`（每一军自己的一套兵：德械、中央军和戴布帽的中央军、东北军、湘军、粤军、桂军、川军和背大刀的川军、保安队、日本陆军、海军陆战队；新姿势 `_hmg` 重机枪、`_mortar` 掷弹筒），`faces_<军>.png` 和 `men.json`；2026-12-26 全部重画 | 本项目自己画，由 `tools/make_units.py faces` 生成（只重画几军：`KITS=de,cn python3 tools/make_units.py faces`） | 本项目自制 |
| `assets/pictures/`（关键日子的剪影插图） | 本项目自己画，由 `tools/make_pictures.py` 生成 | 本项目自制 |
| `assets/photos/`（1937年的老照片，**仓库里没有**，由用户按 `docs/老照片下载.md` 自己下载） | 维基共享资源上的十张淞沪会战照片，每张的文件页、原始文件地址、存成的文件名写在 `battles/photos.json` 和 `docs/老照片下载.md`。作者多为不详 | 预期为公有领域：1937年在中国发表的照片，中国的摄影作品保护期是发表后50年，1987年底已过期；1937年在日本发表的照片，按日本旧著作权法，1957年以前发表的照片已过保护期；两者在1996年美国恢复外国作品版权时已是当地的公有领域，所以在美国也是公有领域。**2026-12-26 开发用的电脑打不开维基共享资源，没能亲自核对文件页上的授权标记**（`photos.json` 里 `checked: false`）；下载前要在文件页的 Licensing 一栏看到 public domain。哪张照片要放进仓库，先核对，再在这里逐张写明作者、日期、来源网址、授权和理由 |
| `assets/portraits/`、`assets/portraits/badge/`（将领的头像和地图上的小圆头像，画面上标“示意像”） | 本项目用代码画，由 `tools/make_portraits.py` 生成（cairosvg、numpy、OpenCV、Pillow），每人的五官按名字换着画，不照任何照片，不是本人相貌；“示意像”三个字用的是上面的思源宋体 | 本项目自制 |
| 将领照片（`assets/photos/<将领id>.jpg`，**仓库里没有**，由用户按 `docs/老照片下载.md` 的“将领照片”一节自己核对、下载） | 维基共享资源上的文件页或分类页，写在 `battles/portraits.json` 的 `photo` | 预期为公有领域（民国时期在中国拍摄、发表的照片，保护期是发表后50年）；开发用的电脑打不开维基共享资源，**没有亲自核对**（`checked: false`）；下载前要在文件页上看到 public domain。哪张要放进仓库，先在这里逐张写明作者、日期、来源网址、授权和理由 |
| `assets/memorial/`（将领与英烈纪念画面的剪影：钢盔步枪和菊花、残旗和沙袋，没有人像） | 本项目自己画，由 `tools/make_memorial.py` 生成 | 本项目自制 |
| `assets/ambience/`（风、虫鸣、水声、远处炮声） | 本项目用代码合成，由 `tools/make_ambience.py` 生成 | 本项目自制 |
| `assets/music/*_drums.ogg`（激战时的鼓点） | 本项目用代码合成，由 `tools/make_drums.py` 生成 | 本项目自制 |
| `assets/audio/volley.wav`、`mg_burst.wav`、`crump.wav`、`rumble.wav`、`debris.wav`（齐射、机枪连发、近处重爆、远处回声、落土落石） | 本项目用代码合成，由 `tools/make_feel_audio.py` 生成（只用 numpy） | 本项目自制 |
| `battles/*/map/` 四场战场画面的江南水乡样子（河岸、芦苇、柳树、水的深浅，白墙黑瓦的房子），`map/water.png`（水面位置）、`map/houses.json`（每座房子的位置） | 在上面各场已画好的画面上加画，由 `tools/map_land/land.py` 生成；废墟、水面波光、雨在游戏里用代码画（`scripts/ui/ruins.gd`、`scripts/water.gdshader`、`scripts/rain.gdshader`） | 本项目自制 |
| `assets/voices/`（士兵的喊声：冲啊、杀、顶住、打，突撃、進め、万歳、撃て；冲锋号；后撤时的混乱声） | 喊声、脚步、枪声都用代码合成（共振峰合成，只用 numpy），没有录音、没有用别人的声音；军号是本项目自己写的号谱（不是历史上两军真实的号谱），用 FluidR3 GM 的小号音色（Frank Wen）演奏。都由 `tools/make_voices.py` 生成 | 本项目自制；音色库为 MIT 授权，可以商用 |
| 历史解说的朗读声音 | 不在仓库里：游戏运行时调用玩家电脑自带的朗读功能（Mac 的“朗读内容”），声音属于电脑系统，游戏不保存、不分发 | 不涉及分发 |
| `battles/*/map/` 四场战场画面的第二版（2026-12-26）：按季节画的一条条田（稻、棉、豆、菜、翻耕地、稻茬、麦苗）、田埂、田间小路、打谷场、池塘、芦苇；`map/objects.bin`（房子、院子、庙、树、竹林、柳树、桑园、坟、草垛、船各在哪里）、`map/houses.json`、`map/water.png` | 由 `tools/map_art/paint.py` 生成：河、路、铁路、村镇的位置取自上面各场已画好的画面（提交 `6dab4bb`）和 `tools/map_land/land.py` 找出的房子（提交 `fe0f5d0`），田和地面全部用代码重画 | 本项目自制 |
| `assets/map_art/atlas.png`、`atlas.json`（白墙黑瓦的房子、红瓦房、两层楼和店面、里弄的成排房子、厂房、庙、院子、各种树、竹子、柳树、柏树、桑树、坟、草垛、乌篷船；营地的帐篷、沙袋、步枪架、弹药箱、锅） | 本项目自己画，由 `tools/map_art/atlas.py` 用代码生成；营地在游戏里由 `scripts/ui/camps.gd` 画（战壕、散兵坑、炊烟、旗杆用代码画） | 本项目自制 |
| 其他图片和声音 | 样片阶段用 `tools/` 里的代码自制 | 本项目自制 |
| `battles/luodian_1937/map3d/ground_far.webp`、`height.bin`（罗店3D样板的远景地面和地面高低） | 由 `tools/map3d/make.py` 从上面已画好的罗店战场画面（`battles/luodian_1937/map/` 的清晰瓦片和 `water.png`）缩小、计算得到；地面的起伏是代码算的示意，不是实测地形 | 本项目自制 |
| 罗店3D样板里的所有立体模型（兵、房子、庙、树、竹子、柳树、柏树、桑树、坟、草垛、船、院墙、石桥、沙袋、旗杆）、水面、旗子飘动、硝烟火光 | 本项目用代码在游戏里现做，`scripts/ui/view3d/`（`meshes_3d.gd` 和三个 `.gdshader`）；没有下载任何外部模型或图片；旗子用的是上面已有的 `assets/flag_cn.png`、`flag_jp.png` | 本项目自制 |
| `scripts/ui/view3d/men_3d.gd`、`men3d.gdshader`（3D样板里的兵：身子、脸、各军的帽子和装备、枪、动作） | 本项目用代码做，没有下载任何模型或动作 | 本项目自制 |
| 菜单、按钮、面板的作战地图样式（旧纸的纹理、墨线双边框、红蓝色铅笔的标记、红色印章框、设置里的勾选框）、主菜单的地图图框和方格编号、图例，战场上的黄昏、拂晓、雨夜远处闪光 | 本项目在游戏里用代码现画：`scripts/ui/look.gd`（纸纹用 Godot 自带的噪声生成）、`scripts/ui/map_sheet.gd`、`scripts/staff_map.gdshader`、`scripts/sky.gdshader`、`scripts/ui/day_light.gd`；没有新的图片文件，字体仍是上面的思源宋体 | 本项目自制 |
