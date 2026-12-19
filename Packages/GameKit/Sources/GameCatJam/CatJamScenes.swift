import SwiftUI
import Core

/// のれんをくぐった猫が、お庭へ出てきて歩いて去っていく姿（1 匹ぶん）。盤の上に重ねて描く。
///
/// のれんの外で伸びをしながら顔を出し（`appear`）、歩く向きへ足取りに合わせて弾みながら進み、
/// お庭の端（盤の枠）で見えなくなる。時刻から位置を計算するので、途中で描き直されても動きは途切れない。
/// 呼び出し側は `duration` が過ぎたら外す。
struct CatJamWalker: View {
    let coat: CatJamCoat
    let isKitten: Bool
    /// 顔を出す所と、歩いて行き着く所（盤の座標）。
    let from: CGPoint
    let to: CGPoint
    /// 絵の高さ。
    let height: CGFloat
    let start: Date
    /// 動きを減らす設定のときは歩かず、のれんの外で顔を見せて薄れて消えるだけにする。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 部屋の猫がのれんへ滑り込む時間（`CatJamBoardView` の出ていく動きと同じ長さ・等速）。
    static let slide: TimeInterval = 0.26
    /// のれんの外へ顔を出し始めるまで。滑り込む猫の体がのれんをくぐり終える少し前から重ねて出し、間を空けない。
    static let delay: TimeInterval = slide * 0.7
    /// 顔を出しきるまで（この間も歩き出しは止めない）。
    static let appear: TimeInterval = 0.12
    static let walk: TimeInterval = 1.4
    static var duration: TimeInterval { delay + walk }

    var body: some View {
        // 伸びの絵は右向き。左へ歩くときは左右を反転する。
        let facingLeft = to.x < from.x - 0.5
        let size = height * (isKitten ? 0.72 : 1)
        let width = size * 1.25
        TimelineView(AnimationTimelineSchedule(minimumInterval: 1 / 30)) { context in
            let elapsed = context.date.timeIntervalSince(start) - Self.delay
            let state = Self.state(elapsed: elapsed, still: reduceMotion)
            let point = CGPoint(x: from.x + (to.x - from.x) * state.progress, y: from.y + (to.y - from.y) * state.progress)
            CatJamArt.image(coat, .stretch)
                .frame(width: width, height: size)
                .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
                .scaleEffect(state.scale, anchor: .bottom)
                .offset(y: -abs(CGFloat(sin(max(0, elapsed) * 2 * .pi * 2.4))) * size * 0.08 * (state.progress > 0 ? 1 : 0))
                .rotationEffect(.degrees(state.progress > 0 ? 3 * sin(elapsed * 2 * .pi * 2.4) : 0), anchor: .bottom)
                .opacity(state.opacity)
                .position(point)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 経過秒（顔を出し始めてから）から、進み具合（0〜1）・大きさ・不透明度を出す。
    /// 部屋から滑り出た勢いのまま歩き出し（出だしが速く、だんだん歩く速さに落ちる）、最後の 3 割で薄れて消える。
    /// 顔を出す間も止まらずに進むので、のれんの前で立ち止まって見えない。
    /// `still` のときは歩かず大きさも変えず、同じ時間で現れて消えるだけ。
    static func state(elapsed: TimeInterval, still: Bool = false) -> (progress: CGFloat, scale: CGFloat, opacity: Double) {
        guard elapsed > 0 else { return (0, still ? 1 : 0.92, 0) }
        let ratio = min(1, elapsed / walk)
        let fade = ratio < 0.7 ? 1 : max(0, 1 - (ratio - 0.7) / 0.3)
        if still { return (0, 1, fade) }
        let shown = min(1, elapsed / appear)
        let progress = CGFloat(1 - pow(1 - ratio, 1.6))
        return (progress, 0.92 + 0.08 * CGFloat(shown), min(shown, fade))
    }
}

/// クリアしたあと、みんながお庭に集まってひなたぼっこする場面。盤と同じ大きさで盤の上に重ねる。
///
/// 猫が 1 匹ずつ左から歩いてきて自分の場所で座り、ハートがふわっと上がる。タップで飛ばせる。
struct CatJamGardenScene: View {
    let room: CatJamRoom
    /// 集まる猫（毛色と、子ねこか）。並べる順。
    let cats: [(coat: CatJamCoat, isKitten: Bool)]
    let start: Date
    let onFinished: () -> Void
    /// 動きを減らす設定のときは、みんな初めから座っている絵で止めておく。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let stagger: TimeInterval = 0.14
    static let walkIn: TimeInterval = 0.85
    static let linger: TimeInterval = 1.5

    static func duration(count: Int) -> TimeInterval {
        Double(max(0, count - 1)) * stagger + walkIn + linger
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let rows = cats.count > 5 ? 2 : 1
            let perRow = Int((Double(cats.count) / Double(rows)).rounded(.up))
            let catHeight = min(size.height * (rows == 2 ? 0.24 : 0.34), size.width / CGFloat(max(perRow, 1)) * 0.85)
            TimelineView(AnimationTimelineSchedule(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                ZStack(alignment: .topLeading) {
                    scenery(size: size, elapsed: elapsed)
                    ForEach(Array(cats.enumerated()), id: \.offset) { index, cat in
                        // 後ろの列（上）を先に並べ、手前の列を後から重ねる。
                        let row = rows == 2 && index >= perRow ? 1 : 0
                        let column = row == 1 ? index - perRow : index
                        let countInRow = row == 1 ? cats.count - perRow : min(perRow, cats.count)
                        let spacing = size.width / CGFloat(countInRow + 1)
                        let seat = CGPoint(x: spacing * CGFloat(column + 1),
                                           y: size.height * (rows == 2 ? (row == 0 ? 0.58 : 0.84) : 0.74))
                        let height = catHeight * (cat.isKitten ? 0.72 : 1) * (rows == 2 && row == 0 ? 0.9 : 1)
                        catFigure(cat.coat, height: height, seat: seat,
                                  elapsed: elapsed - Double(index) * Self.stagger, width: size.width)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { onFinished() }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration(count: cats.count)))
            guard !Task.isCancelled else { return }
            onFinished()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("みんなお庭に集まって、ひなたぼっこ"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(tr("ダブルタップで先へ進みます"))
    }

    /// 1 匹: 歩いてくる間は伸びの絵（右向き）、着いたら横座り（左向きの絵を反転して右を向く）とハート。
    @ViewBuilder
    private func catFigure(_ coat: CatJamCoat, height: CGFloat, seat: CGPoint, elapsed: TimeInterval, width: CGFloat) -> some View {
        let arrived = reduceMotion || elapsed >= Self.walkIn
        let ratio = CGFloat(min(1, max(0, elapsed / Self.walkIn)))
        let eased = 1 - (1 - ratio) * (1 - ratio)
        let startX = -height
        let x = arrived ? seat.x : startX + (seat.x - startX) * eased
        if reduceMotion || elapsed > 0 {
            ZStack {
                if arrived {
                    CatJamArt.image(coat, .sitSide)
                        .frame(width: height * 1.24, height: height)
                        .scaleEffect(x: -1, y: 1)
                        .scaleEffect(x: 1, y: reduceMotion ? 1 : 1 + 0.025 * CGFloat(sin(elapsed * 2 * .pi / 2.4)), anchor: .bottom)
                } else {
                    CatJamArt.image(coat, .stretch)
                        .frame(width: height * 1.25, height: height)
                        .offset(y: -abs(CGFloat(sin(elapsed * 2 * .pi * 2.6))) * height * 0.08)
                }
            }
            .position(x: x, y: seat.y - height / 2)
            if arrived && !reduceMotion {
                let rise = min(1, (elapsed - Self.walkIn) / 0.9)
                Image(systemName: "heart.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(Color(hex: 0xF27C93))
                    .frame(width: height * 0.22, height: height * 0.22)
                    .opacity(1 - rise)
                    .position(x: seat.x + height * 0.2, y: seat.y - height * (1.05 + 0.35 * CGFloat(rise)))
            }
        }
    }

    /// お庭の景色（空・お日さま・生け垣・芝生・花）。
    private func scenery(size: CGSize, elapsed: TimeInterval) -> some View {
        let ground = size.height * 0.42
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0xBFE3F6), Color(hex: 0xEAF6FB)], startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xFFF2A8), Color(hex: 0xFFC94A)], center: .center,
                                     startRadius: 0, endRadius: size.height * 0.08))
                .frame(width: size.height * 0.16, height: size.height * 0.16)
                .shadow(color: Color(hex: 0xFFD45C).opacity(0.8), radius: size.height * 0.05)
                .scaleEffect(reduceMotion ? 1 : 1 + 0.04 * CGFloat(sin(elapsed * 2 * .pi / 3)))
                .position(x: size.width * 0.84, y: size.height * 0.14)
            // 生け垣。
            ForEach(0..<9, id: \.self) { index in
                Circle()
                    .fill(Color(hex: index.isMultiple(of: 2) ? 0x6FAE5A : 0x5E9E4C))
                    .frame(width: size.width * 0.17, height: size.width * 0.17)
                    .position(x: size.width * (CGFloat(index) / 8), y: ground)
            }
            Rectangle()
                .fill(LinearGradient(colors: [room.garden.bottom, room.garden.accent.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                .frame(width: size.width, height: size.height - ground)
                .offset(y: ground)
            ForEach(0..<8, id: \.self) { index in
                Image(systemName: "camera.macro")
                    .resizable().scaledToFit()
                    .foregroundStyle(Color(hex: index.isMultiple(of: 2) ? 0xF29BB0 : 0xFFD45C))
                    .frame(width: size.height * 0.05, height: size.height * 0.05)
                    .position(x: size.width * (0.06 + 0.125 * CGFloat(index)),
                              y: ground + size.height * (index.isMultiple(of: 2) ? 0.08 : 0.5))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}
