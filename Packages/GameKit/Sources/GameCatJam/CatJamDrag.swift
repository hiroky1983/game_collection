import CoreGraphics
import Observation

/// 猫のドラッグの決まり（View から切り離して、テストで確かめる）。長さはすべてマス、速さはマス/秒。
///
/// - 指を動かしている間は、猫は指の位置にそのままついてくる（`follow`）。動ける幅を越えると、ゴムのように
///   少しだけ伸びて止まる（ぶつかった手ごたえ）。
/// - 離したら、指の位置に少しだけ勢いを足した所から一番近いマスに収まる（`resolve`）。
/// - 速く弾いたら（フリック）、その向きへ動けるところまで滑る。合うのれんがあれば外へ出る。
enum CatJamDrag {
    /// `cat` が 1 本の軸に沿って動ける幅。
    struct Room: Equatable, Sendable {
        /// 負の向き（左・上）と正の向き（右・下）へ、ぶつかるまで滑れるマス数。
        var reachLow = 0
        var reachHigh = 0
        /// 滑りきった先に合うのれんがあり、もう 1 歩で外へ出られるか。
        var exitLow = false
        var exitHigh = false
        /// 寝ている猫は動かない（引いてもほとんどついてこない）。
        var isAwake = true
    }

    /// 結果。
    enum Outcome: Equatable, Sendable {
        /// 元の場所へ戻る。
        case stay
        /// 動けない向きへ引いた（ぷるっと揺らす）。
        case bump
        /// `positive`（右・下）か負（左・上）へ `distance` マス。動ける幅 + 1 なら外へ出る。
        case slide(positive: Bool, distance: Int)
    }

    /// 軸を決めるまでに指が動く量（pt）。小さいほど早く猫が指につく。
    static let axisSlop: CGFloat = 3
    /// 決めた軸と直角に、これだけ（マス）大きく動いたら、まだ猫がほとんど動いていなければ軸を選び直す。
    static let axisSwitch: CGFloat = 0.3
    /// 外へ出られる向きへ、壁を越えて頭をのれんへ入れられる深さ。
    static let doorDepth: CGFloat = 0.7
    /// 動ける幅を越えたときに伸びる最大の量（ゴムの手ごたえ）。
    static let stretch: CGFloat = 0.16
    /// フリックとみなす速さ（マス/秒）と、そのとき指が少なくとも動いている量。
    static let flickSpeed: CGFloat = 7
    static let flickTravel: CGFloat = 0.12
    /// 離した瞬間の勢いを足す時間（秒）。ゆっくり離したときに、動かしていた向きへ少しだけ寄せる。
    static let momentum: CGFloat = 0.08
    /// 勢いで寄せる量の上限（マス）。少し触れただけの速い動きで猫が大きく動かないように。
    static let momentumCap: CGFloat = 0.4
    /// のれんの前で離したとき、壁を越えてこれだけ入れていれば外へ出す。
    static let exitDepth: CGFloat = 0.3
    /// 動けない向きへこれだけ引いたら、ぶつかった合図を出す。
    static let bumpPull: CGFloat = 0.35

    /// 指が `pulled` マス動いたときの、猫のずれ（マス）。
    static func follow(_ pulled: CGFloat, room: Room) -> CGFloat {
        guard room.isAwake else { return rubber(pulled) }
        let low = -(CGFloat(room.reachLow) + (room.exitLow ? doorDepth : 0))
        let high = CGFloat(room.reachHigh) + (room.exitHigh ? doorDepth : 0)
        if pulled > high { return high + rubber(pulled - high) }
        if pulled < low { return low + rubber(pulled - low) }
        return pulled
    }

    /// 動ける幅の外の伸び（はじめは指と同じ速さで、だんだん重くなって `stretch` で止まる）。
    static func rubber(_ over: CGFloat) -> CGFloat {
        let size = abs(over)
        let eased = size * stretch / (size + stretch)
        return over < 0 ? -eased : eased
    }

    /// 指を離したときの手。`pulled` は指の動いた量、`velocity` は離した瞬間の速さ（どちらも軸に沿って・正が右・下）。
    static func resolve(pulled: CGFloat, velocity: CGFloat, room: Room) -> Outcome {
        guard room.isAwake else {
            return abs(pulled) >= bumpPull || abs(velocity) >= flickSpeed ? .bump : .stay
        }
        // フリック: 速く弾いた向きへ、動けるところまで（のれんがあれば外まで）。
        if abs(velocity) >= flickSpeed, pulled * velocity >= 0, abs(pulled) >= flickTravel {
            return slideAll(positive: velocity > 0, room: room)
        }
        let landing = pulled + min(max(velocity * momentum, -momentumCap), momentumCap)
        if room.exitHigh, landing > CGFloat(room.reachHigh) + exitDepth { return .slide(positive: true, distance: room.reachHigh + 1) }
        if room.exitLow, landing < -(CGFloat(room.reachLow) + exitDepth) { return .slide(positive: false, distance: room.reachLow + 1) }
        let steps = min(max(Int(landing.rounded()), -room.reachLow), room.reachHigh)
        if steps > 0 { return .slide(positive: true, distance: steps) }
        if steps < 0 { return .slide(positive: false, distance: -steps) }
        // 動けない向きへ引いた。
        if pulled >= bumpPull, room.reachHigh == 0 { return .bump }
        if pulled <= -bumpPull, room.reachLow == 0 { return .bump }
        return .stay
    }

    private static func slideAll(positive: Bool, room: Room) -> Outcome {
        let reach = positive ? room.reachHigh : room.reachLow
        let exits = positive ? room.exitHigh : room.exitLow
        if exits { return .slide(positive: positive, distance: reach + 1) }
        return reach > 0 ? .slide(positive: positive, distance: reach) : .bump
    }

    /// 指の動き（pt）から軸を選ぶ。まだ決めきれないほど小さければ nil。
    static func axis(for translation: CGSize) -> CatJamAxis? {
        let w = abs(translation.width), h = abs(translation.height)
        guard max(w, h) >= axisSlop else { return nil }
        return w >= h ? .horizontal : .vertical
    }

    /// 直角の向きへ、指がこれだけ（マス）動いたら曲がる。
    static let turnAcross: CGFloat = 0.25
    /// のれんの前（外へ出られる壁ぎわ）では、曲がるのに直角へこれだけ（マス）要る。外へ出そうとした指のぶれで曲がらない
    /// （会長 2026-12-20: 外に出すアクションが縦横のアクションに阻まれて出しにくい）。
    static let exitTurnAcross: CGFloat = 0.5
    /// 壁を越えてのれんへこれだけ（マス）頭を入れたら、外へ出す手と決めて、もう曲がらない。
    static let exitCommit: CGFloat = 0.1
    /// 曲がった後、新しい軸へこれだけ（マス）動かす間に、猫を曲がった先の列（行）へなめらかに寄せる。
    static let settle: CGFloat = 0.35

    /// いまの軸のまま続けるか。猫がほとんど動いていない（`along` が小さい）うちに、直角の向きへ大きく動いたら選び直す。
    static func shouldSwitchAxis(along: CGFloat, across: CGFloat) -> Bool {
        turn(along: along, across: across, room: Room(reachLow: 0, reachHigh: 0)) == 0
    }

    /// つかんだまま向きを変えたか（横に動かしてから縦へ、など）。曲がるなら、いまの軸で先に進めておくマス数
    /// （0 なら、その場で軸だけ選び直す）を返す。曲がらないなら nil。
    ///
    /// 猫がマスの真ん中にいなくても、指が直角へ `turnAcross` より大きく、しかもいまの軸の半端なずれより大きく
    /// 動いたら、一番近いマスで曲がる（端まで引いて指が行き過ぎていても、その端で曲がれる）。`canTurn(マス数, 正の向きか)` は、そのマスから直角のその向きへ動けるか
    /// （動けない所では曲がらず、いまの軸のまま指についていく）。
    static func turn(along: CGFloat, across: CGFloat, room: Room,
                     canTurn: (Int, Bool) -> Bool = { _, _ in true }) -> Int? {
        let cellIndex = min(max(Int(along.rounded()), -room.reachLow), room.reachHigh)
        // ぶつかる所を越えて引いていても、猫はぶつかった所にいる（越えた分は数えない）。
        let pressed = min(max(along, -CGFloat(room.reachLow)), CGFloat(room.reachHigh))
        let offCell = abs(pressed - CGFloat(cellIndex))
        // のれんへ頭を入れている間は、外へ出す手。曲がらない。
        let intoHigh = room.exitHigh ? along - CGFloat(room.reachHigh) : -.infinity
        let intoLow = room.exitLow ? -along - CGFloat(room.reachLow) : -.infinity
        guard max(intoHigh, intoLow) < exitCommit else { return nil }
        // のれんの前の壁ぎわでは、はっきり直角へ動かしたときだけ曲がる。
        // （出口の前からつかんだ `reach == 0` の `along == 0` も壁ぎわに含める）
        let atDoor = (room.exitHigh && cellIndex == room.reachHigh && along >= 0)
            || (room.exitLow && cellIndex == -room.reachLow && along <= 0)
        let needed = atDoor ? exitTurnAcross : turnAcross
        guard abs(across) > needed, abs(across) > offCell else { return nil }
        guard canTurn(cellIndex, across > 0) else { return nil }
        return cellIndex
    }

    /// つかんでから離すまでの道のり。軸ごとの区間（正が右・下のマス数）を並べ、同じ軸が続いたら 1 つにまとめる
    /// （行って戻っただけなら消える）。**離すまで盤は動かさず**、離したときにまとめて指す（1 区間が 1 手）。
    struct Path: Equatable, Sendable {
        struct Leg: Equatable, Sendable {
            var axis: CatJamAxis
            var steps: Int

            var direction: CatJamDirection {
                axis == .horizontal ? (steps > 0 ? .right : .left) : (steps > 0 ? .down : .up)
            }
        }

        private(set) var legs: [Leg] = []

        mutating func append(_ axis: CatJamAxis, _ steps: Int) {
            guard steps != 0 else { return }
            if let last = legs.last, last.axis == axis {
                legs.removeLast()
                let sum = last.steps + steps
                if sum != 0 { legs.append(Leg(axis: axis, steps: sum)) }
            } else {
                legs.append(Leg(axis: axis, steps: steps))
            }
        }

        /// 区間を全部足した、横と縦のマス数。
        var columns: Int { legs.filter { $0.axis == .horizontal }.reduce(0) { $0 + $1.steps } }
        var rows: Int { legs.filter { $0.axis == .vertical }.reduce(0) { $0 + $1.steps } }

        func moves(cat: Int) -> [CatJamMove] {
            legs.map { CatJamMove(cat: cat, direction: $0.direction, distance: abs($0.steps)) }
        }

        /// `board` に区間を順に指した盤。指せない区間があれば nil。
        func applied(to board: CatJamBoard, cat: Int) -> CatJamBoard? {
            var board = board
            for move in moves(cat: cat) {
                guard let next = board.applying(move) else { return nil }
                board = next
            }
            return board
        }
    }
}

/// ドラッグ中の猫と、そのずれ。**指の動きは `offset` にだけ入れ、盤の本体からは読まない**
/// （盤全体が指の動きのたびに描き直されてカクつくのを防ぐ。ソリティアの #521 と同じ作り）。
/// 曲がり角でも本物の盤は動かさず、道のりだけを覚えておく（途中で盤を描き直さないので、曲がってもカクつかない）。
@MainActor @Observable
final class CatJamDragState {
    /// つかんでいる猫（つかんだ・離した瞬間にだけ変わる）。
    var cat: Int?
    /// 猫のずれ（pt）。ずらす小さなビュー（`CatJamDragShift`）だけが読む。
    var offset: CGSize = .zero
    /// 決めた軸と、いまの区間の起点で数えた動ける幅（毎フレーム数え直さない）。
    @ObservationIgnored var axis: CatJamAxis?
    @ObservationIgnored var rooms: [CatJamAxis: CatJamDrag.Room] = [:]
    /// つかんだときの盤と、そこから道のり（`path`）を指した盤。離すまで本物の盤は動かさない。
    @ObservationIgnored var start: CatJamBoard?
    @ObservationIgnored var board: CatJamBoard?
    @ObservationIgnored var path = CatJamDrag.Path()
    /// いまの区間の起点の指の動き（pt）。以後の指の動きはここから数える。
    @ObservationIgnored var base: CGSize = .zero
    /// 曲がった瞬間の、猫の絵と曲がった先のマスとのずれ（pt）。新しい軸へ動かす間に `fade` で消していく。
    @ObservationIgnored var residual: CGSize = .zero
    @ObservationIgnored var fade: CGFloat = 1
    @ObservationIgnored var fadeFrom: CGFloat = 0
    /// 最後に受けた指の動き（pt）。つかんでいる間に盤が変わったとき（「戻す」など）、ここから数え直す。
    @ObservationIgnored var lastTranslation: CGSize = .zero

    func reset() {
        cat = nil
        offset = .zero
        axis = nil
        rooms = [:]
        start = nil
        board = nil
        path = CatJamDrag.Path()
        base = .zero
        residual = .zero
        fade = 1
        fadeFrom = 0
        lastTranslation = .zero
    }
}
