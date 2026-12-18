import Foundation

/// 1 面ぶんの問題。盤の文字（`CatSlideBoard.parse` の形）と、ソルバーで確かめた最少手数を持つ。
///
/// 面の表（`CatSlideStages.all`）は `Scripts/catslide/` の生成器が書く。最少手数はテストが毎回ソルバーで照らし合わせる。
struct CatSlideStage: Hashable, Sendable {
    /// 1 始まりの面番号。
    let number: Int
    /// ソルバーで求めた最少手数（★3 の目安）。
    let minimumMoves: Int
    /// ひと休みの面（直前より易しく、続けて解くと気持ちよく進める面）。
    let isRest: Bool
    /// 盤の 6 行。
    let rows: [String]

    var room: CatSlideRoom { CatSlideRoom(stage: number) }

    /// 盤。表はテストで全部読めることを確かめているので、読めなければ壊れた表（空の盤は返さず落とす）。
    var board: CatSlideBoard {
        guard let board = CatSlideBoard.parse(rows) else {
            preconditionFailure("ねこの通り道の \(number) 面が読めない")
        }
        return board
    }

    /// 部屋の最初の面（仕掛けの紹介を出す）か。
    var opensRoom: Bool { room.firstStage == number }
}

extension CatSlideStages {
    static var count: Int { all.count }

    /// `number` の面（範囲外は端に寄せる）。
    static func stage(_ number: Int) -> CatSlideStage {
        all[min(max(number, 1), all.count) - 1]
    }
}

/// ★の数。最少手数ちょうどなら ★3、少しの回り道（最少 + max(2, 最少の半分) 手まで）なら ★2、それ以上は ★1。
enum CatSlideRating {
    static func stars(moves: Int, minimum: Int) -> Int {
        if moves <= minimum { return 3 }
        if moves <= minimum + max(2, minimum / 2) { return 2 }
        return 1
    }
}
