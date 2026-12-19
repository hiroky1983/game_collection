import SwiftUI
import Core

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
/// みんながお庭に集まってひなたぼっこする場面のあとクリアのカード。面（いまは難しさの幅を見る 5 面）を 3 部屋に分け、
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
        // 進み具合の保存（`CatJamProgress` の `currentStageKey`）とは別のキーにして、指定の無いときは続きから。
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
            CatJamBoardView(model: model, isLocked: hintRescue.isWatching || model.isTimedOut)
                .overlay {
                    if case .garden(let start) = phase {
                        CatJamGardenScene(room: model.room,
                                          cats: model.board.cats.map { (coat: $0.coat, isKitten: $0.isKitten) },
                                          start: start) { finishGarden() }
                            .padding(6)
                            .transition(.opacity)
                    }
                }
                // クリアと時間切れは盤に重ねる共通のカードで示す（#1755・ほかのゲームと同じ大きさ・同じ置き方）。
                // 載せる行はタイムとベストだけにして、盤の枠の中に収める。
                .gameClearCard(isPresented: phase == .card || model.isTimedOut,
                               title: model.isTimedOut ? tr("時間切れ") : clearTitle,
                               details: model.isTimedOut ? timeOutDetails : clearDetails,
                               primaryAction: model.isTimedOut ? retryAction : nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            HowToPlayHint(.catJam, playLog: services.playLog)
            Spacer(minLength: 0)
            BannerSlot(ads: services.ads)
        }
        .padding()
        .gameChrome(title: tr("ねこのおでかけ"), review: services.review,
                    newGame: GameChromeNewGame(.restart, isDisabled: hintRescue.isWatching || (!model.hasProgressToLose && !model.isFinished),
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
        .onChange(of: model.isTimedOut) { _, timedOut in
            if timedOut { AccessibilityNotification.Announcement(tr("時間切れ")).post() }
        }
        .onChange(of: model.hintFailed) { _, failed in
            if failed { AccessibilityNotification.Announcement(hintFailedText).post() }
        }
        .gameTimerLifecycle(
            rescues: [hintRescue],
            isHeld: showsStageList || showsConfirmRestart || isHowToPlayOpen,
            pause: { model.pauseTimer() },
            resume: { model.resumeTimerIfNeeded() }
        )
        // 時計は面を開いた時点から動かす（制限時間の中で解く）。
        .task { model.resumeTimerIfNeeded() }
        .onDisappear { model.cancelHintSearch() }
        #if DEBUG
        .task { await autoplayIfRequested() }
        #endif
    }

    // MARK: - 上の段（面・部屋・残り時間）

    private var statusBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("ステージ %1$lld / %2$lld", model.stage, CatJamStages.count))
                    .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text(tr("%1$@・%2$@", model.room.name, model.currentStage.sizeText))
                    .scaledFont(13, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Label(tr("残り %@", CatJamClock.text(model.remainingSeconds)), systemImage: "clock")
                    .labelStyle(.titleAndIcon)
                    .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(isHurrying ? Theme.coralText : Theme.ink)
                    .monospacedDigit()
                Label(tr("あと %lld 匹", model.board.remainingCats), systemImage: "pawprint.fill")
                    .labelStyle(.titleAndIcon)
                    .scaledFont(12, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .popCard(corner: Theme.cornerSmall)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ステージ %1$lld、%2$@。残り %3$@。部屋に残っているねこ %4$lld 匹",
                               model.stage, model.room.name, CatJamClock.spoken(model.remainingSeconds),
                               model.board.remainingCats))
    }

    /// 残り 10 秒を切ったら時計を赤くする。
    private var isHurrying: Bool { !model.isFinished && model.remainingSeconds <= 10 }

    // MARK: - 盤の下の一言

    /// ヒント・部屋の紹介・こつ。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isFinished {
                // クリア・時間切れのあとは何も出さない（カードと下の段のボタンだけ）。高さは保つ。
                Color.clear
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

    // MARK: - 操作の段

    /// クリア後はレコメンド（と難易度の階段）の枠も同じ場所に出す。連続日数の 1 行はクリアのカードが出すので二重にしない。
    private var controls: some View {
        GameControlArea(isFinished: model.isFinished, services: services, showsPlayStreak: false) {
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
        model.clearedCount == CatJamStages.count ? tr("全部の部屋からおでかけできた！") : tr("ステージ %lld クリア！", model.stage)
    }

    /// クリアのカードの行。タイム（制限時間）と、ベスト（更新したらその一言）。
    private var clearDetails: [String] {
        var rows = [tr("タイム %1$@（制限 %2$@）", CatJamClock.text(model.elapsedSeconds), CatJamClock.text(model.timeLimit))]
        if model.improvedBest {
            rows.append(tr("ベスト更新！"))
        } else if let best = model.bestSeconds(for: model.stage) {
            rows.append(tr("ベスト %@", CatJamClock.text(best)))
        }
        return rows
    }

    /// 時間切れのカードの行。
    private var timeOutDetails: [String] {
        [tr("あと %lld 匹だった", model.board.remainingCats)]
    }

    private var retryAction: GameClearCard.PrimaryAction {
        GameClearCard.PrimaryAction(title: tr("もう一回"), hint: tr("同じステージを最初から始めます")) {
            restart()
        }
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
