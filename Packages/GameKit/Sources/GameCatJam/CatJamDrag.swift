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

    /// 曲がり角とみなす、マスの真ん中からのずれ（マス）。猫がマスにほぼ収まっているときだけ曲がれる。
    static let turnSnap: CGFloat = 0.35

    /// いまの軸のまま続けるか。猫がほとんど動いていない（`along` が小さい）うちに、直角の向きへ大きく動いたら選び直す。
    static func shouldSwitchAxis(along: CGFloat, across: CGFloat) -> Bool {
        turn(along: along, across: across, room: Room(reachLow: 0, reachHigh: 0)) == 0
    }

    /// つかんだまま向きを変えたか（縦に動かしてから横へ、など）。曲がるなら、いまの軸で先に進めておくマス数
    /// （0 なら、その場で軸だけ選び直す）を返す。曲がらないなら nil。
    ///
    /// 猫がどこかのマスにほぼ収まっていて（`turnSnap` 以内）、直角の向きへはっきり動いたら曲がる。
    /// 指が角を描くように動かしたとき、猫もその角で曲がってついてくる。
    static func turn(along: CGFloat, across: CGFloat, room: Room) -> Int? {
        let cellIndex = min(max(Int(along.rounded()), -room.reachLow), room.reachHigh)
        let offCell = abs(along - CGFloat(cellIndex))
        guard offCell < turnSnap, abs(across) > axisSwitch, abs(across) > offCell * 2 else { return nil }
        return cellIndex
    }
}

/// ドラッグ中の猫と、そのずれ。**指の動きは `offset` にだけ入れ、盤の本体からは読まない**
/// （盤全体が指の動きのたびに描き直されてカクつくのを防ぐ。ソリティアの #521 と同じ作り）。
@MainActor @Observable
final class CatJamDragState {
    /// つかんでいる猫（つかんだ・離した瞬間にだけ変わる）。
    var cat: Int?
    /// 猫のずれ（pt）。ずらす小さなビュー（`CatJamDragShift`）だけが読む。
    var offset: CGSize = .zero
    /// 決めた軸と、つかんだときに数えた動ける幅（毎フレーム数え直さない）。
    @ObservationIgnored var axis: CatJamAxis?
    @ObservationIgnored var rooms: [CatJamAxis: CatJamDrag.Room] = [:]
    /// 曲がり角で先に進めた分の指の動き（pt）。以後の指の動きはここから数える。
    @ObservationIgnored var base: CGSize = .zero
    /// 最後に受けた指の動き（pt）。つかんでいる間に盤が変わったとき（「戻す」など）、ここから数え直す。
    @ObservationIgnored var lastTranslation: CGSize = .zero
    /// この猫をつかんでいる間に、ドラッグ自身が進めた手の数を数えた後の、盤の手数。
    @ObservationIgnored var expectedMoves: Int?

    func reset() {
        cat = nil
        offset = .zero
        axis = nil
        rooms = [:]
        base = .zero
        lastTranslation = .zero
        expectedMoves = nil
    }
}
