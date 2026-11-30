import Foundation

/// のびーるねこの 10 ステージ（易→難）。
///
/// 盤は自前の生成器（家具・猫・おやつをランダムに置く）で作った候補から、`CatSnakeSolver` で解けることを確かめ、
/// 「近いおやつから素直に食べる人」の詰み率（易: 0〜2 割 → 難: 9 割以上）で並べて選んだもの。
/// `solution` は幅優先探索で求めた最短手順（U 上・D 下・L 左・R 右）。テストで全ステージを解き直し、手順も再生して確かめる。
enum CatSnakeStageBank {
    struct Entry: Sendable {
        let rows: [String]
        let solution: String
    }

    static var stageCount: Int { entries.count }

    /// 1 始まり。範囲外は端に寄せる。
    static func entry(_ stage: Int) -> Entry {
        entries[max(1, min(entries.count, stage)) - 1]
    }

    /// 部屋の名前（ステージの見出し）。言語の切り替えに追従するよう、表から毎回引く。
    static func roomName(_ stage: Int) -> String {
        switch max(1, min(entries.count, stage)) {
        case 1: tr("玄関")
        case 2: tr("廊下")
        case 3: tr("台所")
        case 4: tr("居間")
        case 5: tr("和室")
        case 6: tr("書斎")
        case 7: tr("縁側")
        case 8: tr("物置")
        case 9: tr("寝室")
        default: tr("屋根裏")
        }
    }

    static func stage(_ stage: Int) -> CatSnakeStage {
        // 盤の形はテスト（全ステージの読み込み）で固定しているので、ここで崩れることはない。
        CatSnakeStage(rows: entry(stage).rows)!
    }

    static let entries: [Entry] = [
        Entry(rows: [
            "...#..",
            "...#.#",
            "p..#..",
            "#...C.",
            "o...B.",
            "..o.A.",
        ], solution: "LLLLURUUL"),
        Entry(rows: [
            "BC....",
            "A..##.",
            "....po",
            ".o.#..",
            "...#p.",
            "...#..",
        ], solution: "DDRURRRRDDL"),
        Entry(rows: [
            ".o....",
            "....#.",
            "o...#.",
            ".o..#.",
            "A.##p.",
            "BC#..o",
        ], solution: "URULUURRRRRDDDDDLU"),
        Entry(rows: [
            ".pp....",
            ".....#p",
            "..#..##",
            ".##....",
            "...C...",
            "p.oB..#",
            ".#.A.p.",
        ], solution: "RRULLLLLUUUUURRRRRRD"),
        Entry(rows: [
            "....#..",
            "o...#.o",
            "..o.#.#",
            ".##...#",
            "...o..o",
            "p..D##.",
            "..oCBA.",
        ], solution: "RUULLLDDLULLUUUURDRRDRRUUR"),
        Entry(rows: [
            "..#...o",
            "..o.BA.",
            "..##CD.",
            "o#p#o..",
            "po...#.",
            "....#..",
            "p...##.",
        ], solution: "URDDDLLUULLLDLDDDDRUURU"),
        Entry(rows: [
            "p.o..o..",
            ".#.o....",
            ".#..op..",
            ".#......",
            "#####..#",
            "##...pp.",
            "...D....",
            "...CBA..",
        ], solution: "UURUUUUULDDLULULLL"),
        Entry(rows: [
            "....p#..",
            "o..o....",
            "..D.p###",
            "..C.p...",
            "..BA.o..",
            "###..#.#",
            ".....o..",
            "#..o#.o#",
        ], solution: "UUULLLURRRRDDDDRRDDDLULLD"),
        Entry(rows: [
            "pp.o...##",
            ".p..###..",
            "...#.....",
            ".........",
            "....#....",
            "o.#p#..AD",
            ".#..o..BC",
            "..#..p.#.",
            ".o#.p..#.",
        ], solution: "LDDLDLUULUUULUURULLLDRDDDDLDDDR"),
        Entry(rows: [
            "CBA..o...",
            "D...##.#.",
            "pp.....#.",
            ".....#...",
            ".....#pp#",
            ".....#.#o",
            "#..o.#.p.",
            "#..##o...",
            "...##p..p",
        ], solution: "DDLLDDDRDRRUUUUUURRRDDDRDLDDDLDRRRULURU"),
    ]
}
