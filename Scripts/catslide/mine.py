"""面の候補を掘る。python3 mine.py <kind> <seconds> <seed> -> pool_<kind>_<seed>.jsonl"""
import sys, json, random, time
from catslide import *

kind, secs, seed = sys.argv[1], float(sys.argv[2]), int(sys.argv[3])
rng = random.Random(seed)
out = open(f"pool_{kind}_{seed}.jsonl", "w")
end = time.time() + secs
n = 0
while time.time() < end:
    np_ = rng.randint(4, 13)
    plants = rng.randint(1, 3) if kind == 'plant' else 0
    robots = rng.randint(1, 2) if kind == 'robot' else 0
    lay = random_layout(rng, np_, plants, robots)
    if lay is None: continue
    pieces, start = lay
    if grid_of(pieces, start) is None: continue
    dist = hardest_in(pieces, start)
    if not dist: continue
    n += 1
    # 距離ごとに 1 つずつ拾う（大きい距離を優先して多めに）
    byd = {}
    for s, d in dist.items():
        if d >= 1: byd.setdefault(d, []).append(s)
    for d, lst in byd.items():
        if d < 8 and rng.random() < 0.7: continue
        s = rng.choice(lst)
        out.write(json.dumps({"rows": render(pieces, s), "d": d}) + "\n")
out.close()
print(kind, seed, "layouts", n)
