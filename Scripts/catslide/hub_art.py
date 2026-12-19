"""ハブのタイル絵（名前なし）を描く。AI 不使用。python3 Scripts/catslide/hub_art.py -> Scripts/catslide/hub-art.png

真上から見た部屋（木の床）。右の壁の窓から光が差し、ねこ（会長の絵 `cat_stretch`）が窓へ向かう。
上に滑らせたソファの後ろに流線、ねこから窓へ足あと。家具の色はゲーム内（CatSlideArt.swift）と同じ。
左上はゲーム名、左下は「続きから」「NEW」が重なるので、主役（ねこ・窓）は真ん中から右に置く。
タイルの名前と下線は generate-hub-tiles.py が重ねる。
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CATS = os.path.join(ROOT, "Packages/GameKit/Sources/CoreCatArt/Resources/Cats")
OUT = os.path.join(HERE, "hub-art.png")
S = 3  # @3x
W, H = 179, 215


def hexc(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


def px(v):
    return int(round(v * S))


def gradient(size, top, bottom, horizontal=False):
    w, h = size
    g = Image.new("RGBA", size)
    d = ImageDraw.Draw(g)
    n = w if horizontal else h
    for i in range(n):
        t = i / max(1, n - 1)
        c = tuple(int(top[k] + (bottom[k] - top[k]) * t) for k in range(4))
        if horizontal:
            d.line([(i, 0), (i, h)], fill=c)
        else:
            d.line([(0, i), (w, i)], fill=c)
    return g


def rrect_mask(size, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=r, fill=255)
    return m


def shadow(canvas, box, r, offset=6, blur=7, alpha=80):
    x0, y0, x1, y1 = [px(v) for v in box]
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x0, y0 + px(offset / 2), x1, y1 + px(offset / 2)], radius=px(r), fill=(0, 0, 0, alpha))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(px(blur / 2))))


def paste_rrect(canvas, box, r, fill_img, stroke=None, width=1.5):
    x0, y0, x1, y1 = [px(v) for v in box]
    size = (x1 - x0, y1 - y0)
    layer = fill_img.resize(size) if fill_img.size != size else fill_img
    canvas.paste(layer, (x0, y0), rrect_mask(size, px(r)))
    if stroke:
        ImageDraw.Draw(canvas).rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=px(r), outline=stroke, width=px(width))


def floor(canvas):
    canvas.alpha_composite(gradient(canvas.size, hexc("#F6DFAE"), hexc("#E3B97B")))
    d = ImageDraw.Draw(canvas)
    plank = 18
    for i, y in enumerate(range(0, H + plank, plank)):
        d.line([(0, px(y)), (px(W), px(y))], fill=hexc("#C99A5E", 110), width=px(0.8))
        off = (i % 3) * 37
        for x in range(off - 74, W + 74, 74):
            d.line([(px(x), px(y)), (px(x), px(y + plank))], fill=hexc("#C99A5E", 90), width=px(0.8))


def window(canvas):
    # 光の差し込み（窓から左へ広がる黄色の帯）
    glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.polygon([(px(166), px(96)), (px(166), px(130)), (px(60), px(156)), (px(60), px(74))], fill=hexc("#FFE27A", 170))
    canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(px(7))))
    # 右の壁
    wall = gradient((px(14), px(H)), hexc("#B88A5A"), hexc("#94683F"), horizontal=False)
    canvas.paste(wall, (px(166), 0))
    d = ImageDraw.Draw(canvas)
    d.line([(px(166), 0), (px(166), px(H))], fill=hexc("#6E4A2A"), width=px(1.2))
    # 窓（空が見える開口と木の枠）
    sky = gradient((px(13), px(38)), hexc("#9ED8FF"), hexc("#E6F6FF"))
    paste_rrect(canvas, (166, 94, 179, 132), 2, sky)
    d.rectangle([px(165), px(93), px(179), px(95)], fill=hexc("#6E4A2A"))
    d.rectangle([px(165), px(131), px(179), px(133)], fill=hexc("#6E4A2A"))
    d.line([(px(172.5), px(95)), (px(172.5), px(131))], fill=hexc("#FFFFFF", 200), width=px(1))


def sofa(canvas, box):
    x0, y0, x1, y1 = box
    shadow(canvas, box, 5)
    paste_rrect(canvas, box, 5, gradient((10, 10), hexc("#6FA898"), hexc("#4A7F6E")), stroke=hexc("#3B6A5B"))
    # 縦置き: 背もたれは左、肘掛けは上下。クッション 2 つ。
    cx0, cx1 = x0 + 7, x1 - 2.5
    h = (y1 - y0 - 10 - 1.5) / 2
    for i in range(2):
        cy0 = y0 + 5 + i * (h + 1.5)
        paste_rrect(canvas, (cx0, cy0, cx1, cy0 + h), 3.5, gradient((10, 10), hexc("#A8D5C6"), hexc("#86BFAD")),
                    stroke=hexc("#FFFFFF", 90), width=0.8)


def bookshelf(canvas, box):
    x0, y0, x1, y1 = box
    shadow(canvas, box, 2.5)
    paste_rrect(canvas, box, 2.5, gradient((10, 10), hexc("#A97A52"), hexc("#7A5233")), stroke=hexc("#5E3F27"))
    spines = ["#D9695F", "#F0B957", "#6B9AD1", "#8CC084", "#B487C9", "#E88D5A", "#5FB3B0"]
    d = ImageDraw.Draw(canvas)
    n = 12
    step = (y1 - y0 - 4) / n
    for i in range(n):
        yy = y0 + 2 + i * step
        d.rounded_rectangle([px(x0 + 3), px(yy + 0.4), px(x1 - 3), px(yy + step - 0.4)], radius=px(0.8),
                            fill=hexc(spines[(i * 3 + 3) % len(spines)]))


def box_piece(canvas, box):
    x0, y0, x1, y1 = box
    shadow(canvas, box, 2.5)
    paste_rrect(canvas, box, 2.5, gradient((10, 10), hexc("#DDAE6C"), hexc("#BF8C4B")), stroke=hexc("#8A5E2C"))
    d = ImageDraw.Draw(canvas)
    my = (y0 + y1) / 2
    d.rectangle([px(x0 + 1), px(my - 2.5), px(x1 - 1), px(my + 2.5)], fill=hexc("#EED39C", 230))
    d.line([(px(x0 + 1), px(my)), (px(x1 - 1), px(my))], fill=hexc("#9C6E35"), width=px(0.6))


def plant(canvas, center, r):
    cx, cy = center
    box = (cx - r, cy - r, cx + r, cy + r)
    shadow(canvas, box, r)
    d = ImageDraw.Draw(canvas)
    d.ellipse([px(v) for v in box], fill=hexc("#C4704A"), outline=hexc("#8C4424"), width=px(1.2))
    for k in range(6):
        a = k * math.pi / 3 + 0.3
        lx, ly = cx + math.cos(a) * r * 0.45, cy + math.sin(a) * r * 0.45
        d.ellipse([px(lx - r * 0.42), px(ly - r * 0.42), px(lx + r * 0.42), px(ly + r * 0.42)], fill=hexc("#5FAE52"))
    d.ellipse([px(cx - r * 0.18), px(cy - r * 0.18), px(cx + r * 0.18), px(cy + r * 0.18)], fill=hexc("#FFE07A"))


def streaks(canvas):
    # 上へ滑らせたソファの下に、白い流線（動いた向きを見せる）。
    d = ImageDraw.Draw(canvas)
    for x, y0, y1 in ((95, 86, 100), (103, 84, 103), (111, 86, 98)):
        d.line([(px(x), px(y0)), (px(x), px(y1))], fill=hexc("#FFFFFF", 220), width=px(2.4))
        d.ellipse([px(x - 1.2), px(y0 - 1.2), px(x + 1.2), px(y0 + 1.2)], fill=hexc("#FFFFFF", 220))
        d.ellipse([px(x - 1.2), px(y1 - 1.2), px(x + 1.2), px(y1 + 1.2)], fill=hexc("#FFFFFF", 220))


def paws(canvas):
    d = ImageDraw.Draw(canvas)
    ink = hexc("#8B6A45", 150)
    for i, x in enumerate((122, 134, 146, 158)):
        y = 108 + (4 if i % 2 else -2)
        d.ellipse([px(x - 2.6), px(y - 2.2), px(x + 2.6), px(y + 2.6)], fill=ink)
        for dx, dy in ((-2.8, -3.4), (-0.9, -4.6), (1.1, -4.6), (3.0, -3.4)):
            # 窓（右）へ向かう足あと: 指は右側に並べる
            d.ellipse([px(x - dy - 0.9 - 0.6), px(y + dx - 0.9), px(x - dy + 0.9 - 0.6), px(y + dx + 0.9)], fill=ink)


def cat(canvas):
    im = Image.open(os.path.join(CATS, "cat_stretch.png")).convert("RGBA")
    w = 74
    h = w * im.height / im.width
    im = im.resize((px(w), px(h)), Image.LANCZOS)
    x, y = 42, 112 - h / 2 - 2
    # 床の影
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([px(x + 6), px(y + h - 9), px(x + w - 4), px(y + h + 1)], fill=(80, 50, 20, 90))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(px(2.5))))
    canvas.alpha_composite(im, (px(x), px(y)))


def main():
    canvas = Image.new("RGBA", (px(W), px(H)))
    floor(canvas)
    window(canvas)
    sofa(canvas, (92, 44, 116, 88))       # 上へ滑らせたソファ（縦）
    bookshelf(canvas, (8, 52, 66, 66))    # 左上の本棚（横）は名前の下に細く
    bookshelf(canvas, (126, 140, 140, 200))  # 右下の本棚（縦）
    box_piece(canvas, (60, 150, 112, 172))   # 段ボール（横）
    plant(canvas, (150, 66), 10)          # 動かない鉢植え
    streaks(canvas)
    paws(canvas)
    cat(canvas)
    canvas.convert("RGB").save(OUT, optimize=True)
    print("wrote", os.path.relpath(OUT, ROOT), canvas.size)


if __name__ == "__main__":
    main()
