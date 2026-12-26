import SwiftUI
import Core
import CoreOjisanPixel

/// ねこの通り道の画面。
///
/// 家具をドラッグで自分の向きにだけ滑らせ（何マスでも 1 手）、猫を右の窓辺（日だまり）へ出す。
/// 猫が窓辺に着いたら伸びをして窓から外へ出て、外の景色を歩いて去っていく。そのあとクリアのカード。
/// 60 面を 20 面ずつ 3 部屋に分け、部屋ごとに仕掛け（植木鉢・おそうじロボ）が増える。
public struct CatSlideView: View {
    let services: GameServices
    @State var model: CatSlideModel
    @State private var phase: CatSlideClearPhase = .playing
    /// 演出の待ちを捨てるための番号（クリアのたびに増やす）。
    @State private var clearSerial = 0
    /// 猫がのぞいている間（当たったとき）。
    @State private var catPeeking = false
    @State private var showsStageList = false
    @State private var showsConfirmRestart = false
    /// 遊び方を開いている間（時計を止める）。
    @State private var isHowToPlayOpen = false
    /// ヒントの広告（無料の 1 回を使い切ったあと）。
    @State private var hintRescue = RewardedRescue()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(services: GameServices) {
        self.services = services
        _model = State(initialValue: CatSlideModel(services: services))
    }

    /// 狙った局面を描くための入口（静止画の確認・テスト用）。
    init(services: GameServices, model: CatSlideModel) {
        self.services = services
        _model = State(initialValue: model)
    }

    public var body: some View {
        VStack(spacing: 10) {
            statusBar
            CatSlideBoardView(model: model, phase: phase, catPeeking: catPeeking, isLocked: hintRescue.isWatching)
                .overlay {
                    if case .outside(let start) = phase {
                        CatSlideOutsideScene(room: model.room, start: start) { finishOutside() }
                            .padding(10)
                            .transition(.opacity)
                    }
                }
                .gameClearCard(isPresented: phase == .card, title: clearTitle, details: clearDetails,
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            HowToPlayHint(.catSlide, playLog: services.playLog)
            Spacer(minLength: 0)
            BannerSlot(ads: services.ads)
        }
        .padding()
        .gameChrome(title: tr("ねこの通り道"), review: services.review,
                    newGame: GameChromeNewGame(.restart, isDisabled: hintRescue.isWatching || (!model.hasProgressToLose && !model.isSolved),
                                               hasProgressToLose: model.hasProgressToLose) {
                        restart()
                    },
                    actions: [
                        GameChromeAction(tr("ステージを選ぶ"), systemImage: "square.grid.3x3.fill", isDisabled: hintRescue.isWatching) {
                            showsStageList = true
                        },
                    ])
        .howToPlay(HowToPlayGuide.catSlide.illustrated(CatSlideHowToFigures.items),
                   onPresent: { isHowToPlayOpen = true }, onDismiss: { isHowToPlayOpen = false })
        .sheet(isPresented: $showsStageList) {
            CatSlideStageList(model: model) { number in
                showsStageList = false
                goToStage(number)
            } onClose: {
                showsStageList = false
            }
        }
        .dialogs { anchor in
            anchor.confirmationDialog(tr("はじめからやり直しますか？"), isPresented: $showsConfirmRestart, titleVisibility: .visible) {
                Button(tr("はじめから"), role: .destructive) { restart() }
                Button(tr("キャンセル"), role: .cancel) {}
            } message: {
                Text(tr("家具の置き場所が最初に戻ります。"))
            }
        }
        .rewardedRescueAlerts(
            hintRescue,
            notEarned: tr("ヒントを使えませんでした"),
            unavailable: RewardUnavailableAlert(
                title: tr("ヒントを出せませんでした"),
                message: tr("広告を見ているあいだに面が替わったため、ヒントを出せませんでした。")
            )
        )
        .onChange(of: model.isSolved) { _, solved in
            if solved { playClear() } else { resetPhase() }
        }
        .onChange(of: model.stageSerial) { resetPhase() }
        // 当たったら猫が顔を上げてのぞく（猫が当てた・猫に当たったとき）。
        .onChange(of: model.bumpCount) {
            guard model.lastBumper == CatSlideBoard.catIndex || model.lastBumped == CatSlideBoard.catIndex else { return }
            catPeeking = true
            let count = model.bumpCount
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                if model.bumpCount == count { catPeeking = false }
            }
        }
        .onChange(of: model.isDeadEnd) { _, deadEnd in
            if deadEnd { AccessibilityNotification.Announcement(deadEndText).post() }
        }
        .gameTimerLifecycle(
            rescues: [hintRescue],
            isHeld: showsStageList || showsConfirmRestart || isHowToPlayOpen,
            pause: { model.pauseTimer() },
            resume: { model.resumeTimerIfNeeded() }
        )
    }

    // MARK: - 上の段（面・部屋・手数・★の目安）

    private var statusBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("ステージ %1$lld / %2$lld", model.stage, CatSlideStages.count))
                    .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text(model.currentStage.isRest ? tr("%@・ひと休み", model.room.name) : model.room.name)
                    .scaledFont(13, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves))
                    .scaledFont(15, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                starRow(model.isSolved || model.moves > 0 ? model.stars : 3, size: 12, dimmed: !model.isSolved)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .popCard(corner: Theme.cornerSmall)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ステージ %1$lld、%2$@。手数 %3$lld、最短 %4$lld", model.stage, model.room.name,
                               model.moves, model.minimumMoves))
    }

    private func starRow(_ stars: Int, size: CGFloat, dimmed: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .scaledFont(size, weight: .bold)
                    .foregroundStyle(Color(hex: 0xE0A030).opacity(dimmed ? 0.55 : 1))
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - 盤の下の一言

    /// クリアしたらおじさんの一言と★、行き止まり・ヒント・部屋の紹介・こつ。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isSolved {
                HStack(spacing: 10) {
                    OjisanPixel.faceImage(model.stars == 3 ? .cheer : .smile)
                        .frame(width: 40, height: 37.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ojisanLine)
                            .scaledFont(15, weight: .bold, design: .rounded, maxScale: 1.4)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        starRow(model.stars, size: 13, dimmed: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .popCard(corner: Theme.cornerSmall)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("%1$@ %2$@", ojisanLine, starsText(model.stars)))
                .transition(.opacity)
            } else if model.isDeadEnd {
                notice(deadEndText, systemImage: "exclamationmark.triangle.fill", tint: Color(hex: 0xD9822B))
            } else if model.hint != nil {
                notice(tr("光っているものを、矢印の向きへ点線の枠まで動かそう"), systemImage: "lightbulb.fill", tint: Color(hex: 0xE0A030))
            } else if model.currentStage.opensRoom && model.moves == 0 {
                let intro = model.room.intro
                VStack(spacing: 2) {
                    Text(intro.title)
                        .scaledFont(15, weight: .heavy, design: .rounded, maxScale: 1.3)
                        .foregroundStyle(Theme.ink)
                    Text(intro.line)
                        .scaledFont(13, weight: .semibold, design: .rounded, maxScale: 1.3)
                        .foregroundStyle(Theme.inkSubText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text(tr("ねこは横にだけ動けるよ。前をふさぐ家具をどかそう"))
                    .scaledFont(14, weight: .semibold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 48)
    }

    private func notice(_ text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text)
                .scaledFont(14, weight: .bold, design: .rounded, maxScale: 1.3)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var deadEndText: String {
        tr("おそうじロボが戻れない形になって、もう出られない。「戻す」か「はじめから」でやり直そう")
    }

    private var ojisanLine: String {
        switch model.stars {
        case 3: tr("最短で出られたね！ 外はぽかぽかだ")
        case 2: tr("いい散歩日和だねえ。もう少し近道もあるよ")
        default: tr("ふう、やっと出られた。いってらっしゃい")
        }
    }

    private func starsText(_ stars: Int) -> String { tr("★ %lld / 3", stars) }

    // MARK: - 操作の段

    /// クリア後はレコメンド（と難易度の階段）の枠も同じ場所に出す。連続日数の 1 行はクリアのカードが出すので二重にしない。
    private var controls: some View {
        GameControlArea(isFinished: model.isSolved, services: services, showsPlayStreak: false) {
            HStack(spacing: 10) {
                if model.hasNextStage {
                    Button { goToStage(model.stage + 1) } label: {
                        Label(tr("次のステージ"), systemImage: "arrow.right.circle.fill")
                            .scaledFont(16, weight: .bold, design: .rounded)
                    }
                    .buttonStyle(.game(.primary, shape: .block))
                }
                Button { restart() } label: {
                    Label(tr("もう一回"), systemImage: "arrow.counterclockwise")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
            }
        } playing: {
            GameOverflowBar(
                menuItems: [
                    GameControlMenuItem(id: "restart", title: tr("はじめから"), systemImage: "arrow.counterclockwise",
                                        isDestructive: true, isEnabled: model.hasProgressToLose && !hintRescue.isWatching) {
                        showsConfirmRestart = true
                    },
                    GameControlMenuItem(id: "stages", title: tr("ステージを選ぶ"), systemImage: "square.grid.3x3.fill",
                                        isEnabled: !hintRescue.isWatching) {
                        showsStageList = true
                    },
                ],
                actions: [
                    GameActionItem(id: "undo", title: tr("戻す"), systemImage: "arrow.uturn.backward", role: .undo,
                                   isEnabled: model.canUndo && !hintRescue.isWatching) {
                        withGameAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { model.undo() }
                    },
                    GameActionItem(id: "hint", title: tr("ヒント"), systemImage: "lightbulb.fill", role: .hint,
                                   badge: model.needsAdForHint ? .ad() : .count(model.hintsRemaining),
                                   isEnabled: !hintRescue.isWatching,
                                   accessibilityLabel: model.needsAdForHint
                                       ? tr("ヒント、無料の回数は使い切りました。広告を見ると1回追加")
                                       : tr("ヒント、あと%lld回", model.hintsRemaining),
                                   accessibilityHint: tr("次に動かすものと向きを光らせます")) {
                        requestHint()
                    },
                ],
                verticalPadding: 4
            )
        }
    }

    // MARK: - クリアのカード

    private var clearTitle: String {
        model.stage == CatSlideStages.count ? tr("全部の部屋から出られた！") : tr("クリア！")
    }

    private var clearDetails: [String] {
        var lines = [
            tr("ステージ %lld", model.stage),
            tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves),
            starsText(model.stars),
            tr("集めた★ %1$lld / %2$lld", model.totalStars, CatSlideStages.count * 3),
        ]
        if model.improvedBest, model.bestMoves(for: model.stage) == model.moves, model.moves > model.minimumMoves {
            lines.append(tr("この面のいちばん少ない手数を更新"))
        }
        if let next = CatSlideStages.all.first(where: { $0.number == model.stage + 1 }), next.opensRoom {
            lines.append(tr("次は新しい部屋「%@」", next.room.name))
        }
        return lines
    }

    private var nextStageAction: GameClearCard.PrimaryAction? {
        guard model.hasNextStage else { return nil }
        return GameClearCard.PrimaryAction(title: tr("次のステージ"), hint: tr("ひとつ先のステージを始めます")) {
            goToStage(model.stage + 1)
        }
    }

    // MARK: - 動き

    private func goToStage(_ number: Int) {
        withGameAnimation { model.startStage(number) }
    }

    private func restart() {
        withGameAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { model.restart() }
    }

    private func requestHint() {
        guard !hintRescue.isWatching, !model.isSolved else { return }
        // 解けない形なら広告を出さずに知らせる（ヒントの残りは減らさない）。
        guard !model.checkDeadEnd() else { return }
        guard model.needsAdForHint else {
            withGameAnimation { model.useHint() }
            return
        }
        let serial = model.stageSerial
        hintRescue.request(services, gameID: CatSlideModel.gameID, purpose: .hint, guardedBy: .checkedByGrant) {
            withGameAnimation { model.grantAdHint(forStage: serial) }
        }
    }

    /// クリアの演出（伸び → 窓から出る → 外を歩いて去る → カード）。Reduce Motion では伸びのあとすぐカード。
    private func playClear() {
        clearSerial += 1
        let serial = clearSerial
        AccessibilityNotification.Announcement(tr("ねこが窓辺に着いた！ クリア")).post()
        phase = .stretching
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 400 : 650))
            guard clearSerial == serial, model.isSolved else { return }
            if reduceMotion {
                services.feedback.impact(.cat(.clear))
                withGameAnimation { phase = .card }
                return
            }
            phase = .leaving
            try? await Task.sleep(for: .milliseconds(800))
            guard clearSerial == serial, model.isSolved else { return }
            // 窓から出た瞬間に鈴とファンファーレ。
            services.feedback.impact(.cat(.clear))
            withGameAnimation(.easeInOut(duration: 0.35)) { phase = .outside(start: Date()) }
        }
    }

    private func finishOutside() {
        guard case .outside = phase else { return }
        withGameAnimation { phase = .card }
    }

    private func resetPhase() {
        clearSerial += 1
        phase = .playing
        catPeeking = false
    }
}
