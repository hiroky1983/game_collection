#!/usr/bin/env python3
"""ねこのおでかけ（GameCatJam）の盤・規則・最短手の探索。`mine.py`（面の候補を掘る）と `select.py`（60 面に並べる）が使う。

規則は Swift の `CatJamBoard`・`CatJamSolver` と同じ（テストが 60 面を Swift のソルバーで解き直して最短手数の一致を見る）:
  - 床は width × height のマス。`#` は動かない家具。猫は 2 マス（横か縦）、子ねこは 1 マス。
  - 1 手 = 1 匹を上下左右の 1 方向へ何マスか滑らせる（ぶつかる手前まで。何マスでも 1 手）。
  - 壁際まで滑った猫は、その壁の同じ毛色ののれん（ドア）の幅に体が収まる位置なら、もう 1 歩で外へ出る（これも 1 手）。
    幅 2 ののれんには幅 1 の体も入る（会長 2026-12-20。それまでは幅がぴったりのときだけ）。
  - ぐっすり猫（wake > 0）は、盤全体の手数が wake に届くまで動かない。
  - 全員が外へ出たらクリア。

盤の文字: `.` 空き・`#` 家具・`g k c h t b` が毛色（大文字でも同じ毛色。隣り合う同じ毛色の猫を書き分ける）。
同じ文字のつながりが 2 マスなら猫、1 マスなら子ねこ。
"""
import heapq
import random

COATS = "gkchtb"  # gray kuro cream choco chatora blue（Swift の CatJamCoat の並び）
SIDES = ["up", "down", "left", "right"]  # Swift の CatJamDirection.allCases の並び
STEP = {"up": (-1, 0), "down": (1, 0), "left": (0, -1), "right": (0, 1)}
UNREACHABLE = 1000


class Cat:
    __slots__ = ("coat", "horizontal", "length", "wake")

    def __init__(self, coat, horizontal, length, wake=0):
        self.coat = coat
        self.horizontal = horizontal
        self.length = length
        self.wake = wake


class Board:
    """動かない部分（大きさ・家具・猫の形・ドア）と、猫 1 匹だけのときの最短手数の表。"""

    def __init__(self, width, height, furniture, cats, doors):
        self.width = width
        self.height = height
        self.furniture = frozenset(furniture)  # セル番号
        self.cats = cats
        self.doors = doors  # [(side, offset, width, coat)]
        self.door_set = {(side, offset, w, coat) for side, offset, w, coat in doors}
        self.latest_wake = max((c.wake for c in cats), default=0)
        self.blocked = [False] * (width * height)
        for cell in furniture:
            self.blocked[cell] = True
        self.distance = [self._single_cat_distances(i) for i in range(len(cats))]

    # 体のマス（左上 pos から）。
    def body(self, cat, pos):
        c = self.cats[cat]
        if c.length == 1:
            return (pos,)
        return (pos, pos + 1) if c.horizontal else (pos, pos + self.width)

    def fits(self, cat, pos):
        """pos（左上）に体が床からはみ出さずに収まるか（家具・ほかの猫は見ない）。"""
        c = self.cats[cat]
        r, col = divmod(pos, self.width)
        if c.length == 2:
            if c.horizontal and col + 1 >= self.width:
                return False
            if not c.horizontal and r + 1 >= self.height:
                return False
        return True

    def reach(self, cat, pos, side, occupied):
        """`side` へ滑れる歩数（occupied(cell) は自分以外で埋まっているか）。"""
        c = self.cats[cat]
        dr, dc = STEP[side]
        r, col = divmod(pos, self.width)
        rows = 1 if (c.length == 1 or c.horizontal) else 2
        cols = 2 if (c.length == 2 and c.horizontal) else 1
        steps = 0
        while True:
            nr, nc = r + dr * (steps + 1), col + dc * (steps + 1)
            if nr < 0 or nc < 0 or nr + rows - 1 >= self.height or nc + cols - 1 >= self.width:
                return steps
            base = nr * self.width + nc
            cells = [base + i for i in range(cols)] if rows == 1 else [base, base + self.width]
            if any(occupied(x) for x in cells):
                return steps
            steps += 1

    def can_exit(self, cat, stop, side):
        """左上 `stop` が `side` の壁際で、合うのれんがあるか。"""
        c = self.cats[cat]
        r, col = divmod(stop, self.width)
        rows = 1 if (c.length == 1 or c.horizontal) else 2
        cols = 2 if (c.length == 2 and c.horizontal) else 1
        if side == "up":
            at_wall, low, span = r == 0, col, cols
        elif side == "down":
            at_wall, low, span = r + rows - 1 == self.height - 1, col, cols
        elif side == "left":
            at_wall, low, span = col == 0, r, rows
        else:
            at_wall, low, span = col + cols - 1 == self.width - 1, r, rows
        return at_wall and any(ds == side and dc == c.coat and do <= low and low + span <= do + dw
                               for ds, do, dw, dc in self.door_set)

    def _single_cat_distances(self, cat):
        n = self.width * self.height
        blocked = self.blocked
        valid = [False] * n
        forward = [[] for _ in range(n)]
        for pos in range(n):
            if not self.fits(cat, pos) or any(blocked[x] for x in self.body(cat, pos)):
                continue
            valid[pos] = True
            for side in SIDES:
                dr, dc = STEP[side]
                stride = dr * self.width + dc
                steps = self.reach(cat, pos, side, lambda x: blocked[x])
                for s in range(1, steps + 1):
                    forward[pos].append(pos + stride * s)
                if self.can_exit(cat, pos + stride * steps, side):
                    forward[pos].append(-1)
        dist = [UNREACHABLE] * n
        backward = [[] for _ in range(n)]
        queue = []
        for pos in range(n):
            if not valid[pos]:
                continue
            for target in forward[pos]:
                if target < 0:
                    if dist[pos] == UNREACHABLE:
                        dist[pos] = 1
                        queue.append(pos)
                else:
                    backward[target].append(pos)
        head = 0
        while head < len(queue):
            pos = queue[head]
            head += 1
            for prev in backward[pos]:
                if dist[prev] == UNREACHABLE:
                    dist[prev] = dist[pos] + 1
                    queue.append(prev)
        return dist

    def estimate(self, state):
        total = 0
        for cat, pos in enumerate(state):
            if pos >= 0:
                total += self.distance[cat][pos]
        return total

    def independent(self, state):
        return self.estimate(state)

    def successors(self, state, turn):
        grid = {}
        for cat, pos in enumerate(state):
            if pos >= 0:
                for x in self.body(cat, pos):
                    grid[x] = cat
        blocked = self.blocked
        out = []
        for cat, pos in enumerate(state):
            if pos < 0 or turn < self.cats[cat].wake:
                continue
            occ = lambda x, cat=cat: blocked[x] or (x in grid and grid[x] != cat)
            for si, side in enumerate(SIDES):
                dr, dc = STEP[side]
                stride = dr * self.width + dc
                steps = self.reach(cat, pos, side, occ)
                for s in range(1, steps + 1):
                    child = list(state)
                    child[cat] = pos + stride * s
                    out.append((tuple(child), (cat, si, s)))
                if self.can_exit(cat, pos + stride * steps, side):
                    child = list(state)
                    child[cat] = -1
                    out.append((tuple(child), (cat, si, steps + 1)))
        return out


def solve(board, start, turn=0, limit=400_000):
    """A*（見積もりは猫 1 匹ずつの最短手数の合計＝許容的）。最短手順（(cat, side, distance) の並び）か None。"""
    cap = board.latest_wake
    h0 = board.estimate(start)
    if h0 >= UNREACHABLE:
        return None
    key0 = (start, min(turn, cap))
    best = {key0: turn}
    parent = {key0: None}
    heap = [(turn + h0, -turn, 0, key0, turn)]
    closed = set()
    counter = 1
    while heap:
        _, _, _, key, g = heapq.heappop(heap)
        if key in closed:
            continue
        closed.add(key)
        state = key[0]
        if all(p < 0 for p in state):
            moves = []
            while parent[key] is not None:
                prev, move = parent[key]
                moves.append(move)
                key = prev
            return moves[::-1]
        if len(closed) > limit:
            return None
        for child, move in board.successors(state, g):
            ck = (child, min(g + 1, cap))
            if ck in closed:
                continue
            seen = best.get(ck)
            if seen is not None and seen <= g + 1:
                continue
            h = board.estimate(child)
            if h >= UNREACHABLE:
                continue
            best[ck] = g + 1
            parent[ck] = (key, move)
            heapq.heappush(heap, (g + 1 + h, -(g + 1), counter, ck, g + 1))
            counter += 1
    return None


# ---- 盤の文字との行き来 ----

def parse(rows, doors, sleepers=None):
    """rows（文字列の並び）・doors [(side, offset, width, coat文字)]・sleepers {(row, col): wake}。"""
    sleepers = sleepers or {}
    height, width = len(rows), len(rows[0])
    seen = set()
    furniture = []
    cats = []
    positions = []
    for r in range(height):
        for c in range(width):
            ch = rows[r][c]
            if ch == ".":
                continue
            if ch == "#":
                furniture.append(r * width + c)
                continue
            if (r, c) in seen:
                continue
            comp = [(r, c)]
            stack = [(r, c)]
            seen.add((r, c))
            while stack:
                cr, cc = stack.pop()
                for dr, dc in STEP.values():
                    nr, nc = cr + dr, cc + dc
                    if 0 <= nr < height and 0 <= nc < width and rows[nr][nc] == ch and (nr, nc) not in seen:
                        seen.add((nr, nc))
                        comp.append((nr, nc))
                        stack.append((nr, nc))
            assert len(comp) in (1, 2), (rows, comp)
            origin = min(comp)
            horizontal = len(comp) == 1 or all(x[0] == origin[0] for x in comp)
            wake = next((sleepers[x] for x in comp if x in sleepers), 0)
            cats.append(Cat(ch.lower(), horizontal, len(comp), wake))
            positions.append(origin[0] * width + origin[1])
    board = Board(width, height, furniture, cats, [(s, o, w, coat) for s, o, w, coat in doors])
    return board, tuple(positions)


def render(board, state):
    """盤の文字（隣り合う同じ毛色は大文字で書き分ける）と、ぐっすり猫の表（(row, col) → wake）。"""
    w = board.width
    grid = [["."] * w for _ in range(board.height)]
    for cell in board.furniture:
        grid[cell // w][cell % w] = "#"
    owner = {}
    order = sorted(range(len(board.cats)), key=lambda i: state[i])
    sleepers = {}
    for cat in order:
        pos = state[cat]
        if pos < 0:
            continue
        coat = board.cats[cat].coat
        body = board.body(cat, pos)
        # 隣り合う同じ毛色（4 近傍）がいたら、大文字・小文字を替える。
        neighbors = set()
        for x in body:
            r, c = divmod(x, w)
            for dr, dc in STEP.values():
                nr, nc = r + dr, c + dc
                if 0 <= nr < board.height and 0 <= nc < w:
                    y = nr * w + nc
                    if y in owner and owner[y] != cat and board.cats[owner[y]].coat == coat:
                        neighbors.add(grid[nr][nc])
        letter = coat if coat not in neighbors else coat.upper()
        if letter in neighbors:
            raise ValueError("同じ毛色が 3 匹隣り合っていて書き分けられない")
        for x in body:
            grid[x // w][x % w] = letter
            owner[x] = cat
        if board.cats[cat].wake:
            sleepers[divmod(pos, w)] = board.cats[cat].wake
    return ["".join(row) for row in grid], sleepers


# ---- ランダムな盤 ----

def door_fits(cat, door):
    """猫の体がそののれんの幅に収まる形か（上下の壁なら横向きは 2・縦向きは 1、左右の壁ならその逆。子ねこは 1。
    幅 2 ののれんには幅 1 の体も入る。会長 2026-12-20）。"""
    side, _, width, _ = door
    if cat.length == 1:
        return width >= 1
    if side in ("up", "down"):
        return width >= (2 if cat.horizontal else 1)
    return width >= (1 if cat.horizontal else 2)


def random_board(rng, spec):
    """spec: width height cats coats kittens sleepers furniture wake(range)。解けるかは見ない。None なら作り直し。"""
    w, h = spec["width"], spec["height"]
    ncats = spec["cats"]
    coats = list(COATS[: spec["coats"]])
    rng.shuffle(coats)
    # 毛色の割り当て（全色 1 匹以上）。
    assign = coats[:]
    while len(assign) < ncats:
        assign.append(rng.choice(coats))
    rng.shuffle(assign)
    kittens = set(rng.sample(range(ncats), spec.get("kittens", 0)))
    cats = []
    for i in range(ncats):
        length = 1 if i in kittens else 2
        cats.append(Cat(assign[i], rng.random() < 0.5, length))
    # 家具。
    cells = list(range(w * h))
    rng.shuffle(cells)
    furniture = set(cells[: spec.get("furniture", 0)])
    # 猫を置く。
    occupied = set(furniture)
    positions = []
    for i, cat in enumerate(cats):
        options = []
        for pos in range(w * h):
            r, c = divmod(pos, w)
            if cat.length == 2:
                if cat.horizontal and c + 1 >= w:
                    continue
                if not cat.horizontal and r + 1 >= h:
                    continue
            body = (pos,) if cat.length == 1 else ((pos, pos + 1) if cat.horizontal else (pos, pos + w))
            if any(x in occupied for x in body):
                continue
            options.append((pos, body))
        if not options:
            return None
        pos, body = rng.choice(options)
        occupied.update(body)
        positions.append(pos)
    # のれん: 毛色ごとに 1 つ（同じ壁で重ならない）。幅はその毛色の猫の形に合わせて選ぶ。
    used = {s: set() for s in SIDES}
    doors = []
    for coat in coats:
        members = [cats[i] for i in range(ncats) if cats[i].coat == coat]
        for _ in range(40):
            side = rng.choice(SIDES)
            along = w if side in ("up", "down") else h
            # 猫が壁へ向かって出るとき、壁に沿う体の幅（上下の壁なら横向きの猫は 2・縦向きは 1）。
            spans = set()
            for m in members:
                if m.length == 1:
                    spans.add(1)
                elif side in ("up", "down"):
                    spans.add(2 if m.horizontal else 1)
                else:
                    spans.add(1 if m.horizontal else 2)
            width = rng.choice(sorted(spans))
            offset = rng.randrange(0, along - width + 1)
            span = set(range(offset, offset + width))
            if span & used[side]:
                continue
            used[side] |= span
            doors.append((side, offset, width, coat))
            break
        else:
            return None
        # 大きい盤（spec の cover）では、のれんの幅に合わない猫が残ったら、その猫に合うのれんをもう 1 つ掛ける。
        if spec.get("cover"):
            for m in members:
                if any(door_fits(m, d) for d in doors if d[3] == coat):
                    continue
                for _ in range(40):
                    side = rng.choice(SIDES)
                    along = w if side in ("up", "down") else h
                    width = 1 if m.length == 1 else ((2 if m.horizontal else 1) if side in ("up", "down")
                                                     else (1 if m.horizontal else 2))
                    offset = rng.randrange(0, along - width + 1)
                    span = set(range(offset, offset + width))
                    if span & used[side]:
                        continue
                    used[side] |= span
                    doors.append((side, offset, width, coat))
                    break
    # ぐっすり猫（起きる手数）。
    for i in rng.sample(range(ncats), spec.get("sleepers", 0)):
        lo, hi = spec.get("wake", (2, 5))
        cats[i].wake = rng.randint(lo, hi)
    board = Board(w, h, furniture, cats, doors)
    return board, tuple(positions)


def evaluate(board, start, limit=400_000):
    """解けるなら {minimum, independent, yielding, solution}。1 匹でも単独で出られない・解けないなら None。"""
    indep = board.independent(start)
    if indep >= UNREACHABLE:
        return None
    if any(board.distance[i][p] >= UNREACHABLE for i, p in enumerate(start)):
        return None
    sol = solve(board, start, 0, limit)
    if sol is None:
        return None
    return {"minimum": len(sol), "independent": indep, "yielding": len(sol) - indep, "solution": sol}


# ---- 速い探索（fastsolve.c。大きい盤の候補を掘るとき climb.py が使う） ----

_FAST = None


def _fast_lib():
    global _FAST
    if _FAST is None:
        import ctypes
        import os
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fastsolve.so")
        _FAST = ctypes.CDLL(path) if os.path.exists(path) else False
    return _FAST


def fast_minimum(board, start, turn=0, limit=400_000):
    """最短手数（solve と同じ答え）を C で探す。解けない・上限を超えたら None。fastsolve.so が無ければ solve に戻る。"""
    lib = _fast_lib()
    if not lib:
        sol = solve(board, start, turn, limit)
        return None if sol is None else len(sol)
    import ctypes
    ints = lambda xs: (ctypes.c_int * max(1, len(xs)))(*xs)
    n = len(board.cats)
    blocked = (ctypes.c_ubyte * (board.width * board.height))(*[1 if b else 0 for b in board.blocked])
    dist = [d for row in board.distance for d in row]
    result = lib.cj_solve(
        board.width, board.height, blocked, n,
        ints([1 if c.horizontal else 0 for c in board.cats]), ints([c.length for c in board.cats]),
        ints([COATS.index(c.coat) for c in board.cats]), ints([c.wake for c in board.cats]),
        len(board.doors), ints([SIDES.index(d[0]) for d in board.doors]), ints([d[1] for d in board.doors]),
        ints([d[2] for d in board.doors]), ints([COATS.index(d[3]) for d in board.doors]),
        ints(dist), ints(list(start)), turn, board.latest_wake, limit)
    return result if result >= 0 else None


def fast_evaluate(board, start, limit=400_000):
    """evaluate の速い版（手順は返さない）。"""
    indep = board.independent(start)
    if indep >= UNREACHABLE or any(board.distance[i][p] >= UNREACHABLE for i, p in enumerate(start)):
        return None
    minimum = fast_minimum(board, start, 0, limit)
    if minimum is None:
        return None
    return {"minimum": minimum, "independent": indep, "yielding": minimum - indep}
