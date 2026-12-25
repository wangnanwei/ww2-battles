"""把 tools/replays 里各场的剧本写成 battles/<场>/replay.json。用法：python3 tools/replays/make.py"""
import importlib, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

for name, battle in [("shanghai", "shanghai_1937"), ("luodian", "luodian_1937"), ("dachang", "dachang_1937"), ("hangzhouwan", "hangzhouwan_1937")]:
    if not os.path.exists(os.path.join(HERE, name + ".py")):
        continue
    m = importlib.import_module(name)
    out = {"note": "历史经过的剧本，由 tools/replays/%s.py 生成。文字按史料；部队的路线、位置和兵力增减是示意。" % name, "steps": m.STEPS}
    with open(os.path.join(ROOT, "battles", battle, "replay.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print(battle, len(m.STEPS), "段")
