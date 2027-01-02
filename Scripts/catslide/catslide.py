"""ねこの通り道: 盤・ソルバー・難しさの物差し・面の生成（Swift 側と同じ規則）。

盤は 6x6。猫は行 2 に横 2 マス、右端に着いたらクリア。
文字: C=猫 / 英大文字=家具（2〜3 マスのまっすぐ） / 英小文字=おそうじロボ（自分の向きの + 側＝右か下にしか進まない） /
'#'=植木鉢（1 マス・動かない、1 つの '#' が 1 鉢） / '.'=空き
"""
from __future__ import annotations
import random
from collections import deque

SIZE = 6
EXIT_ROW = 2


class Piece:
    __slots__ = ("letter", "axis", "length", "lane", "oneway", "fixed")

    def __init__(self, letter, axis, length, lane, oneway=False, fixed=False):
        self.letter, self.axis, self.length, self.lane = letter, axis, length, lane
        self.oneway, self.fixed = oneway, fixed


def parse(rows):
    assert len(rows) == SIZE and all(len(r) == SIZE for r in rows)
    cells = {}
    order = []
    plants = []
    for r, line in enumerate(rows):
        for c, ch in enumerate(line):
            if ch == '.':
                continue
            if ch == '#':
                plants.append((r, c))
                continue
            if ch not in cells:
                order.append(ch)
            cells.setdefault(ch, []).append((r, c))
    assert 'C' in cells
    order.remove('C')
    pieces, pos = [], []
    for ch in ['C'] + order:
        cs = cells[ch]
        rs = {x[0] for x in cs}
        cols = {x[1] for x in cs}
        if len(rs) == 1:
            axis, lane, along = 'h', cs[0][0], sorted(x[1] for x in cs)
        elif len(cols) == 1:
            axis, lane, along = 'v', cs[0][1], sorted(x[0] for x in cs)
        else:
            raise ValueError(f"bent {ch}")
        assert along[-1] - along[0] == len(cs) - 1, ch
        assert 2 <= len(cs) <= 3, ch
        if ch == 'C':
            assert axis == 'h' and len(cs) == 2 and lane == EXIT_ROW
        pieces.append(Piece(ch, axis, len(cs), lane, oneway=ch.islower()))
        pos.append(along[0])
    for (r, c) in plants:
        pieces.append(Piece('#', 'h', 1, r, fixed=True))
        pos.append(c)
    return pieces, tuple(pos)


def render(pieces, pos):
    g = [['.'] * SIZE for _ in range(SIZE)]
    for p, s in zip(pieces, pos):
        for k in range(p.length):
            r, c = (p.lane, s + k) if p.axis == 'h' else (s + k, p.lane)
            g[r][c] = p.letter
    return ["".join(x) for x in g]


def grid_of(pieces, pos):
    g = [[-1] * SIZE for _ in range(SIZE)]
    for i, (p, s) in enumerate(zip(pieces, pos)):
        for k in range(p.length):
            r, c = (p.lane, s + k) if p.axis == 'h' else (s + k, p.lane)
            if not (0 <= r < SIZE and 0 <= c < SIZE) or g[r][c] != -1:
                return None
            g[r][c] = i
    return g


def moves(pieces, pos):
    g = grid_of(pieces, pos)
    out = []
    for i, p in enumerate(pieces):
        if p.fixed:
            continue
        s = pos[i]
        def free(a):
            if not 0 <= a < SIZE:
                return False
            return (g[p.lane][a] if p.axis == 'h' else g[a][p.lane]) == -1
        if not p.oneway:
            d = -1
            while free(s + d):
                out.append((i, d)); d -= 1
        d = 1
        while free(s + p.length - 1 + d):
            out.append((i, d)); d += 1
    return out


def apply(pos, mv):
    i, d = mv
    l = list(pos); l[i] += d
    return tuple(l)


def solved(pieces, pos):
    return pos[0] + 2 == SIZE


def closure(pieces, start, limit=300_000):
    """start から行ける全状態と、その辺。"""
    seen = {start: None}
    adj = {}
    q = deque([start])
    while q:
        s = q.popleft()
        if solved(pieces, s):
            adj[s] = []  # クリアしたら止まる
            continue
        nxt = []
        for mv in moves(pieces, s):
            t = apply(s, mv)
            nxt.append((mv, t))
            if t not in seen:
                seen[t] = None
                q.append(t)
                if len(seen) > limit:
                    return None
        adj[s] = nxt
    return adj


def solve(pieces, start, limit=300_000):
    if solved(pieces, start):
        return []
    parent = {start: None}
    q = deque([start])
    while q:
        s = q.popleft()
        for mv in moves(pieces, s):
            t = apply(s, mv)
            if t in parent:
                continue
            parent[t] = (s, mv)
            if solved(pieces, t):
                path = []
                while parent[t] is not None:
                    s0, m0 = parent[t]
                    path.append(m0); t = s0
                return path[::-1]
            q.append(t)
            if len(parent) > limit:
                return None
    return None


def analyse(pieces, start):
    """難しさの物差し。None なら解けない。"""
    adj = closure(pieces, start)
    if adj is None:
        return None
    goals = [s for s in adj if solved(pieces, s)]
    if not goals:
        return None
    rev = {}
    for s, lst in adj.items():
        for _, t in lst:
            rev.setdefault(t, []).append(s)
    dist = {g: 0 for g in goals}
    q = deque(goals)
    while q:
        t = q.popleft()
        for s in rev.get(t, ()):
            if s not in dist:
                dist[s] = dist[t] + 1
                q.append(s)
    if start not in dist:
        return None
    d0 = dist[start]
    dead = sum(1 for s in adj if s not in dist)
    path = solve(pieces, start)
    # 遠回り: 最短手順の中で、同じ家具が前と逆へ動いた回数 + 猫が左へ動いた回数
    last = {}
    reversals = 0
    for i, d in path:
        sgn = 1 if d > 0 else -1
        if i in last and last[i] != sgn:
            reversals += 1
        if i == 0 and d < 0:
            reversals += 1
        last[i] = sgn
    first = moves(pieces, start)
    good_first = sum(1 for mv in first if dist.get(apply(start, mv), 10**9) < d0)
    movers = len({i for i, _ in path})
    return dict(min=d0, states=len(adj), dead=dead, reversals=reversals,
                first=len(first), firstPieces=len({i for i, _ in first}), goodFirst=good_first,
                movers=movers, path=path, dist=dist, adj=adj)


def score(m):
    """遊んだときの重さの目安。手数が主、遠回り・惑わす初手・行き止まりで上乗せ。"""
    import math
    trap = 0.0
    if m['states']:
        trap = m['dead'] / m['states']
    mislead = 1 - (m['goodFirst'] / m['first']) if m['first'] else 0
    return (m['min'] + 1.5 * m['reversals'] + 0.6 * m['movers'] + 3 * mislead
            + 0.8 * math.log2(max(1, m['states'])) + 6 * trap)


def random_layout(rng, n_pieces, n_plants=0, n_robots=0):
    g = [[None] * SIZE for _ in range(SIZE)]
    pieces, pos = [], []
    cat_col = rng.randint(0, 3)
    pieces.append(Piece('C', 'h', 2, EXIT_ROW)); pos.append(cat_col)
    g[EXIT_ROW][cat_col] = g[EXIT_ROW][cat_col + 1] = 'C'
    letters = [ch for ch in "ABDEFGHIJKLMNOPQRSTUVWXYZ"]
    robot_letters = list("rstu")
    def can(axis, length, lane, s):
        for k in range(length):
            r, c = (lane, s + k) if axis == 'h' else (s + k, lane)
            if not (0 <= r < SIZE and 0 <= c < SIZE) or g[r][c] is not None:
                return False
        return True
    def put(letter, axis, length, lane, s, **kw):
        for k in range(length):
            r, c = (lane, s + k) if axis == 'h' else (s + k, lane)
            g[r][c] = letter
        pieces.append(Piece(letter, axis, length, lane, **kw)); pos.append(s)
    # 植木鉢: 猫の行には置かない
    tries = 0
    while n_plants and tries < 200:
        tries += 1
        r, c = rng.randrange(SIZE), rng.randrange(SIZE)
        if r == EXIT_ROW or g[r][c] is not None:
            continue
        put('#', 'h', 1, r, c, fixed=True); n_plants -= 1
    total = n_pieces + n_robots
    tries = 0
    while total and tries < 500:
        tries += 1
        robot = n_robots > 0 and rng.random() < 0.5 or (n_robots > 0 and total == n_robots)
        length = 3 if rng.random() < 0.25 and not robot else 2
        axis = 'h' if rng.random() < 0.45 else 'v'
        lane = rng.randrange(SIZE)
        if axis == 'h' and lane == EXIT_ROW:
            continue
        s = rng.randrange(SIZE - length + 1)
        if not can(axis, length, lane, s):
            continue
        if robot:
            put(robot_letters.pop(0), axis, length, lane, s, oneway=True); n_robots -= 1
        else:
            put(letters.pop(0), axis, length, lane, s)
        total -= 1
    if n_robots:
        return None
    return pieces, tuple(pos)


def hardest_in(pieces, start):
    """配置の連結成分の中で、ゴールから一番遠い状態を選ぶ（同じ距離なら物差しの重い方）。"""
    adj = closure(pieces, start)
    if adj is None:
        return None
    goals = [s for s in adj if solved(pieces, s)]
    if not goals:
        return None
    rev = {}
    for s, lst in adj.items():
        for _, t in lst:
            rev.setdefault(t, []).append(s)
    dist = {g: 0 for g in goals}
    q = deque(goals)
    while q:
        t = q.popleft()
        for s in rev.get(t, ()):
            if s not in dist:
                dist[s] = dist[t] + 1
                q.append(s)
    return dist
