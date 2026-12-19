import Foundation

/// ねこのおでかけの中断データ。面・猫の置き場所・戻すための履歴・手数・経過秒・使ったヒントを持つ。
/// **1 手も動かしていない盤と解き終えた盤は保存しない**（開いただけの盤を「続き」にしない・#1847）。
///
/// 置き場所は猫ごとのマスの番号（行 × 幅 + 列）で、外へ出た猫は -1。盤全体の手数（ぐっすり猫が起きる判定）は
/// いつも手数と同じなので持たない（「戻す」で 1 手ずつ戻る）。
public struct CatJamSnapshot: Codable, Equatable, Sendable {
    public var stage: Int
    public var positions: [Int]
    /// 「戻す」で戻る置き場所の並び（古い順。i 番目は i 手目を指す前）。
    public var history: [[Int]]
    public var moves: Int
    public var elapsedSeconds: Int
    public var hintsUsed: Int
    /// この面で広告から足したヒントの残り。
    public var adHints: Int
    /// 保存したときの盤の目印（`CatJamStage.fingerprint`）。面の表を作り直して同じ番号の盤が替わったら合わないので、
    /// 古い続きを別の盤に当てはめない。目印の無い古い中断データ（表を作り直す前のもの）も続きにしない。
    public var boardID: UInt64?

    public init(stage: Int, positions: [Int], history: [[Int]], moves: Int, elapsedSeconds: Int,
                hintsUsed: Int, adHints: Int, boardID: UInt64? = nil) {
        self.boardID = boardID ?? CatJamStages.all.first { $0.number == stage }?.fingerprint
        self.stage = stage
        self.positions = positions
        self.history = history
        self.moves = moves
        self.elapsedSeconds = elapsedSeconds
        self.hintsUsed = hintsUsed
        self.adHints = adHints
    }

    /// 番号の並びを、面の最初の盤に当てはめた盤（形が合わなければ nil）。
    static func board(_ start: CatJamBoard, positions: [Int], turn: Int) -> CatJamBoard? {
        let cells = positions.map { value -> CatJamCell? in
            value < 0 ? nil : CatJamCell(row: value / start.width, column: value % start.width)
        }
        guard positions.allSatisfy({ $0 >= -1 && $0 < start.width * start.height }) else { return nil }
        return start.with(positions: cells, turn: turn)
    }

    static func encode(_ board: CatJamBoard) -> [Int] {
        board.positions.map { $0.map { $0.row * board.width + $0.column } ?? -1 }
    }

    /// 復元した盤。面が無い・形が合わない・解けている・1 手も動かしていない・制限時間を使い切っているなら nil。
    var restoredBoard: CatJamBoard? {
        guard (1...CatJamStages.count).contains(stage), moves > 0, history.count == moves else { return nil }
        let spec = CatJamStages.stage(stage)
        guard boardID == spec.fingerprint, elapsedSeconds < spec.timeLimit else { return nil }
        let start = spec.board
        guard let board = Self.board(start, positions: positions, turn: moves), !board.isCleared else { return nil }
        // 履歴も全部その面の正しい盤であること（壊れていたら「戻す」で崩れるので、続きにしない）。
        for (turn, entry) in history.enumerated() where Self.board(start, positions: entry, turn: turn) == nil {
            return nil
        }
        return board
    }

    /// 続きから再開できるか。`CatJamModel.init` と `CatJamModule.hasResumableSnapshot` が同じ判定を使う。
    public static func isResumable(_ snap: CatJamSnapshot) -> Bool {
        snap.restoredBoard != nil
    }
}
