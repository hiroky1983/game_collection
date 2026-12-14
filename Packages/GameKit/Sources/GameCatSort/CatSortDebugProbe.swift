#if DEBUG
import Foundation

/// 動作確認用: 起動引数 `-catSortProbe a` で、画面にいちばん詰まる盤を出す（「実機サイズで何匹入るか」の確認・DEBUG だけ）。
///
/// a: 4 匹 × 10 器（8 器に猫・空き 2）/ b: 4 匹 × 12 器 / c: 紙袋 6 匹を両方の段に含む 10 器 /
/// d: 型 B の混在 10 器（茶碗〜紙袋）/ e: 本番の上限 8 器で、紙袋を両方の段に含む型 B。
/// 毛色は 6 色しか無いので、8 色ぶん以上の盤は同じ毛色を 2 つの器に分ける（並べ方の確認用で、解けるかは見ない）。
enum CatSortDebugProbe {
    static var board: CatSortBoard? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-catSortProbe"), i + 1 < args.count else { return nil }
        return board(args[i + 1])
    }

    /// `filled` の大きさの器に、毛色を順に回して詰め（器ごとに同じ毛色が続かないよう 1 匹ずつ配る）、空きの器を足す。
    static func make(filled: [Int], empty: [Int]) -> CatSortBoard {
        let coats = CatCoat.allCases
        var cats: [CatCoat] = []
        for (g, capacity) in filled.enumerated() { cats += Array(repeating: coats[g % coats.count], count: capacity) }
        var stacks = Array(repeating: [CatSortItem](), count: filled.count)
        var vessel = 0
        for coat in cats {
            while stacks[vessel].count >= filled[vessel] { vessel = (vessel + 1) % filled.count }
            stacks[vessel].append(.cat(coat))
            vessel = (vessel + 1) % filled.count
        }
        return CatSortBoard(stacks: stacks + empty.map { _ in [] }, capacities: filled + empty)
    }

    static func board(_ name: String) -> CatSortBoard? {
        switch name {
        case "a": make(filled: Array(repeating: 4, count: 8), empty: [4, 4])
        case "b": make(filled: Array(repeating: 4, count: 10), empty: [4, 4])
        case "c": make(filled: [6, 4, 4, 4, 4, 6, 4, 4], empty: [4, 4])
        case "d": make(filled: [6, 5, 4, 3, 2, 6, 5, 4], empty: [4, 4])
        case "e": make(filled: [6, 5, 4, 3, 6, 4], empty: [4, 4])
        default: nil
        }
    }
}

extension CatSortDebugProbe {
    /// 盤の大きさと猫 1 匹の描く幅（pt）を標準出力へ（`simctl launch --console-pty` で読む）。
    static func log(_ layout: CatSortLayout) {
        print(String(format: "CATSORT_PROBE board=%.1fx%.1f rows=%d perRow=%d unit=%.2f catWidth=%.1f charm=%.1f",
                     layout.size.width, layout.size.height, layout.rows, layout.perRow, layout.unit, layout.catWidth,
                     CatSortCatArt.charmDiameter(unit: layout.unit)))
    }
}
#endif
