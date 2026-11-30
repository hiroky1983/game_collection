import SwiftUI
import Core
import CoreCatArt
import CoreOjisanPixel

/// 「つるつるフローリング」（企画倉庫のデモ）の画面。
///
/// 盤をスワイプするか、盤の下の矢印ボタンで猫を滑らせる。猫は家具・壁・段ボールにぶつかるまで止まらない。
/// ごはん皿の上で止まればクリアで、手数と最短手数を比べた★を出す。広告・解析・中断データの保存はつながない。
struct CatIceView: View {
    private let services: GameServices
    @State private var model = CatIceModel()
    /// 滑っている最中か（猫の絵を飛びつく姿にする）。`slideSerial` で古い手の終わりを無視する。
    @State private var isSliding = false
    @State private var slideSerial = 0
    /// 壁に向かって押したときの横揺れの回数。
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(services: GameServices) {
        self.services = services
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            boardArea
                .gameClearCard(isPresented: model.isCleared, title: tr("ごはんにありついた！"),
                               details: clearDetails, primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            arrowPad
            controls
            RecommendationArea(services: services, isFinished: model.isCleared, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: tr("つるつるフローリング"), review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        stopSliding()
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.bumpCount) { _, _ in
            withGameAnimation(.linear(duration: 0.3)) { shakes += 1 }
            AccessibilityNotification.Announcement(tr("その向きには滑れない")).post()
        }
    }

    // MARK: - 上の段（名前・手数・遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("つるつるフローリング"))
                    .scaledFont(20, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("手数 %1$lld（最短 %2$lld）", model.moves, model.stage.par))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(howTo)
                .scaledFont(13, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.inkSubText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            stagePicker
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .popCard(corner: Theme.cornerSmall)
    }

    /// 遊び方（基本の 1 文に、そのステージの仕掛けの説明を足す）。
    private var howTo: String {
        var lines = [tr("スワイプした方へ、ぶつかるまで滑るよ。ごはん皿の上で止まればクリア（通り過ぎるだけはダメ）")]
        if model.stage.hasRugs { lines.append(tr("緑のラグに乗ると、そこで止まる")) }
        if model.stage.hasBoxes { lines.append(tr("段ボールにぶつかると、箱が 1 マスずれる")) }
        return lines.joined(separator: "\n")
    }

    private var stagePicker: some View {
        HStack(spacing: 8) {
            Button {
                changeStage(model.stageNumber - 1)
            } label: {
                Image(systemName: "chevron.left")
                    .scaledFont(15, weight: .heavy)
            }
            .buttonStyle(.game(.skip))
            .disabled(!model.hasPreviousStage)
            .accessibilityLabel(tr("前のステージ"))
            VStack(spacing: 0) {
                Text(tr("ステージ %1$lld / %2$lld", model.stageNumber, CatIceStageBank.stageCount))
                    .scaledFont(16, weight: .heavy, design: .rounded)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                if let best = model.bestStars[model.stageNumber] {
                    Text(starText(best))
                        .scaledFont(12, weight: .bold)
                        .foregroundStyle(Theme.yellowText)
                        .accessibilityLabel(tr("このステージの最高 ★%lld", best))
                }
            }
            .frame(maxWidth: .infinity)
            Button {
                changeStage(model.stageNumber + 1)
            } label: {
                Image(systemName: "chevron.right")
                    .scaledFont(15, weight: .heavy)
            }
            .buttonStyle(.game(.skip))
            .disabled(!model.hasNextStage)
            .accessibilityLabel(tr("次のステージ"))
        }
    }

    // MARK: - 盤

    private var boardArea: some View {
        CatIceBoard(model: model, isSliding: isSliding)
            .modifier(CatIceShake(animatableData: CGFloat(shakes)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 160)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 18)
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard max(abs(dx), abs(dy)) >= 18 else { return }
                        if abs(dx) > abs(dy) {
                            slide(dx > 0 ? .right : .left)
                        } else {
                            slide(dy > 0 ? .down : .up)
                        }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(boardLabel)
            .accessibilityHint(tr("操作で上下左右に滑らせます"))
            .accessibilityAction(named: CatIceDirection.up.spokenName) { slide(.up) }
            .accessibilityAction(named: CatIceDirection.down.spokenName) { slide(.down) }
            .accessibilityAction(named: CatIceDirection.left.spokenName) { slide(.left) }
            .accessibilityAction(named: CatIceDirection.right.spokenName) { slide(.right) }
    }

    /// 1 手滑らせる。滑る距離に合わせてアニメーションを長くする（Reduce Motion では即時）。
    private func slide(_ direction: CatIceDirection) {
        let preview = CatIceRules.slide(model.state, direction, in: model.stage)
        let duration = min(0.5, 0.06 * Double(max(1, preview.distance)) + 0.08)
        var moved = false
        withGameAnimation(.easeOut(duration: duration)) { moved = model.slide(direction) }
        guard moved else { return }
        if model.isCleared {
            AccessibilityNotification.Announcement(tr("ごはん皿で止まった！ クリア")).post()
        } else if preview.stoppedOnRug {
            AccessibilityNotification.Announcement(tr("ラグで止まった")).post()
        } else if preview.pushedBox != nil {
            AccessibilityNotification.Announcement(tr("段ボールを押した")).post()
        }
        guard !reduceMotion, preview.distance > 0 else { return }
        slideSerial += 1
        let serial = slideSerial
        isSliding = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            guard slideSerial == serial else { return }
            isSliding = false
        }
    }

    private var boardLabel: String {
        let cat = model.state.cat
        let dish = model.stage.dish
        var parts = [tr("ねこは左から %1$lld、上から %2$lld", cat.x + 1, cat.y + 1)]
        if model.isCleared {
            parts.append(tr("ごはん皿の上"))
        } else {
            parts.append(tr("ごはん皿は左から %1$lld、上から %2$lld", dish.x + 1, dish.y + 1))
        }
        parts.append(tr("盤は %1$lld × %2$lld", model.stage.width, model.stage.height))
        return parts.joined(separator: "、")
    }

    // MARK: - 盤の下

    /// クリアの演出（くつろぐ猫とおじさんの一言）か、次にすること。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isCleared {
                HStack(spacing: 8) {
                    CatArt.image(.belly)
                        .frame(width: 44, height: 36)
                    Text(ojisanLine)
                        .scaledFont(14, weight: .heavy, design: .rounded)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.surface))
                        .fixedSize(horizontal: false, vertical: true)
                    OjisanPixel.faceImage(model.stars == 3 ? .cheer : .smile)
                        .frame(width: 32, height: 30)
                }
                .accessibilityElement(children: .combine)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Text(tr("ごはん皿の上で止まろう"))
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
            }
        }
        .frame(minHeight: 40)
    }

    private var ojisanLine: String {
        switch model.stars {
        case 3: tr("最短だ！ 会長もごきげんだね")
        case 2: tr("おいしそうに食べてるね")
        default: tr("やっとありつけたね、おつかれさん")
        }
    }

    /// 矢印ボタン（スワイプの代わり）。
    private var arrowPad: some View {
        HStack(spacing: 8) {
            ForEach([CatIceDirection.left, .up, .down, .right], id: \.self) { direction in
                Button { slide(direction) } label: {
                    Image(systemName: direction.symbolName)
                        .scaledFont(18, weight: .heavy)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.game(.undo, shape: .block))
                .disabled(model.isCleared)
                .accessibilityLabel(direction.spokenName)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if model.isCleared {
                if model.hasNextStage {
                    Button { goNextStage() } label: {
                        Label(tr("次のステージ"), systemImage: "arrow.right.circle.fill")
                            .scaledFont(16, weight: .bold, design: .rounded)
                    }
                    .buttonStyle(.game(.primary, shape: .block))
                }
                Button { stopSliding(); withGameAnimation { model.restart() } } label: {
                    Label(tr("もう一回"), systemImage: "arrow.counterclockwise")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
            } else {
                Button { stopSliding(); withGameAnimation(.easeOut(duration: 0.2)) { model.undo() } } label: {
                    Label(tr("元に戻す"), systemImage: "arrow.uturn.backward")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
                .disabled(!model.canUndo)
                Button { stopSliding(); withGameAnimation { model.restart() } } label: {
                    Label(tr("やり直し"), systemImage: "arrow.counterclockwise")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
                .disabled(model.moves == 0)
            }
        }
    }

    private var clearDetails: [String] {
        [tr("ステージ %lld", model.stageNumber),
         tr("手数 %1$lld（最短 %2$lld）", model.moves, model.stage.par),
         starText(model.stars)]
    }

    private func starText(_ stars: Int) -> String {
        String(repeating: "★", count: stars) + String(repeating: "☆", count: 3 - stars)
    }

    private var nextStageAction: GameClearCard.PrimaryAction? {
        guard model.hasNextStage else { return nil }
        return GameClearCard.PrimaryAction(title: tr("次のステージ"), hint: tr("ひとつ上のステージを始めます")) {
            goNextStage()
        }
    }

    private func goNextStage() {
        changeStage(model.stageNumber + 1)
    }

    /// ステージの切り替え。盤ごと入れ替わるので、猫が前の盤の位置から滑って見えないようにアニメーションしない。
    private func changeStage(_ number: Int) {
        stopSliding()
        model.startStage(number)
    }

    /// 滑っている最中の絵を打ち切る（元に戻す・やり直し・ステージ切り替えの直後に飛びつく絵が残らないように）。
    private func stopSliding() {
        slideSerial += 1
        isSliding = false
    }
}

/// 壁に向かって押したときの横揺れ（`animatableData` を 1 増やすと 1 往復半揺れる）。
struct CatIceShake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 3), y: 0))
    }
}
