import SwiftUI
import Core
import CoreCatArt
import CoreOjisanPixel

/// のびーるねこ（企画倉庫のモック）の画面。
///
/// 盤をスワイプ（または盤の下の矢印ボタン）で、会長の猫の頭が 1 マス進む。おやつを食べると胴が 1 マスのびる。
/// 家具・壁・自分の胴には入れず、進めないときは盤を軽く揺らして理由を出す。どこへも進めなくなったら「詰み」を知らせる。
/// 盤の下に「元に戻す」「やり直し」、上にステージの切り替え。広告・解析・中断データの保存は無い。
struct CatSnakeView: View {
    private let services: GameServices
    @State private var model = CatSnakeModel()
    /// 進めなかったときの揺れの回数（増やすと 1 回揺れる）。
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(services: GameServices) {
        self.services = services
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            board
                .gameClearCard(isPresented: model.isSolved, title: tr("おなかいっぱい！"),
                               details: [tr("ステージ %lld", model.stage), tr("手数 %lld", model.moves)],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            RecommendationArea(services: services, isFinished: model.isSolved, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: tr("のびーるねこ"), review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.bumpCount) { _, _ in
            withGameAnimation(.linear(duration: 0.3)) { shakes += 1 }
            if let bump = model.bump {
                AccessibilityNotification.Announcement(Self.bumpMessage(bump)).post()
            }
        }
        .onChange(of: model.stepCount) { _, _ in
            if model.isSolved {
                AccessibilityNotification.Announcement(tr("全部食べた！ クリア")).post()
            } else if model.isStuck {
                AccessibilityNotification.Announcement(tr("動けなくなった。元に戻すか、やり直そう")).post()
            } else if let treat = model.lastAte {
                AccessibilityNotification.Announcement(tr("%1$@を食べた。のこり %2$lld", Self.treatName(treat), model.treatsLeft)).post()
            }
        }
    }

    // MARK: - 上の段（題・手数・遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("のびーるねこ"))
                    .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("おやつ 残り %lld", model.treatsLeft))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
                Text(tr("手数 %lld", model.moves))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(tr("スワイプで 1 マスずつ進む。おやつを食べると体がのびる。家具と自分の体には入れない。全部食べたらクリア"))
                .scaledFont(14, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.inkSubText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            stagePicker
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .popCard(corner: Theme.cornerSmall)
    }

    private var stagePicker: some View {
        HStack(spacing: 8) {
            Button {
                withGameAnimation { model.startStage(model.stage - 1) }
            } label: {
                Image(systemName: "chevron.left")
                    .scaledFont(15, weight: .heavy)
            }
            .buttonStyle(.game(.skip))
            .disabled(model.stage <= 1)
            .accessibilityLabel(tr("前のステージ"))
            Text(tr("ステージ %1$lld / %2$lld  %3$@", model.stage, CatSnakeStageBank.stageCount,
                    CatSnakeStageBank.roomName(model.stage)))
                .scaledFont(16, weight: .heavy, design: .rounded)
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            Button {
                goNextStage()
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

    private var mood: CatSnakeMood {
        model.isSolved ? .full : (model.isStuck ? .stuck : .normal)
    }

    private var board: some View {
        GeometryReader { geo in
            let room = model.room
            let cell = min(geo.size.width / CGFloat(room.width), geo.size.height / CGFloat(room.height))
            Color.clear
                .keyframeAnimator(initialValue: 1.0, trigger: model.stepCount) { _, progress in
                    CatSnakeBoard(room: room, state: model.state, previousBody: model.previousBody,
                                  progress: reduceMotion ? 1 : progress, mood: mood)
                } keyframes: { _ in
                    KeyframeTrack {
                        MoveKeyframe(0.0)
                        CubicKeyframe(1.0, duration: 0.16)
                    }
                }
                .frame(width: cell * CGFloat(room.width), height: cell * CGFloat(room.height))
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(CGFloat(model.room.width) / CGFloat(model.room.height), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(CatSnakeShake(animatableData: CGFloat(shakes)))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 14)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard max(abs(dx), abs(dy)) >= 14 else { return }
                    if abs(dx) > abs(dy) {
                        step(dx > 0 ? .right : .left)
                    } else {
                        step(dy > 0 ? .down : .up)
                    }
                }
        )
        .frame(minHeight: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("おじさんの家の床"))
        .accessibilityValue(boardDescription)
        .accessibilityHint(tr("上下左右の操作で、ねこが 1 マス進みます"))
        .accessibilityAction(named: tr("上へ")) { step(.up) }
        .accessibilityAction(named: tr("下へ")) { step(.down) }
        .accessibilityAction(named: tr("左へ")) { step(.left) }
        .accessibilityAction(named: tr("右へ")) { step(.right) }
    }

    private func step(_ direction: CatSnakeDirection) {
        // 進む動きは盤の補間（keyframeAnimator）が受け持つ。ここでは盤以外（手数など）を即時に変える。
        model.move(direction)
    }

    // MARK: - 盤の下

    /// 進めなかった理由・詰み・クリアのおじさんの一言・ふだんの案内。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isSolved {
                clearLine
            } else if model.isStuck {
                ojisanLine(face: .frown, text: tr("動けなくなっちゃった。元に戻すか、やり直そう"))
            } else if let bump = model.bump {
                Label(Self.bumpMessage(bump), systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.coralText)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            } else {
                Text(tr("食べる順番がだいじ。のびた体でふさがないように"))
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 36)
    }

    /// クリアの演出（満腹でお腹を見せる猫と、おじさんの一言）。
    private var clearLine: some View {
        HStack(spacing: 8) {
            CatArt.image(.belly)
                .frame(width: 52, height: 44)
            ojisanLine(face: .cheer, text: Self.clearRemark(stage: model.stage))
        }
    }

    /// おじさんの一言（顔＋吹き出し）。
    private func ojisanLine(face: OjisanPixel.Face, text: String) -> some View {
        HStack(spacing: 8) {
            OjisanPixel.faceImage(face)
                .frame(width: 32, height: 30)
            Text(text)
                .scaledFont(14, weight: .bold, design: .rounded, maxScale: 1.4)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .popCard(corner: Theme.cornerSmall)
        }
        .frame(maxWidth: .infinity)
    }

    /// スワイプの代わりの矢印ボタン（4 つ）。SE でも盤を削らないよう、元に戻す・やり直しと同じ 1 段に並べる。
    @ViewBuilder private var directionPad: some View {
        arrowButton(.left, systemImage: "arrow.left", label: tr("左へ"))
        arrowButton(.up, systemImage: "arrow.up", label: tr("上へ"))
        arrowButton(.down, systemImage: "arrow.down", label: tr("下へ"))
        arrowButton(.right, systemImage: "arrow.right", label: tr("右へ"))
    }

    private func arrowButton(_ direction: CatSnakeDirection, systemImage: String, label: String) -> some View {
        Button { step(direction) } label: {
            Image(systemName: systemImage)
                .scaledFont(18, weight: .heavy)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.game(.skip, shape: .block))
        .accessibilityLabel(label)
    }

    private var controls: some View {
        HStack(spacing: model.isSolved ? 10 : 6) {
            if model.isSolved {
                if model.hasNextStage {
                    Button { goNextStage() } label: {
                        Label(tr("次のステージ"), systemImage: "arrow.right.circle.fill")
                            .scaledFont(16, weight: .bold, design: .rounded)
                    }
                    .buttonStyle(.game(.primary, shape: .block))
                }
                Button { withGameAnimation { model.restart() } } label: {
                    Label(tr("もう一回"), systemImage: "arrow.counterclockwise")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
            } else {
                Button { withGameAnimation { model.undo() } } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .scaledFont(17, weight: .heavy)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityLabel(tr("元に戻す"))
                .buttonStyle(.game(.undo, shape: .block))
                .disabled(!model.canUndo)
                directionPad
                Button { withGameAnimation { model.restart() } } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .scaledFont(17, weight: .heavy)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityLabel(tr("やり直し"))
                .buttonStyle(.game(.skip, shape: .block))
                .disabled(model.moves == 0)
            }
        }
    }

    private var nextStageAction: GameClearCard.PrimaryAction? {
        guard model.hasNextStage else { return nil }
        return GameClearCard.PrimaryAction(title: tr("次のステージ"), hint: tr("ひとつ上のステージを始めます")) {
            goNextStage()
        }
    }

    private func goNextStage() {
        withGameAnimation { model.startStage(model.stage + 1) }
    }

    // MARK: - 文言

    static func bumpMessage(_ bump: CatSnakeBump) -> String {
        switch bump {
        case .wall: tr("その先は壁")
        case .furniture: tr("家具があって通れない")
        case .body: tr("自分の体にはぶつかれない")
        }
    }

    static func treatName(_ treat: CatSnakeTreat) -> String {
        switch treat {
        case .niboshi: tr("煮干し")
        case .pouch: tr("とろ〜りおやつ")
        }
    }

    static func clearRemark(stage: Int) -> String {
        switch stage % 3 {
        case 1: tr("よく食べたなあ。お腹がまんまるだ")
        case 2: tr("きれいに平らげたね。えらいぞ")
        default: tr("満腹で動けないな。ひと眠りしよう")
        }
    }

    // MARK: - 読み上げ

    /// 頭の位置・残りのおやつ・進める向き。
    private var boardDescription: String {
        let head = model.room.point(model.state.head)
        let open = model.legalMoves.map { direction -> String in
            switch direction {
            case .up: tr("上")
            case .down: tr("下")
            case .left: tr("左")
            case .right: tr("右")
            }
        }
        let moves = open.isEmpty ? tr("進める向きはない") : tr("進める向き: %@", open.joined(separator: tr("、")))
        return tr("頭は %1$lld 行 %2$lld 列。体の長さ %3$lld。おやつ 残り %4$lld。%5$@",
                  head.y + 1, head.x + 1, model.state.body.count, model.treatsLeft, moves)
    }
}

/// 進めなかったときの横揺れ（`animatableData` を 1 増やすと 1 往復半揺れる）。
struct CatSnakeShake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 3), y: 0))
    }
}
