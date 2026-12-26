#!/usr/bin/env python3
"""「ねこのおでかけ」（#3569）の猫を、会長の猫（CoreCatArt）の色違いとして書き出す。AI 不使用。

元の絵は `Packages/GameKit/Sources/CoreCatArt/Resources/Cats`（会長の猫・グレーと白のハチワレ・赤い首輪に金の鈴。
出所と利用条件は CoreCatArt と同じ＝docs/design/cat-puzzle-2250/README.md「猫の絵の出所」）。元の絵は変えず、
**グレーの毛だけ**をほかの毛色に塗り替え、白い毛・目・鼻・耳の内側・首輪・鈴はそのまま残す
（色が見分けにくい人向けの形の目印＝首輪のチャームはゲームの描画時に重ねる・`CatJamCharm`）。

塗り替えは「明るさ → 毛色」のグラデーションマップで、灰色らしさ（彩度の低さ）と明るさの重みでなめらかに混ぜる。
しきい値で切らないので、しっぽの縞・輪郭の暗い所に元の灰色のつぶが残らない。

使うポーズはゲームで要る分だけ:
  sleep      … 部屋の中の猫（座布団の上で丸くなる）。元の絵に描いてある「zz」は消す（ぐっすり猫の zz はゲームが描く）
  stretch    … のれんをくぐってお庭を歩いて去る猫（右向き。左へ去るときは描画で反転）
  sit_front  … 子ねこ（1 マスの猫は座って前を向く）
  sit_side   … クリアのあと、お庭でひなたぼっこする猫

使い方（書き出したら、ほかの同梱画像と同じく減色しておく）:
  /usr/bin/python3 Scripts/generate-catjam-coats.py [--sheet 一覧画像.png]
  /usr/bin/python3 Scripts/compress-images.py Packages/GameKit/Sources/GameCatJam/Resources/Cats
出力: Packages/GameKit/Sources/GameCatJam/Resources/Cats/catjam_<毛色>_<ポーズ>.png（透明の余白を切り詰める）
"""
import argparse
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Packages/GameKit/Sources/CoreCatArt/Resources/Cats")
OUT = os.path.join(ROOT, "Packages/GameKit/Sources/GameCatJam/Resources/Cats")

POSES = ["sleep", "stretch", "sit_front", "sit_side"]

# 毛色ごとの（いちばん暗い所, 暗い毛, 明るい毛）。名前は Swift の `CatJamCoat` の case 名と合わせる。
# 2026-12-26 会長「ペンキに落ちた猫たちの汚れを落とす」コンセプトへ変更: くすんだ色をやめ、ペンキの 6 色
# （赤・紫・黄・緑・オレンジ・青。蛍光までは行かない明るい色）にした。gray も赤に塗る。首輪は元の赤のまま。
# 小さなマスでも一目で分かるよう、色合い（黄・橙・緑・青）と明るさ（黒・灰）をはっきり離す（会長 2026-12-19
# 「色の見分けがつきにくい」→ ビルド 46 でも「色が似てて分からんやつある」）。桜色は茶トラの橙と並ぶと
# 見分けにくいので緑（ミント）にした。choco・cream の case 名は盤のデータに合わせてそのまま。
COATS = {
    "gray":    (0x7A0E12, 0xE8413C, 0xFF9A8F),
    "kuro":    (0x3A1466, 0x9B5BD9, 0xD2B0FF),
    "cream":   (0x7A5A00, 0xFFC928, 0xFFF08A),
    "choco":   (0x0E5A26, 0x3CC060, 0xA8EFB6),
    "chatora": (0x7A2E00, 0xFF8A1F, 0xFFC27A),
    "blue":    (0x0A2A80, 0x3B7BF0, 0xA6C6FF),
}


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
    fur = COATS[coat]
    if fur:
        recolor_fur(im, fur)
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
            im.save(os.path.join(OUT, f"catjam_{coat}_{pose}.png"), optimize=True)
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
