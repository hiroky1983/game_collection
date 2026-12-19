"""stages.json から Swift の面の表を書く。

    python3 Scripts/catslide/emit_swift.py

書き出し先: Packages/GameKit/Sources/GameCatSlide/CatSlideStages.swift
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT = ROOT / "Packages/GameKit/Sources/GameCatSlide/CatSlideStages.swift"


def main() -> None:
    stages = json.loads((HERE / "stages.json").read_text())
    lines = [
        "// このファイルは Scripts/catslide/emit_swift.py が書く。手で直さず、生成器を直して書き直す。",
        "",
        "/// ねこの通り道の全 60 面（20 面ずつ 3 部屋）。最少手数はテストがソルバーで照らし合わせる。",
        "enum CatSlideStages {",
        "    static let all: [CatSlideStage] = [",
    ]
    for i, s in enumerate(stages, start=1):
        rows = ", ".join(f'"{r}"' for r in s["rows"])
        rest = "true" if s.get("rest") else "false"
        lines.append(
            f"        CatSlideStage(number: {i}, minimumMoves: {s['min']}, isRest: {rest}, rows: [{rows}]),"
        )
    lines += ["    ]", "}", ""]
    OUT.write_text("\n".join(lines))
    print(f"wrote {len(stages)} stages -> {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
