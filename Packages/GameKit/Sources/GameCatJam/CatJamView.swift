import SwiftUI
import Core
import CoreOjisanPixel

/// クリアの演出の段階。
enum CatJamClearPhase: Equatable {
    case playing
    /// 最後の 1 匹がお庭を歩いて去るのを見送っている間。
    case walking
    /// みんながお庭に集まってひなたぼっこしている間。
    case garden(start: Date)
    /// クリアのカード。
    case card
}

/// ねこのおでかけの画面。
///
/// 毛色ちがいの猫を上下左右へ滑らせ（何マスでも 1 手）、同じ毛色ののれんへ体の幅をそろえて押し込むと、
/// 猫はのれんをくぐってお庭へ出て、伸びをしながら歩いて去っていく。全部の猫が出たら、
/// みんながお庭に集まってひなたぼっこする場面のあとクリアのカード。60 面を 20 面ずつ 3 部屋に分け、
/// 部屋ごとに仕掛け（ぐっすり寝ている猫・1 マスの子ねこ）が増える。
public struct CatJamView: View {
    let services: GameServices
    @State var model: CatJamModel
    @State private var phase: CatJamClearPhase = .playing
    /// 演出の待ちを捨てるための番号（クリアのたびに増やす）。
    @State private var clearSerial = 0
    @State private var showsStageList = false
    @State private var showsConfirmRestart = false
    /// 遊び方を開いている間（時計を止める）。
    @State private var isHowToPlayOpen = false
    /// ヒントの広告（無料の 1 回を使い切ったあと）。
    @State private var hintRescue = RewardedRescue()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(services: GameServices) {
        self.services = services
        #if DEBUG
        // 動作確認用: `-catJamDebugStage 41` でその面から始める（記録は通常どおり）。
        // 進み具合の保存（`CatJamProgress` の "catJamStage"）とは別のキーにして、指定の無いときは続きから。
        let requested = UserDefaults.standard.integer(forKey: "catJamDebugStage")
        _model = State(initialValue: CatJamModel(services: services, defaults: .standard,
                                                 stage: requested > 0 ? requested : nil))
        #else
        _model = State(initialValue: CatJamModel(services: services))
        #endif
    }

    /// 狙った局面を描くための入口（静止画の確認・テスト用）。
    init(services: GameServices, model: CatJamModel) {
        self.services = services
        _model = State(initialValue: model)
    }

    public var body: some View {
        VStack(spacing: 10) {
            statusBar
            // クリアのカードは盤だけでなく下の操作の段まで広げて重ねる（盤の枠だけだとカードが入りきらず、
            // 中でスクロールしてしまう）。
            VStack(spacing: 10) {
                CatJamBoardView(model: model, isLocked: hintRescue.isWatching)
                    .overlay {
                        if case .garden(let start) = phase {
                            CatJamGardenScene(room: model.room,
                                              cats: model.board.cats.map { (coat: $0.coat, isKitten: $0.isKitten) },
                                              start: start) { finishGarden() }
                                .padding(6)
                                .transition(.opacity)
                        }
                    }
                    .layoutPriority(1)
                messageLine
                controls
            }
            .gameClearCard(isPresented: phase == .card, title: clearTitle, details: clearDetails,
                           primaryAction: nextStageAction)
            .layoutPriority(1)
            HowToPlayHint(.catJam, playLog: services.playLog)
            Spacer(minLength: 0)
            BannerSlot(ads: services.ads)
        }
        .padding()
        .gameChrome(title: tr("ねこのおでかけ"), review: services.review,
                    newGame: GameChromeNewGame(.restart, isDisabled: hintRescue.isWatching || (!model.hasProgressToLose && !model.isSolved),
                                               hasProgressToLose: model.hasProgressToLose) {
                        restart()
                    },
                    actions: [
                        GameChromeAction(tr("ステージを選ぶ"), systemImage: "square.grid.3x3.fill", isDisabled: hintRescue.isWatching) {
                            showsStageList = true
                        },
                    ])
        .howToPlay(HowToPlayGuide.catJam.illustrated(CatJamHowToFigures.items),
                   onPresent: { isHowToPlayOpen = true }, onDismiss: { isHowToPlayOpen = false })
        .sheet(isPresented: $showsStageList) {
            CatJamStageList(model: model) { number in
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
                Text(tr("ねこがみんな部屋に戻ります。"))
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
        .onChange(of: model.hintFailed) { _, failed in
            if failed { AccessibilityNotification.Announcement(hintFailedText).post() }
        }
        .gameTimerLifecycle(
            rescues: [hintRescue],
            isHeld: showsStageList || showsConfirmRestart || isHowToPlayOpen,
            pause: { model.pauseTimer() },
            resume: { model.resumeTimerIfNeeded() }
        )
        // 途中から再開した盤は手数が 1 以上なので、最初の 1 手で時計が動き出さない。開いた時点で動かす。
        .task { model.resumeTimerIfNeeded() }
        .onDisappear { model.cancelHintSearch() }
        #if DEBUG
        .task { await autoplayIfRequested() }
        #endif
    }

    // MARK: - 上の段（面・部屋・手数・★の目安）

    private var statusBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("ステージ %1$lld / %2$lld", model.stage, CatJamStages.count))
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
                HStack(spacing: 6) {
                    Label(tr("あと %lld 匹", model.board.remainingCats), systemImage: "pawprint.fill")
                        .labelStyle(.titleAndIcon)
                        .scaledFont(12, weight: .bold, design: .rounded, maxScale: 1.3)
                        .foregroundStyle(Theme.inkSubText)
                        .monospacedDigit()
                    starRow(model.isSolved || model.moves > 0 ? model.stars : 3, size: 12, dimmed: !model.isSolved)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .popCard(corner: Theme.cornerSmall)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ステージ %1$lld、%2$@。手数 %3$lld、最短 %4$lld。部屋に残っているねこ %5$lld 匹",
                               model.stage, model.room.name, model.moves, model.minimumMoves, model.board.remainingCats))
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

    /// クリアしたらおじさんの一言と★、ヒント・部屋の紹介・こつ。高さは常に確保して盤が跳ねないようにする。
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
            } else if model.isFindingHint {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("次の一手を考え中…"))
                        .scaledFont(14, weight: .bold, design: .rounded, maxScale: 1.3)
                        .foregroundStyle(Theme.ink)
                }
                .accessibilityElement(children: .combine)
            } else if model.hintFailed {
                notice(hintFailedText, systemImage: "questionmark.circle.fill", tint: Color(hex: 0xD9822B))
            } else if model.hint != nil {
                notice(tr("光っているねこを、矢印の向きへ動かそう"), systemImage: "lightbulb.fill", tint: Color(hex: 0xE0A030))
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
                Text(tipText)
                    .scaledFont(14, weight: .semibold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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

    /// こつ。寝ている猫がいる間はその話、毛色が多い面は首輪の印の話、ふだんはのれんの幅の話。
    private var tipText: String {
        let board = model.board
        if board.cats.indices.contains(where: { board.positions[$0] != nil && !board.isAwake($0) }) {
            return tr("ぐっすり寝ているねこは、ほかのねこを何手か動かすと起きるよ")
        }
        if model.showsCharms {
            return tr("首輪の印と、のれんの印が同じところへ出そう")
        }
        return tr("同じ毛色ののれんへ。のれんの幅に、ねこの体をそろえて滑らせよう")
    }

    private var hintFailedText: String {
        // 猫を滑らせる手はいつでも逆向きに戻せ、出た猫は邪魔を減らすだけなので、解けない形にはならない。
        // ここに来るのは、探す量の上限に届いたとき（ヒントの回数は減らしていない）。
        tr("次の一手をうまく見つけられなかった。少し動かしてから、もう一度ヒントを押してみて")
    }

    private var ojisanLine: String {
        switch model.stars {
        case 3: tr("最短でみんなおでかけできたね！ 外はぽかぽかだ")
        case 2: tr("いいおでかけ日和だねえ。もう少し近道もあるよ")
        default: tr("ふう、みんな出られた。いってらっしゃい")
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
                                   isEnabled: !hintRescue.isWatching && !model.isFindingHint,
                                   accessibilityLabel: model.needsAdForHint
                                       ? tr("ヒント、無料の回数は使い切りました。広告を見ると1回追加")
                                       : tr("ヒント、あと%lld回", model.hintsRemaining),
                                   accessibilityHint: tr("次に動かすねこと向きを光らせます")) {
                        requestHint()
                    },
                ],
                verticalPadding: 4
            )
        }
    }

    // MARK: - クリアのカード

    private var clearTitle: String {
        model.stage == CatJamStages.count ? tr("全部の部屋からおでかけできた！") : tr("クリア！")
    }

    private var clearDetails: [String] {
        var lines = [
            tr("ステージ %lld", model.stage),
            tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves),
            starsText(model.stars),
            tr("集めた★ %1$lld / %2$lld", model.totalStars, CatJamStages.count * 3),
        ]
        if model.improvedBest, model.bestMoves(for: model.stage) == model.moves, model.moves > model.minimumMoves {
            lines.append(tr("この面のいちばん少ない手数を更新"))
        }
        if let next = CatJamStages.all.first(where: { $0.number == model.stage + 1 }), next.opensRoom {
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
        guard !hintRescue.isWatching, !model.isSolved, !model.isFindingHint else { return }
        guard model.needsAdForHint else {
            withGameAnimation { model.useHint() }
            return
        }
        let serial = model.stageSerial
        hintRescue.request(services, gameID: CatJamModel.gameID, purpose: .hint, guardedBy: .checkedByGrant) {
            withGameAnimation { model.grantAdHint(forGame: serial) }
        }
    }

    /// クリアの演出（最後の 1 匹がお庭を歩いて去る → みんなでひなたぼっこ → カード）。
    /// Reduce Motion では歩く・集まる場面を飛ばして、少し間をおいてカード。
    private func playClear() {
        clearSerial += 1
        let serial = clearSerial
        AccessibilityNotification.Announcement(tr("みんなお庭へおでかけできた！ クリア")).post()
        phase = .walking
        Task { @MainActor in
            if reduceMotion {
                try? await Task.sleep(for: .milliseconds(500))
                guard clearSerial == serial, model.isSolved else { return }
                withGameAnimation { phase = .card }
                return
            }
            // 歩いて去る猫がお庭の端へ消えかけたころに場面を替える。
            try? await Task.sleep(for: .seconds(CatJamWalker.duration * 0.8))
            guard clearSerial == serial, model.isSolved else { return }
            withGameAnimation(.easeInOut(duration: 0.4)) { phase = .garden(start: Date()) }
        }
    }

    private func finishGarden() {
        guard case .garden = phase else { return }
        withGameAnimation { phase = .card }
    }

    private func resetPhase() {
        clearSerial += 1
        phase = .playing
    }

    #if DEBUG
    /// 動作確認用: `-catJamAutoplay YES` で、最短手順を 0.9 秒おきに指していく（演出の確認用）。
    private func autoplayIfRequested() async {
        guard UserDefaults.standard.bool(forKey: "catJamAutoplay") else { return }
        try? await Task.sleep(for: .seconds(1.2))
        while !Task.isCancelled, !model.isSolved {
            let board = model.board
            guard let move = await Task.detached(priority: .userInitiated, operation: { CatJamSolver.nextMove(board) }).value,
                  model.board == board else { return }
            withGameAnimation(.spring(response: 0.42, dampingFraction: 0.85)) {
                _ = model.move(move.cat, move.direction, distance: move.distance)
            }
            try? await Task.sleep(for: .seconds(0.9))
        }
    }
    #endif
}
