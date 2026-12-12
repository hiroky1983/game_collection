#!/usr/bin/env python3
"""「ねこは液体」（#3569）の器の中の猫を、会長の猫（CoreCatArt）の色違いとして書き出す。AI 不使用。

元の絵は `Packages/GameKit/Sources/CoreCatArt/Resources/Cats`（会長の猫・グレーと白のハチワレ・赤い首輪に金の鈴。
出所と利用条件は CoreCatArt と同じ＝docs/design/cat-puzzle-2250/README.md「猫の絵の出所」）。元の絵は変えず、
**グレーの毛だけ**をほかの毛色に塗り替え、白い毛・目・鼻・耳の内側・鈴はそのまま残す。首輪は色違いごとに色を変える
（色が見分けにくい人向けの目印。形の目印＝首輪のチャームはゲームの描画時に重ねる・`CatSortCatArt`）。

塗り替えは「明るさ → 毛色」のグラデーションマップで、灰色らしさ（彩度の低さ）と明るさの重みでなめらかに混ぜる。
しきい値で切らないので、しっぽの縞・輪郭の暗い所に元の灰色のつぶが残らない。

使うポーズはゲームで要る分だけ:
  sleep   … 器の中の猫（寝て丸くなる）。元の絵に描いてある「zz」は消す（そろったときの z はゲームが描く）
  stretch … 注ぐとき（伸びて隣の器へ滑り込む）
  face_normal … 箱入り猫（段ボールから顔を出す）

使い方（書き出したら、ほかの同梱画像と同じく減色しておく）:
  /usr/bin/python3 Scripts/generate-catsort-coats.py [--sheet 一覧画像.png]
  /usr/bin/python3 Scripts/compress-images.py Packages/GameKit/Sources/GameCatSort/Resources/Cats
出力: Packages/GameKit/Sources/GameCatSort/Resources/Cats/catsort_<毛色>_<ポーズ>.png（透明の余白を切り詰める）
"""
import argparse
import colorsys
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Packages/GameKit/Sources/CoreCatArt/Resources/Cats")
OUT = os.path.join(ROOT, "Packages/GameKit/Sources/GameCatSort/Resources/Cats")

POSES = ["sleep", "stretch", "face_normal"]

# 毛色ごとの（いちばん暗い所, 暗い毛, 明るい毛）と首輪の色。名前は Swift の `CatCoat` の case 名と合わせる。
# gray は元の絵の毛色のまま（首輪も元の赤）。
COATS = {
    "gray":    {"fur": None, "collar": None},
    "chatora": {"fur": (0x5A2A08, 0xC06418, 0xF4AA55), "collar": 0x2F6FD8},  # 青
    "kuro":    {"fur": (0x0C0A0E, 0x221F26, 0x4A4652), "collar": 0xF2C21E},  # 黄
    "cream":   {"fur": (0x6E4C2C, 0xD2A066, 0xFAE4BC), "collar": 0x2E9E4A},  # 緑
    "blue":    {"fur": (0x1C2636, 0x56698A, 0x9EB2D0), "collar": 0xEE6FA8},  # ピンク
    "choco":   {"fur": (0x22120A, 0x5C3822, 0xA6744E), "collar": 0x8A4FD0},  # 紫
}

# 首輪の赤を探す範囲（ポーズごと・絵の高さに対する割合）。鼻・口・耳の内側の赤みを塗らないため。
COLLAR_REGION = {"face_normal": (0.74, 1.0)}


def rgb(hex_value):
    return ((hex_value >> 16) & 0xFF, (hex_value >> 8) & 0xFF, hex_value & 0xFF)


def smoothstep(edge0, edge1, x):
    t = min(1.0, max(0.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def gradient(fur, lightness):
    """元の明るさ（0〜1）を毛色に写す。暗い縞・閉じた目の線は暗いまま、明るい毛は明るいままにする。"""
    deep, dark, light = (rgb(c) for c in fur)
    stops = [(0.0, deep), (0.36, dark), (0.70, light), (0.95, lerp(light, (255, 255, 255), 0.55))]
    for (l0, c0), (l1, c1) in zip(stops, stops[1:]):
        if lightness <= l1:
            return lerp(c0, c1, (lightness - l0) / (l1 - l0))
    return stops[-1][1]


def recolor_fur(im, fur):
    px = im.load()
    # 1 回目: 画素ごとの「灰色の毛らしさ」（0〜255）。
    weights = Image.new("L", im.size, 0)
    wp = weights.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            chroma = (max(r, g, b) - min(r, g, b)) / 255
            lightness = (max(r, g, b) + min(r, g, b)) / 510
            # 灰色の毛らしさ: 色みが弱い（元の毛はわずかに暖かい灰色で、色みは 0.18 まで）・白い毛ほど明るくない。
            weight = (1 - smoothstep(0.17, 0.27, chroma)) * (1 - smoothstep(0.80, 0.90, lightness))
            wp[x, y] = round(weight * 255)
    # 近傍の処理: まわりが毛なのに 1 画素だけ色みが強い（減色のディザ）・明るすぎる所も毛として塗る。
    # 耳の内側・目・鼻のようにまとまった所は、まわりも毛ではないので残る。
    median = weights.filter(ImageFilter.MedianFilter(5)).load()
    # 2 回目: 重みで元の色と毛色を混ぜる。
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            weight = max(wp[x, y], median[x, y]) / 255
            if weight <= 0:
                continue
            lightness = (max(r, g, b) + min(r, g, b)) / 510
            target = gradient(fur, lightness)
            c = lerp((r, g, b), target, weight)
            px[x, y] = (round(c[0]), round(c[1]), round(c[2]), a)


def recolor_collar(im, pose, color):
    region = COLLAR_REGION.get(pose)
    if region is None:
        return
    target = rgb(color)
    px = im.load()
    for y in range(int(im.height * region[0]), int(im.height * region[1])):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            if not (h < 0.05 or h > 0.95):
                continue
            weight = smoothstep(0.25, 0.5, s)
            if weight <= 0:
                continue
            # 元の首輪の明るさ（中ほど 0.38）を目安に、暗い所は暗く・つやは白へ寄せる。
            t = l / 0.38
            c = lerp((0, 0, 0), target, t) if t <= 1 else lerp(target, (255, 255, 255), min(1, (t - 1) / 1.4))
            c = lerp((r, g, b), c, weight)
            px[x, y] = (round(c[0]), round(c[1]), round(c[2]), a)


def erase_zz(im):
    """寝ている絵の右上の「zz」（青い字）を消す。字のふちの半透明も 1px 広げて消す。"""
    mask = Image.new("L", im.size, 0)
    mp = mask.load()
    px = im.load()
    for y in range(int(im.height * 0.3)):
        for x in range(int(im.width * 0.6), im.width):
            r, g, b, a = px[x, y]
            if a and b > r + 30:
                mp[x, y] = 255
    mask = mask.filter(ImageFilter.MaxFilter(5))
    mp = mask.load()
    for y in range(im.height):
        for x in range(im.width):
            if mp[x, y]:
                px[x, y] = (0, 0, 0, 0)


def load(pose):
    im = Image.open(os.path.join(SRC, f"cat_{pose}.png")).convert("RGBA")
    if pose == "sleep":
        erase_zz(im)
    return im


def crop(im):
    alpha = im.getchannel("A").point(lambda a: 255 if a > 8 else 0)
    box = alpha.getbbox()
    return im.crop(box) if box else im


def build(coat, pose):
    im = load(pose)
    spec = COATS[coat]
    if spec["fur"]:
        recolor_fur(im, spec["fur"])
    if spec["collar"]:
        recolor_collar(im, pose, spec["collar"])
    return crop(im)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--sheet", help="確認用に全部を並べた一覧画像も書き出す（リポジトリには入れない）")
    args = parser.parse_args()
    os.makedirs(OUT, exist_ok=True)
    images = {}
    for coat in COATS:
        for pose in POSES:
            im = build(coat, pose)
            images[(coat, pose)] = im
            im.save(os.path.join(OUT, f"catsort_{coat}_{pose}.png"), optimize=True)
    if args.sheet:
        cell = 210
        sheet = Image.new("RGBA", (cell * len(POSES), cell * len(COATS)), (255, 248, 236, 255))
        draw = ImageDraw.Draw(sheet)
        for row, coat in enumerate(COATS):
            for col, pose in enumerate(POSES):
                sheet.alpha_composite(images[(coat, pose)], (col * cell + 6, row * cell + 6))
            draw.text((4, row * cell + 196), coat, fill=(0, 0, 0, 255))
        sheet.save(args.sheet)
    print(f"{len(images)} 枚を {os.path.relpath(OUT, ROOT)} に書き出した")


if __name__ == "__main__":
    main()
