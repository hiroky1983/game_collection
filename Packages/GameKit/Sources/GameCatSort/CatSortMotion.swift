import Foundation
import CoreGraphics

/// 注いでいる 1 匹（1 個）の今の段階（`CatSortMotion.phase`）。
enum CatSortPourPhase: Equatable {
    /// まだ移動元で順番を待っている。
    case waiting
    /// 移動元の器の中を、体を縦に伸ばしながら口まで上がる（0〜1）。
    case rise(CGFloat)
    /// 器の外を弧を描いて隣の器へ伸びていく（0〜1。猫は伸びの絵）。
    case arc(CGFloat)
    /// 移動先の器の中へ滑り込む（0〜1）。
    case drop(CGFloat)
    /// 着地してむにっと縮み、収まる（0〜1）。
    case landing(CGFloat)
    /// 収まった。
    case settled
}

/// ねこは液体の演出（注ぐ・跳ぶ・むにっと縮む・そろう）の長さと、経過時間から形を決める純関数（#3569）。
///
/// 盤は Model が一度に確定させる（ルールは触らない）。ここが決めるのは「確定までの間に何を見せるか」だけで、
/// Reduce Motion のときは View がこの途中を飛ばして確定の盤だけを出す。
/// 同じ毛色の猫を何匹かまとめて注ぐときは、1 匹ずつ少し遅らせて、順に続けて流れ込ませる。
enum CatSortMotion {
    /// 1 匹が移動元を出てから移動先に着くまで（秒）。
    static let catTravel: TimeInterval = 0.66 * debugSlowFactor
    /// 続けて流れ込む猫どうしの間隔（秒）。
    static let catStagger: TimeInterval = 0.2 * debugSlowFactor
    /// 着地してむにっと縮んで収まるまで（秒）。
    static let landDuration: TimeInterval = 0.38 * debugSlowFactor
    /// そろったときのきらきら（秒）。
    static let sparkleDuration: TimeInterval = 1.0 * debugSlowFactor
    /// 選んだ器の猫が持ち上がるまで（秒）。
    static let liftDuration: TimeInterval = 0.16
    /// 断ったときの横揺れ（秒）。
    static let shakeDuration: TimeInterval = 0.36
    /// 1 匹の移動のうち、器の中を上がる・器の中へ滑り込むぶんの割合（残りが弧）。
    static let riseShare: CGFloat = 0.2
    static let dropShare: CGFloat = 0.3

    /// `count` 匹（個）が全部移動先に着くまで（秒）。
    static func pourDuration(count: Int) -> TimeInterval {
        catTravel + Double(max(0, count - 1)) * catStagger
    }

    /// 注ぎ始めてから、最後の 1 匹が収まるまで（秒）。
    static func totalDuration(count: Int) -> TimeInterval { pourDuration(count: count) + landDuration }

    /// 注ぎ始めて `elapsed` 秒たったときの、`index` 番目（移動元の一番上が 0）の段階。
    static func phase(index: Int, elapsed: TimeInterval) -> CatSortPourPhase {
        let local = elapsed - Double(index) * catStagger
        guard local >= 0 else { return .waiting }
        if local < catTravel {
            let t = CGFloat(local / catTravel)
            if t < riseShare { return .rise(t / riseShare) }
            if t < 1 - dropShare { return .arc((t - riseShare) / (1 - riseShare - dropShare)) }
            return .drop((t - (1 - dropShare)) / dropShare)
        }
        let land = (local - catTravel) / landDuration
        return land < 1 ? .landing(CGFloat(land)) : .settled
    }

    static func clamp(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }
    static func easeIn(_ x: CGFloat) -> CGFloat { x * x }
    static func easeOut(_ x: CGFloat) -> CGFloat { 1 - (1 - x) * (1 - x) }
    static func easeInOut(_ x: CGFloat) -> CGFloat { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

    /// 弧の途中で体が伸びる割合（真ん中でいちばん伸びる。0 で元の形）。
    static func arcStretch(_ t: CGFloat) -> CGFloat { 0.45 * sin(t * .pi) }
    /// 着地のつぶれ（正なら横に広がって低く、負なら縦に伸びる）。一度むにっとつぶれて、少し戻りすぎてから収まる。
    static func landingSquash(_ s: CGFloat) -> CGFloat { 0.24 * sin(s * .pi * 2.2) * (1 - s) }
    /// 断ったときの横のずれ（pt）。
    static func shake(_ s: CGFloat) -> CGFloat { 7 * sin(s * .pi * 3) * (1 - s) }
}

extension CatSortMotion {
    /// 動作確認用: 起動引数 `-catSortSlowMotion 10` で注ぐ演出をその倍の長さにする（途中のスクショを撮るため・DEBUG だけ）。
    static let debugSlowFactor: Double = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-catSortSlowMotion"), i + 1 < args.count, let factor = Double(args[i + 1]) {
            return max(1, factor)
        }
        #endif
        return 1
    }()
}

extension CatSortMotion {
    /// 最後の 1 手の猫が収まってから、クリアのカードを出すまで（秒）。そろって眠る猫と会長の猫を先に見せる。
    static let clearCardDelay: TimeInterval = 1.6
}
