罗店战役的内容都从这里生成，在项目根目录运行：

- `python3 tools/luodian/units.py`：部队、日期、规则的数字、胜负条件，写进 `battles/luodian_1937/units.json`；同时把防线的两个村子加进 `map.json`（重新导出地图以后要再运行一次）。
- `python3 tools/luodian/words.py`：开场动画、史料页、战场文字。
- `python3 tools/luodian/region.py`：开场动画的海岸线，需要 `pip install pyproj`。

想改数字，改这里再运行，不要直接改生成的文件。
