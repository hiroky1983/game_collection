"""ハブのタイル絵（名前なし）を描く。AI 不使用。python3 Scripts/catjam/hub_art.py -> Scripts/catjam/hub-art.png

真上から見た居間（畳の床・木の壁）と、まわりのお庭。壁には毛色ごとののれんが掛かり、座布団の上で猫が丸くなっている。
右ののれんをくぐった茶トラが、伸びをしながらお庭へ歩いて出ていく。猫の絵はゲーム内と同じ（会長の猫を毛色ごとに
塗り替えた `GameCatJam/Resources/Cats`）、色もゲーム内（CatJamArt.swift・CatJamStage.swift）と同じ。
左上はゲーム名、左下は「続きから」「NEW」が重なるので、主役（のれんから出る猫）は真ん中から右に置く。
タイルの名前と下線は generate-hub-tiles.py が重ねる。
"""
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CATS = os.path.join(ROOT, "Packages/GameKit/Sources/GameCatJam/Resources/Cats")
OUT = os.path.join(HERE, "hub-art.png")
S = 3  # @3x
W, H = 179, 215

# CatJamArt.swift の doorColor と、CatJamStage.swift の居間の色。
DOOR = {"gray": "8F8C8A", "kuro": "2E2A30", "cream": "E6C185", "choco": "744830", "chatora": "E5832B", "blue": "6C84AE"}
FLOOR_TOP, FLOOR_BOTTOM, FLOOR_LINE = "F3DDB8", "E6C796", "C9A26A"
WALL_TOP, WALL_BOTTOM = "C79A6B", "A97A4E"
GARDEN_TOP, GARDEN_BOTTOM, GARDEN_ACCENT = "E8F5D8", "CFE8B4", "8FC46A"

CELL = 26      # pt
WALLW = 10     # pt
ROOM_X, ROOM_Y = 4, 58   # 部屋（壁の外側）の左上
COLS, ROWS = 4, 4


def hexc(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


def px(v):
    return int(round(v * S))


def gradient(size, top, bottom):
    w, h = size
    g = Image.new("RGBA", size)
    d = ImageDraw.Draw(g)
    for i in range(h):
        t = i / max(1, h - 1)
        d.line([(0, i), (w, i)], fill=tuple(int(top[k] + (bottom[k] - top[k]) * t) for k in range(4)))
    return g


def soft_shadow(canvas, box, r, dy=2.0, blur=3.0, alpha=70):
    x0, y0, x1, y1 = [px(v) for v in box]
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x0, y0 + px(dy), x1, y1 + px(dy)], radius=px(r), fill=(0, 0, 0, alpha))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(px(blur))))


def garden(canvas):
    canvas.alpha_composite(gradient(canvas.size, hexc(GARDEN_TOP), hexc(GARDEN_BOTTOM)))
    d = ImageDraw.Draw(canvas)
    # 草の株と小さな花（盤の外周に散らす）。
    tufts = [(6, 30), (40, 20), (150, 26), (172, 60), (170, 120), (168, 196), (60, 206), (120, 210), (4, 160)]
    for i, (x, y) in enumerate(tufts):
        for dx in (-2.2, 0, 2.2):
            d.line([(px(x + dx), px(y + 3)), (px(x + dx * 1.6), px(y - 3))], fill=hexc(GARDEN_ACCENT, 170), width=px(1.1))
        if i % 3 == 0:
            d.ellipse([px(x + 3), px(y - 4), px(x + 6), px(y - 1)], fill=hexc("F29BB0", 220))


def room(canvas):
    w = CELL * COLS + WALLW * 2
    h = CELL * ROWS + WALLW * 2
    box = (ROOM_X, ROOM_Y, ROOM_X + w, ROOM_Y + h)
    soft_shadow(canvas, box, 8, dy=3, blur=4, alpha=80)
    wall = gradient((px(w), px(h)), hexc(WALL_TOP), hexc(WALL_BOTTOM))
    mask = Image.new("L", wall.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, wall.width - 1, wall.height - 1], radius=px(8), fill=255)
    canvas.paste(wall, (px(ROOM_X), px(ROOM_Y)), mask)
    fx, fy = ROOM_X + WALLW, ROOM_Y + WALLW
    floor = gradient((px(CELL * COLS), px(CELL * ROWS)), hexc(FLOOR_TOP), hexc(FLOOR_BOTTOM))
    fd = ImageDraw.Draw(floor)
    for i in range(1, COLS):
        fd.line([(px(CELL * i), 0), (px(CELL * i), floor.height)], fill=hexc(FLOOR_LINE, 115), width=px(0.5))
    for i in range(1, ROWS):
        fd.line([(0, px(CELL * i)), (floor.width, px(CELL * i))], fill=hexc(FLOOR_LINE, 115), width=px(0.5))
    fmask = Image.new("L", floor.size, 0)
    ImageDraw.Draw(fmask).rounded_rectangle([0, 0, floor.width - 1, floor.height - 1], radius=px(3.5), fill=255)
    canvas.paste(floor, (px(fx), px(fy)), fmask)
    return fx, fy


def noren(canvas, fx, fy, side, offset, width, coat):
    along = CELL * width - CELL * 0.08
    depth = WALLW * 0.86
    if side in ("up", "down"):
        x0 = fx + CELL * offset + CELL * 0.04
        y0 = fy - WALLW / 2 - depth / 2 if side == "up" else fy + CELL * ROWS + WALLW / 2 - depth / 2
        box = (x0, y0, x0 + along, y0 + depth)
    else:
        y0 = fy + CELL * offset + CELL * 0.04
        x0 = fx - WALLW / 2 - depth / 2 if side == "left" else fx + CELL * COLS + WALLW / 2 - depth / 2
        box = (x0, y0, x0 + depth, y0 + along)
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([px(v) for v in box], radius=px(depth * 0.3), fill=hexc(DOOR[coat]),
                        outline=(0, 0, 0, 90), width=px(0.6))
    # のれんの切れ目（半マスごと）。
    for i in range(1, width * 2):
        t = i / (width * 2)
        if side in ("up", "down"):
            x = box[0] + (box[2] - box[0]) * t
            d.line([(px(x), px(box[1])), (px(x), px(box[3]))], fill=(255, 255, 255, 95), width=px(0.6))
        else:
            y = box[1] + (box[3] - box[1]) * t
            d.line([(px(box[0]), px(y)), (px(box[2]), px(y))], fill=(255, 255, 255, 95), width=px(0.6))
    # 肉球の印。
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    r = depth * 0.17
    d.ellipse([px(cx - r), px(cy - r * 0.6), px(cx + r), px(cy + r * 1.2)], fill=(255, 255, 255, 230))
    for dx, dy in ((-1.3, -1.4), (0, -1.9), (1.3, -1.4)):
        rr = r * 0.42
        d.ellipse([px(cx + dx * r - rr), px(cy + dy * r - rr), px(cx + dx * r + rr), px(cy + dy * r + rr)],
                  fill=(255, 255, 255, 230))


def cat_image(coat, pose):
    return Image.open(os.path.join(CATS, f"catjam_{coat}_{pose}.png")).convert("RGBA")


def fit(img, w, h):
    """縦横比を保って w×h（pt）に収める。"""
    scale = min(px(w) / img.width, px(h) / img.height)
    return img.resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))), Image.LANCZOS)


def cushion_cat(canvas, fx, fy, row, col, length, coat, vertical=False):
    w, h = (CELL, CELL * length) if vertical else (CELL * length, CELL)
    x0, y0 = fx + CELL * col, fy + CELL * row
    box = (x0 + 1.2, y0 + 1.2, x0 + w - 1.2, y0 + h - 1.2)
    soft_shadow(canvas, box, 5, dy=1.2, blur=1.6, alpha=55)
    d = ImageDraw.Draw(canvas)
    base = hexc(DOOR[coat])
    light = tuple(int(c + (255 - c) * 0.55) for c in base[:3]) + (255,)
    d.rounded_rectangle([px(v) for v in box], radius=px(5), fill=light, outline=base[:3] + (200,), width=px(0.9))
    sprite = fit(cat_image(coat, "sleep" if length > 1 else "sit_front"),
                 (CELL * length - 5) if not vertical else (CELL * length - 5), CELL - 4)
    if vertical:
        sprite = sprite.rotate(-90, expand=True)
    sx = px(x0 + w / 2) - sprite.width // 2
    sy = px(y0 + h / 2) - sprite.height // 2
    canvas.alpha_composite(sprite, (sx, sy))


def walking_cat(canvas, fx, fy):
    """右の壁ののれん（1 行目）をくぐって、お庭へ出ていく茶トラ。"""
    sprite = fit(cat_image("chatora", "stretch"), 44, 34)
    x = fx + CELL * COLS + WALLW + 1
    y = fy + CELL * 1.5 - 30
    soft = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(soft).ellipse([px(x + 4), px(y + 27), px(x + 38), px(y + 33)], fill=(0, 0, 0, 55))
    canvas.alpha_composite(soft.filter(ImageFilter.GaussianBlur(px(1.5))))
    canvas.alpha_composite(sprite, (px(x), px(y)))
    # のれんの揺れの線と、出ていく足あと。
    d = ImageDraw.Draw(canvas)
    nx = fx + CELL * COLS + WALLW
    for i, dy in enumerate((-6, 0, 6)):
        d.arc([px(nx - 3), px(fy + CELL * 1.5 + dy - 4), px(nx + 5), px(fy + CELL * 1.5 + dy + 4)],
              start=-60, end=60, fill=hexc("FFFFFF", 210), width=px(0.9))
    heart(canvas, x + 30, y - 4, 5.5)


def heart(canvas, cx, cy, r):
    d = ImageDraw.Draw(canvas)
    col = hexc("F06A8A")
    d.ellipse([px(cx - r), px(cy - r * 0.6), px(cx), px(cy + r * 0.4)], fill=col)
    d.ellipse([px(cx), px(cy - r * 0.6), px(cx + r), px(cy + r * 0.4)], fill=col)
    d.polygon([(px(cx - r * 0.95), px(cy)), (px(cx + r * 0.95), px(cy)), (px(cx), px(cy + r * 1.05))], fill=col)


def main():
    canvas = Image.new("RGBA", (px(W), px(H)), (255, 255, 255, 255))
    garden(canvas)
    fx, fy = room(canvas)
    noren(canvas, fx, fy, "up", 1, 2, "gray")
    noren(canvas, fx, fy, "right", 1, 1, "chatora")
    noren(canvas, fx, fy, "down", 2, 2, "cream")
    noren(canvas, fx, fy, "left", 2, 2, "kuro")
    cushion_cat(canvas, fx, fy, 0, 0, 2, "kuro", vertical=True)
    cushion_cat(canvas, fx, fy, 2, 1, 2, "gray")
    cushion_cat(canvas, fx, fy, 3, 2, 2, "cream")
    cushion_cat(canvas, fx, fy, 0, 3, 1, "blue")
    walking_cat(canvas, fx, fy)
    canvas.convert("RGB").save(OUT, optimize=True)
    print(OUT, canvas.size)


if __name__ == "__main__":
    main()
