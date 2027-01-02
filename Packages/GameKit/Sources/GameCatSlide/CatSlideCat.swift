import SwiftUI
import Core
import CoreCatArt

/// 猫の様子。盤の上の猫（`CatSlideCatPiece`）と外の景色（`CatSlideOutsideScene`）が同じ絵を使う。
enum CatSlideCatMood: Equatable {
    /// 待っている間。座布団で丸くなって寝息を立てる。
    case dozing
    /// 当たった・ふさがれた。顔を上げてのぞく。
    case peeking
    /// 窓辺に着いた。伸びをする。
    case stretching
    /// 窓から外へ歩いて出る。
    case walking
}

/// 会長の猫（横 2 マス）。座布団に載せ、様子に合わせて絵と動きを替える。
///
/// 絵は会長の猫の絵（`CatArt`）だけを使い、寝息・のぞき・歩く揺れはコードで動かす。
/// Reduce Motion では揺らさず、絵だけを替える。
struct CatSlideCatPiece: View {
    let mood: CatSlideCatMood
    let cell: CGFloat
    let basking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if mood != .walking {
                cushion
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                catImage
                    .scaleEffect(x: 1, y: breathing(t), anchor: .bottom)
                    .offset(y: bob(t))
                    .rotationEffect(.degrees(sway(t)), anchor: .bottom)
            }
            .padding(.horizontal, cell * 0.06)
            .padding(.vertical, mood == .peeking ? 0 : cell * 0.04)
        }
        .accessibilityHidden(true)
    }

    private var cushion: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .fill(basking ? Color(hex: 0xFFE7A0) : Color(hex: 0xF6D9E0))
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .strokeBorder(basking ? Color(hex: 0xF0B940) : Color(hex: 0xD98AA0),
                              style: StrokeStyle(lineWidth: max(1.5, cell * 0.05), dash: [cell * 0.1, cell * 0.06]))
                .padding(cell * 0.05)
        }
        .padding(.vertical, cell * 0.1)
    }

    private var catImage: some View {
        CatArt.image(pose)
    }

    private var pose: CatArt.Pose {
        switch mood {
        case .dozing: .sleep
        case .peeking: .faceWow
        case .stretching: .stretch
        case .walking: .stretch
        }
    }

    // MARK: - 動き（時刻から計算する。Reduce Motion では止まる）

    /// 寝息（ゆっくり膨らむ）。
    private func breathing(_ t: TimeInterval) -> CGFloat {
        guard !reduceMotion, mood == .dozing else { return 1 }
        return 1 + 0.035 * CGFloat(sin(t * 2 * .pi / 2.6))
    }

    /// 上下の揺れ。歩くときは足取りに合わせて小さく弾む。のぞくときは一度だけ跳ねる（View の側で替える）。
    private func bob(_ t: TimeInterval) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch mood {
        case .walking: return -abs(CGFloat(sin(t * 2 * .pi * 2.2))) * cell * 0.09
        case .peeking: return -abs(CGFloat(sin(t * 2 * .pi * 3))) * cell * 0.05
        default: return 0
        }
    }

    private func sway(_ t: TimeInterval) -> Double {
        guard !reduceMotion, mood == .walking else { return 0 }
        return 3 * sin(t * 2 * .pi * 2.2)
    }
}

/// 窓から出た猫が、外の景色を歩いて去っていく場面（クリアの演出）。盤と同じ大きさで盤の上に重ねる。
///
/// 左の家の窓から出て → 真ん中で座って振り返り（家の方を見る）→ 右へ歩いて画面の外へ。
/// 時刻から位置を計算するので、途中で描き直されても動きは途切れない。タップで飛ばせる。
struct CatSlideOutsideScene: View {
    let room: CatSlideRoom
    let start: Date
    /// 歩いて去りきった（またはタップで飛ばした）。
    let onFinished: () -> Void

    /// 場面の長さ（秒）。前半の歩き・振り返り・後半の歩き。
    static let walkIn: TimeInterval = 1.3
    static let lookBack: TimeInterval = 0.9
    static let walkOut: TimeInterval = 1.4
    static var duration: TimeInterval { walkIn + lookBack + walkOut }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let ground = size.height * 0.68
            let catWidth = min(size.width * 0.3, size.height * 0.42)
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                let state = Self.catState(elapsed: elapsed)
                ZStack(alignment: .topLeading) {
                    scenery(size: size, ground: ground, elapsed: elapsed)
                    CatArt.image(state.sitting ? .sitSide : .stretch)
                        .frame(width: catWidth, height: catWidth * 0.8)
                        .offset(y: state.sitting ? 0 : -abs(CGFloat(sin(elapsed * 2 * .pi * 2.2))) * catWidth * 0.06)
                        .rotationEffect(.degrees(state.sitting ? 0 : 3 * sin(elapsed * 2 * .pi * 2.2)), anchor: .bottom)
                        .position(x: -catWidth * 0.2 + state.progress * (size.width + catWidth * 0.9),
                                  y: ground - catWidth * 0.32)
                    // 振り返ったときのハート。
                    if state.sitting {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Color(hex: 0xF27C93))
                            .font(.system(size: catWidth * 0.18)) // fixed-size: 絵の一部（猫の大きさに合わせる）
                            .offset(y: -CGFloat(min(1, (elapsed - Self.walkIn) / Self.lookBack)) * catWidth * 0.2)
                            .opacity(1 - min(1, max(0, (elapsed - Self.walkIn - Self.lookBack * 0.5) / (Self.lookBack * 0.5))))
                            .position(x: -catWidth * 0.2 + state.progress * (size.width + catWidth * 0.9) - catWidth * 0.1,
                                      y: ground - catWidth * 0.85)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { onFinished() }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            guard !Task.isCancelled else { return }
            onFinished()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ねこが窓から外へ出て、歩いていった"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(tr("ダブルタップで先へ進みます"))
    }

    /// 経過秒から、猫の進み具合（0 = 窓・1 = 画面の右の外）と座っているかを出す。
    static func catState(elapsed: TimeInterval) -> (progress: CGFloat, sitting: Bool) {
        let middle: CGFloat = 0.45
        if elapsed < walkIn {
            let ratio = max(0, elapsed / walkIn)
            return (middle * CGFloat(easeOut(ratio)), false)
        }
        if elapsed < walkIn + lookBack {
            return (middle, true)
        }
        let ratio = min(1, (elapsed - walkIn - lookBack) / walkOut)
        return (middle + (1 - middle) * CGFloat(easeIn(ratio)), false)
    }

    private static func easeOut(_ x: Double) -> Double { 1 - (1 - x) * (1 - x) }
    private static func easeIn(_ x: Double) -> Double { x * x }

    // MARK: - 景色（空・お日さま・雲・丘・柵・草・左の家の壁と窓）

    private func scenery(size: CGSize, ground: CGFloat, elapsed: TimeInterval) -> some View {
        let outside = room.outside
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: [outside.sky, outside.horizon], startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xFFF2A8), Color(hex: 0xFFC94A)], center: .center, startRadius: 0, endRadius: size.height * 0.1))
                .frame(width: size.height * 0.2, height: size.height * 0.2)
                .shadow(color: Color(hex: 0xFFD45C).opacity(0.8), radius: size.height * 0.05)
                .position(x: size.width * 0.8, y: size.height * 0.16)
            cloud(width: size.width * 0.22)
                .position(x: size.width * (0.3 + 0.02 * CGFloat(elapsed)), y: size.height * 0.14)
            cloud(width: size.width * 0.16)
                .position(x: size.width * (0.62 + 0.015 * CGFloat(elapsed)), y: size.height * 0.26)
            // 遠くの丘。
            Ellipse().fill(outside.ground.opacity(0.55))
                .frame(width: size.width * 0.9, height: size.height * 0.3)
                .position(x: size.width * 0.75, y: ground)
            Ellipse().fill(outside.ground.opacity(0.75))
                .frame(width: size.width * 0.8, height: size.height * 0.26)
                .position(x: size.width * 0.25, y: ground + size.height * 0.02)
            // 地面。
            Rectangle().fill(LinearGradient(colors: [outside.ground, outside.ground.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                .frame(width: size.width, height: size.height - ground)
                .offset(y: ground)
            // 柵。
            fence(width: size.width, height: size.height * 0.12)
                .offset(y: ground - size.height * 0.12)
            // 草むら。
            ForEach(0..<7, id: \.self) { index in
                Image(systemName: "leaf.fill")
                    .foregroundStyle(Color(hex: 0x5E9E4C))
                    .font(.system(size: size.height * 0.05)) // fixed-size: 絵の一部（景色の大きさに合わせる）
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -20 : 15))
                    .position(x: size.width * (0.1 + 0.13 * CGFloat(index)), y: ground + size.height * (index.isMultiple(of: 2) ? 0.12 : 0.2))
            }
            // 左の家の壁と、猫が出てきた窓。
            Rectangle().fill(room.wall.bottom)
                .frame(width: size.width * 0.1, height: size.height)
                .overlay(alignment: .trailing) { Rectangle().fill(Color(hex: 0x8B6A45)).frame(width: 3) }
            RoundedRectangle(cornerRadius: CGFloat(4))
                .fill(room.floor.top)
                .overlay(RoundedRectangle(cornerRadius: CGFloat(4)).strokeBorder(Color(hex: 0x8B6A45), lineWidth: 2))
                .frame(width: size.width * 0.08, height: size.height * 0.22)
                .position(x: size.width * 0.06, y: ground - size.height * 0.12)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func cloud(width: CGFloat) -> some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.9)).frame(width: width, height: width * 0.32)
            Circle().fill(Color.white.opacity(0.9)).frame(width: width * 0.45).offset(x: -width * 0.1, y: -width * 0.12)
            Circle().fill(Color.white.opacity(0.9)).frame(width: width * 0.34).offset(x: width * 0.16, y: -width * 0.08)
        }
    }

    private func fence(width: CGFloat, height: CGFloat) -> some View {
        let posts = 9
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color(hex: 0xF4E7D0)).frame(width: width, height: height * 0.16).offset(y: height * 0.3)
            Rectangle().fill(Color(hex: 0xF4E7D0)).frame(width: width, height: height * 0.16).offset(y: height * 0.65)
            ForEach(0..<posts, id: \.self) { index in
                RoundedRectangle(cornerRadius: CGFloat(2))
                    .fill(Color(hex: 0xFFF6E6))
                    .overlay(RoundedRectangle(cornerRadius: CGFloat(2)).strokeBorder(Color(hex: 0xC9B08A), lineWidth: 1))
                    .frame(width: width * 0.04, height: height)
                    .offset(x: width * (0.14 + 0.1 * CGFloat(index)))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
}
