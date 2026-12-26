import Foundation

/// ねこの通り道の中断データ。面・置き場所・戻すための履歴・手数・経過秒・使ったヒントを持つ。
/// **1 手も動かしていない盤と解き終えた盤は保存しない**（開いただけの盤を「続き」にしない・#1847）。
public struct CatSlideSnapshot: Codable, Equatable, Sendable {
    public var stage: Int
    public var positions: [Int]
    /// 「戻す」で戻る置き場所の並び（古い順）。おそうじロボは逆向きに進めないので、手ではなく置き場所を持つ。
    public var history: [[Int]]
    public var moves: Int
    public var elapsedSeconds: Int
    public var hintsUsed: Int
    /// この面で広告から足したヒントの残り。
    public var adHints: Int

    public init(stage: Int, positions: [Int], history: [[Int]], moves: Int, elapsedSeconds: Int,
                hintsUsed: Int, adHints: Int) {
        self.stage = stage
        self.positions = positions
        self.history = history
        self.moves = moves
        self.elapsedSeconds = elapsedSeconds
        self.hintsUsed = hintsUsed
        self.adHints = adHints
    }

    /// 復元した盤。面が無い・形が合わない・解けている・1 手も動かしていないなら nil。
    var restoredBoard: CatSlideBoard? {
        guard (1...CatSlideStages.count).contains(stage), moves > 0 else { return nil }
        let start = CatSlideStages.stage(stage).board
        guard let board = start.with(positions: positions), !board.isSolved else { return nil }
        // 履歴も全部その面の正しい盤であること（壊れていたら「戻す」で崩れるので、続きにしない）。
        guard history.allSatisfy({ start.with(positions: $0) != nil }) else { return nil }
        return board
    }

    /// 続きから再開できるか。`CatSlideModel.init` と `CatSlideModule.hasResumableSnapshot` が同じ判定を使う。
    public static func isResumable(_ snap: CatSlideSnapshot) -> Bool {
        snap.restoredBoard != nil
    }
}
