"""プールから 60 面を選ぶ。python3 select.py -> stages.json"""
import json, glob, random, math, sys
from multiprocessing import Pool
from catslide import *

TARGETS = {
    'plain': [1, 2, 3, 3, 4, 5, 6, 4, 7, 8, 9, 10, 7, 11, 12, 13, 9, 14, 16, 18],
    'plant': [4, 6, 7, 8, 6, 10, 11, 12, 8, 13, 14, 15, 11, 16, 17, 18, 13, 19, 21, 23],
    'robot': [4, 6, 7, 8, 6, 9, 10, 11, 8, 12, 13, 14, 10, 15, 16, 17, 12, 17, 18, 19],
}
PER_TARGET = 60

def load(kind):
    seen, out = set(), []
    for f in glob.glob(f"pool_{kind}_*.jsonl"):
        for l in open(f):
            j = json.loads(l)
            k = "/".join(j['rows'])
            if k in seen: continue
            seen.add(k); out.append(j)
    return out

def evaluate(args):
    kind, rows = args
    pieces, start = parse(rows)
    m = analyse(pieces, start)
    if m is None: return None
    movable = [p for p in pieces if not p.fixed]
    res = dict(rows=rows, kind=kind, min=m['min'], states=m['states'], dead=m['dead'],
               reversals=m['reversals'], first=m['first'], firstPieces=m['firstPieces'],
               goodFirst=m['goodFirst'], movers=m['movers'], pieces=len(movable) - 1,
               plants=sum(1 for p in pieces if p.fixed),
               path=[[i, d] for i, d in m['path']])
    res['score'] = score(m)
    res['family'] = "|".join(sorted(f"{p.axis}{p.length}{p.lane}{'o' if p.oneway else ''}{'f'+str(s) if p.fixed else ''}" for p, s in zip(pieces, start)))
    ok = True
    if kind == 'plant':
        # 鉢を全部どけたら最少手数が減る（鉢が効いている）
        keep = [(p, s) for p, s in zip(pieces, start) if not p.fixed]
        sol = solve([p for p, _ in keep], tuple(s for _, s in keep))
        res['minNoPlants'] = len(sol) if sol is not None else None
        ok = sol is not None and len(sol) < m['min']
    if kind == 'robot':
        robots = {i for i, p in enumerate(pieces) if p.oneway}
        used = robots & {i for i, _ in m['path']}
        ok = bool(used) and m['dead'] > 0
    res['ok'] = ok
    return res

def main():
    rng = random.Random(7)
    chosen = []
    used = set()
    families = set()
    for kind in ['plain', 'plant', 'robot']:
        pool = load(kind)
        targets = TARGETS[kind]
        jobs = []
        for t in sorted(set(targets)):
            cands = [j for j in pool if j['d'] == t]
            rng.shuffle(cands)
            jobs += [(kind, j['rows']) for j in cands[:PER_TARGET]]
        import os
        cache = f'evals_{kind}.json'
        if os.path.exists(cache):
            evals = json.load(open(cache))
        else:
            with Pool(4) as p:
                evals = [e for e in p.map(evaluate, jobs, chunksize=2) if e and e['ok']]
            json.dump(evals, open(cache, 'w'))
        print(kind, 'evaluated', len(jobs), 'ok', len(evals), file=sys.stderr)
        prev = 0
        for idx, t in enumerate(targets):
            rest = idx > 0 and t < targets[idx - 1]
            allc = [e for e in evals if e['min'] == t and "/".join(e['rows']) not in used]
            cands = [e for e in allc if e['family'] not in families] or allc
            if allc and not [e for e in allc if e['family'] not in families]:
                print('family reuse', kind, idx, t, file=sys.stderr)
            early = kind == 'plain' and idx < 4
            lo, hi = (3, 7) if early else (5, 12)
            fit = [e for e in cands if lo <= e['pieces'] <= hi] or cands
            if not fit:
                print('NO CANDIDATE', kind, idx, t, file=sys.stderr); continue
            if early or rest:
                pick = min(fit, key=lambda e: (e['score'], e['pieces']))
            else:
                pick = max(fit, key=lambda e: e['score'])
            used.add("/".join(pick['rows'])); families.add(pick['family'])
            pick['rest'] = rest
            chosen.append(pick)
    json.dump(chosen, open('stages.json', 'w'), ensure_ascii=False, indent=1)
    for n, e in enumerate(chosen, 1):
        print(n, e['kind'], 'min', e['min'], 'score %.1f' % e['score'], 'pcs', e['pieces'], 'rev', e['reversals'],
              'dead', e['dead'], 'states', e['states'], 'rest' if e['rest'] else '')

if __name__ == '__main__':
    main()
