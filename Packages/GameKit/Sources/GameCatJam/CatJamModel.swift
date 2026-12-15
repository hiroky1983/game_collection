import Foundation
import Observation

/// クリアの★（最短手数と比べる）。最短どおりで ★3、最短 + max(2, 最短の半分) 手までで ★2、それより多いと ★1。
/// （ねこの通り道と同じ決め方）
enum CatJamRating {
    static func stars(moves: Int, minimum: Int) -> Int {
        if moves <= minimum { return 3 }
        if moves <= minimum + max(2, minimum / 2) { return 2 }
        return 1
    }
}

/// 外へ出た猫の、出る直前の置き場所と出た向き（出ていく演出に使う）。`serial` は出た順番。
struct CatJamDeparture: Hashable, Sendable {
    let origin: CatJamCell
    let direction: CatJamDirection
    let serial: Int
}

/// ねこのおでかけ（企画倉庫のデモ）の進行。
///
/// 猫をドラッグで上下左右に滑らせ（何マス動かしても 1 手）、同じ毛色の猫ドアへぴったり当てると外へ出る。全員出たらクリア。
/// 元に戻す・やり直し・ステージの切り替えを持つ。広告・解析の送信・中断データの保存は持たない（モック）。
@MainActor
@Observable
final class CatJamModel {
    private(set) var stage: Int
    private(set) var board: CatJamBoard
    private(set) var moves = 0
    /// 外へ出た猫（猫の番号 → 出たときの様子）。
    private(set) var departures: [Int: CatJamDeparture] = [:]
    /// いちばん最近外へ出た猫（ドアの前のお祝いの演出用）。
    private(set) var lastDeparture: (cat: Int, departure: CatJamDeparture)?
    /// このステージの最短手数（ステージ表の検証済みの値。テストで渡した盤ならその場で解く）。
    private(set) var minimumMoves: Int

    private var initialBoard: CatJamBoard
    private var history: [(board: CatJamBoard, departures: [Int: CatJamDeparture])] = []
    private var departureSerial = 0

    /// `board` はテストで決まった盤から始めるときだけ渡す（ふだんはステージの盤）。
    init(stage: Int = 1, board: CatJamBoard? = nil) {
        let clamped = max(1, min(CatJamStages.count, stage))
        self.stage = clamped
        let start = board ?? CatJamStages.board(clamped)
        self.board = start
        self.initialBoard = start
        self.minimumMoves = board.map { CatJamSolver.minimumMoves($0) ?? 0 } ?? CatJamStages.minimumMoves(clamped)
    }

    var isCleared: Bool { board.isCleared }
    var canUndo: Bool { !history.isEmpty && !isCleared }
    var hasProgressToLose: Bool { moves > 0 && !isCleared }
    var hasNextStage: Bool { stage < CatJamStages.count }
    var stars: Int { CatJamRating.stars(moves: moves, minimum: minimumMoves) }

    // MARK: - 操作

    /// `cat` を `direction` へ `distance` マス滑らせる（ぶつかるまでの距離 + 1 なら外へ出る）。指せない手なら何もしないで false。
    @discardableResult
    func move(_ cat: Int, _ direction: CatJamDirection, distance: Int) -> Bool {
        guard !isCleared, let origin = board.positions.indices.contains(cat) ? board.positions[cat] : nil,
              let next = board.applying(CatJamMove(cat: cat, direction: direction, distance: distance)) else { return false }
        history.append((board, departures))
        if next.positions[cat] == nil {
            // 壁際まで滑ってから出ていく。演出はその壁際の置き場所から外へ動かす。
            departureSerial += 1
            let departure = CatJamDeparture(origin: origin.moved(direction, by: distance - 1), direction: direction,
                                            serial: departureSerial)
            departures[cat] = departure
            lastDeparture = (cat, departure)
        }
        board = next
        moves += 1
        return true
    }

    /// `cat` を `direction` へぶつかるまで滑らせる。そこに合うドアがあれば外へ出る（読み上げの操作用）。
    @discardableResult
    func slideAll(_ cat: Int, _ direction: CatJamDirection) -> Bool {
        guard let grid = board.occupancy(), board.positions.indices.contains(cat), board.positions[cat] != nil else { return false }
        let reach = board.reach(cat, direction, grid: grid)
        if board.exitDoor(cat, direction, grid: grid) != nil {
            return move(cat, direction, distance: reach + 1)
        }
        return reach > 0 && move(cat, direction, distance: reach)
    }

    func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        board = previous.board
        departures = previous.departures
        moves -= 1
        lastDeparture = nil
    }

    /// このステージを最初から。
    func restart() {
        board = initialBoard
        history.removeAll()
        departures.removeAll()
        lastDeparture = nil
        moves = 0
    }

    func startStage(_ newStage: Int) {
        stage = max(1, min(CatJamStages.count, newStage))
        initialBoard = CatJamStages.board(stage)
        minimumMoves = CatJamStages.minimumMoves(stage)
        restart()
    }
}
