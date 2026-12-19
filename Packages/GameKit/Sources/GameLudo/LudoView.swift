import SwiftUI
import Core
import CoreCatArt

public struct LudoView: View {
    @State private var model: LudoModel
    private let services: GameServices
    @State private var showNewGame = false
    /// 「？」（遊び方）を開いているあいだ CPU の手番を止める（#3218）。
    @State private var isHowToPlayOpen = false
    @State private var showConfirmNewGame = false
    @State private var showResignConfirm = false
    /// 結果カードを閉じたか（#3059）。新しい対局が始まる（`gameOver` が偽に戻る）とリセットする。
    @State private var resultCardClosed = false

    // MARK: 演出（盤面・出目は Model が確定済み。ここは途中に何を見せるかだけ・`LudoMotion`）

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 駒が 1 マスずつ進む演出の今の位置。
    @State private var walk: LudoWalkState?
    /// 演出を見せ終えた手（見せ終えたら確定の盤面を出す）。
    @State private var finishedWalk: LudoWalkKey?
    /// サイコロが転がる演出の通し番号（`keyframeAnimator` のきっかけ）。
    @State private var rollSerial = 0
    @State private var isTumbling = false
    @State private var flickerTick = 0
    /// 最後に止まった目。CPU の手番が進んで Model の目が消えたあとも、誰が何を出したかを残して見せる。
    @State private var shownRoll: LudoShownRoll?
    /// 取った・ゴールしたマスの印。
    @State private var burst: LudoBurst?
    @State private var burstSerial = 0
    /// 案内役の猫の反応（取った・ゴール・取られた）。少しのあいだ見せて戻す。
    @State private var catReaction: LudoCatMood?
    @State private var reactionSerial = 0

    public init(services: GameServices) {
        self.services = services
        _model = State(initialValue: LudoModel(services: services))
    }

    public var body: some View {
        VStack(spacing: 10) {
            statusBar
            Spacer(minLength: 0)
            board
                .layoutPriority(1)
                .boardGameResultCard(isPresented: model.gameOver && !resultCardClosed) { resultCard }
            guideRow
            Spacer(minLength: 0)
            controlArea
            HowToPlayHint(.ludo, playLog: services.playLog)
            BannerSlot(ads: services.ads)
        }
        .gameAnimation(.none, value: model.gameOver)
        .onChange(of: model.gameOver) { _, over in
            if !over { resultCardClosed = false }
        }
        .padding(Theme.pad)
        .gameChrome(title: tr("ルドー"), review: services.review,
                    newGame: GameChromeNewGame(.match) {
                        if model.hasProgressToLose {
                            showConfirmNewGame = true
                        } else {
                            showNewGame = true
                        }
                    })
        .howToPlay(HowToPlayGuide.ludo.illustrated(LudoHowToFigures.items), onPresent: { isHowToPlayOpen = true }, onDismiss: { isHowToPlayOpen = false })
        .sheet(isPresented: $showNewGame) {
            LudoNewGameSheet(aiLevel: model.aiLevel) { level in
                model.newGame(aiLevel: level)
                showNewGame = false
            } onCancel: { showNewGame = false }
        }
        .dialogs { anchor in
            anchor.confirmationDialog(tr("新規対局しますか？"), isPresented: $showConfirmNewGame, titleVisibility: .visible) {
                Button(tr("終了して新規対局"), role: .destructive) { showNewGame = true }
                Button(tr("キャンセル"), role: .cancel) {}
            } message: {
                Text(tr("途中で終了すると対局データが失われます。"))
            }
        }
        .boardResignConfirmation(isPresented: $showResignConfirm) { model.resign() }
        .task(id: PausableTurn(key: model.aiTurnKey, paused: isHowToPlayOpen || showNewGame || isWalkPending)) {
            // 移動演出の途中で次のロールへ進むと `lastEvent` が置き換わり、着地後の印・猫の反応が出ない。
            guard !isHowToPlayOpen, !showNewGame, !isWalkPending else { return }
            guard await PausableTurn.waitWhileThinking({ model.isThinking }) else { return }
            await model.performAIMoveIfNeeded()
        }
        // CPU が動いた（パスした）ことを 1 回ずつ読み上げる（#3062）。
        .cpuMoveAnnouncement(key: model.aiTurnKey, cpuMoveKey: model.lastCPUMoveKey) {
            LudoAccessibility.cpuAnnouncement(event: model.lastEvent)
        }
        // 演出: 振った（振る前 → 動かす／パス）ら転がす。止まった目は残しておく。
        .onChange(of: model.phase) { old, new in
            guard old == .roll, new != .roll, model.die != nil else { return }
            if !reduceMotion {
                isTumbling = true
                rollSerial += 1
            }
        }
        .onChange(of: model.die) { _, die in
            if let die { shownRoll = LudoShownRoll(seat: model.currentSeat, value: die) }
        }
        .onChange(of: model.gameSerial) { _, _ in
            shownRoll = nil
            catReaction = nil
            burst = nil
        }
        .task(id: rollSerial) { await runTumble() }
        .task(id: pendingWalk) { await runWalk(pendingWalk) }
        .task(id: burst?.id) {
            guard burst != nil else { return }
            try? await Task.sleep(for: .seconds(LudoMotion.burstDuration + 0.05))
            if !Task.isCancelled { burst = nil }
        }
        .task(id: reactionSerial) {
            guard catReaction != nil else { return }
            try? await Task.sleep(for: .seconds(LudoMotion.reactionDuration))
            if !Task.isCancelled { catReaction = nil }
        }
        .task {
            if let die = model.die { shownRoll = LudoShownRoll(seat: model.currentSeat, value: die) }
            #if DEBUG
            // 撮影・動作確認用: `-ludoScenario midgame|endgame` で局面を差し替える。
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-ludoScenario"), i + 1 < args.count {
                model.applyDebugScenario(args[i + 1])
            }
            #endif
        }
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        GameStatusBar {
            if model.gameOver {
                TurnBadge(tr("終局"), kind: .finished)
            } else if model.isAITurn {
                TurnBadge(tr("%@（CPU）の番", model.currentSeat.name), kind: .cpu)
            } else {
                TurnBadge(isYourTurn: true)
            }
        } trailing: {
            // 手番の順（赤 → 緑 → 黄 → 青）の 4 つの駒。いまの席だけ大きく、白い輪で囲む。読み上げは左の札が担う。
            HStack(spacing: 6) {
                ForEach(LudoSeat.allCases, id: \.self) { seat in
                    let isCurrent = !model.gameOver && seat == model.currentSeat
                    LudoPieceView(seat: seat, diameter: isCurrent ? 22 : 14, isMovable: false, isLastMoved: false)
                        .opacity(isCurrent || model.gameOver ? 1 : 0.55)
                        .frame(width: 24, height: 26)
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// 盤の下の案内（猫の吹き出し）。
    private var statusMessage: String {
        if let winner = model.winner {
            return winner == model.humanSeat ? tr("ねこも大よろこび！") : tr("ねこはふて寝中…次こそ！")
        }
        if isTumbling, !model.isAITurn { return tr("サイコロを振っています…") }
        if model.phase == .pass, let event = model.lastEvent {
            switch event {
            case let .noMove(seat, die):
                return seat == model.humanSeat ? tr("%lld では動かせる駒がありません", die)
                                               : tr("%1$@は %2$lld で動かせません", seat.name, die)
            case let .threeSixes(seat):
                return seat == model.humanSeat ? tr("6 が 3 回続いたので交代です")
                                               : tr("%@は 6 が 3 回続いたので交代です", seat.name)
            case .moved:
                break
            }
        }
        if model.isAITurn { return tr("%@（CPU）の番です", model.currentSeat.name) }
        switch model.phase {
        case .roll:
            if model.sixesInRow > 0 { return tr("6 が出たので、もう 1 回振れます") }
            return tr("「振る」を押してサイコロを振ろう")
        case .move:
            return tr("光っている駒をタップして %lld マス進めよう", model.die ?? 0)
        case .pass:
            return " "
        }
    }

    // MARK: - Board

    /// 演出の途中なら、確定前の盤面（駒が通っているマス・取られる前の駒）。Reduce Motion では常に確定の盤面。
    private var displayedBoard: LudoBoard {
        guard !reduceMotion, let key = pendingWalk, key != finishedWalk else { return model.board }
        let step = walk?.key == key ? walk?.step ?? -1 : -1
        return LudoMotion.displayedBoard(final: model.board, move: key.move, step: step)
    }

    /// 駒の移動演出が終わるまでは振らせない（追加ロールで演出が途中で打ち切られるため）。
    private var canRollNow: Bool {
        model.canRoll && !isWalkPending
    }

    /// 駒の移動演出がまだ終わっていない（人間の追加ロールも CPU の次のロールも、これが済むまで待つ）。
    private var isWalkPending: Bool {
        LudoMotion.isWalkPending(pending: pendingWalk, finished: finishedWalk)
    }

    /// 直前に動いた手（演出のきっかけ）。
    private var pendingWalk: LudoWalkKey? {
        guard case let .moved(move) = model.lastEvent else { return nil }
        return LudoWalkKey(serial: model.gameSerial, move: move)
    }

    private var board: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let rim = max(6, side * 0.03)
            let inner = side - rim * 2
            let cell = inner / CGFloat(LudoGeometry.gridSize)
            ZStack {
                LudoWoodFrame(side: side)
                ZStack(alignment: .topLeading) {
                    LudoBoardCanvas(cell: cell, currentSeat: model.gameOver ? nil : model.currentSeat)
                    yardLabels(cell: cell)
                    pieces(cell: cell)
                    if let burst {
                        LudoBurstView(color: Color(hex: LudoBoardStyle.light(burst.seat)), diameter: cell * 1.6)
                            .id(burst.id)
                            .position(x: burst.center.x * cell, y: burst.center.y * cell)
                    }
                }
                .frame(width: inner, height: inner)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall * 0.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall * 0.5, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.28), lineWidth: 1))
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { val in
                            guard !model.isAITurn, !model.gameOver, model.phase == .move, !isTumbling else { return }
                            model.tap(atGrid: CGPoint(x: val.location.x / cell, y: val.location.y / cell))
                        }
                )
                .accessibilityRepresentation { accessibilityPieces }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// 陣地の縁に、誰の陣地かとゴールの数を出す。手番の席は札を白く抜く。
    private func yardLabels(cell: CGFloat) -> some View {
        ForEach(LudoSeat.allCases, id: \.self) { seat in
            let o = LudoGeometry.yardOrigin(seat)
            let who = seat == model.humanSeat ? tr("あなた") : tr("%@ CPU", seat.name)
            let isCurrent = !model.gameOver && seat == model.currentSeat
            VStack(spacing: 0) {
                Text(verbatim: who)
                    .font(.system(size: cell * 0.46, weight: .heavy, design: .rounded)) // fixed-size: 盤のマスに比例させる盤の部品
                    .foregroundStyle(isCurrent ? Color(hex: LudoBoardStyle.deep(seat)) : Color.white)
                    .padding(.horizontal, cell * 0.3)
                    .frame(height: cell * 0.62)
                    .background(Capsule().fill(isCurrent ? Color.white : Color.black.opacity(0.16)))
                    .frame(height: cell * 0.72)
                Spacer(minLength: 0)
                Text(tr("ゴール %lld/4", model.board.goalCount(seat)))
                    .font(.system(size: cell * 0.4, weight: .bold, design: .rounded)) // fixed-size: 盤のマスに比例させる盤の部品
                    .monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                    .frame(height: cell * 0.62)
                    .padding(.bottom, cell * 0.2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: cell * 5.4, height: cell * 6)
            .offset(x: (CGFloat(o.col) + 0.3) * cell, y: CGFloat(o.row) * cell)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func pieces(cell: CGFloat) -> some View {
        let placed = LudoPieceLayout.place(board: displayedBoard)
        let showsChoices = !model.isAITurn && !isTumbling
        let movable = showsChoices ? model.movablePieces : Set<Int>()
        let lastMoved: LudoPieceRef? = {
            if case let .moved(m) = model.lastEvent { return LudoPieceRef(seat: m.seat, piece: m.piece) }
            return nil
        }()
        return ForEach(placed, id: \.ref) { p in
            let isMovable = p.ref.seat == model.humanSeat && movable.contains(p.ref.piece)
            LudoPieceView(seat: p.ref.seat, diameter: cell * p.scale,
                          isMovable: isMovable, isLastMoved: lastMoved == p.ref)
                .position(x: p.center.x * cell, y: p.center.y * cell)
                .zIndex(lastMoved == p.ref ? 3 : (isMovable ? 2 : 1))
                .allowsHitTesting(false)
        }
    }

    /// VoiceOver 用の駒の一覧（#188）。描画も当たり判定もされず、支援技術にだけ見せる。
    private var accessibilityPieces: some View {
        let movable = model.movablePieces
        let disabled = model.gameOver || model.isAITurn || model.phase != .move
        return VStack(spacing: 0) {
            ForEach(0..<LudoBoard.piecesPerSeat, id: \.self) { piece in
                Button { model.tap(piece: piece) } label: { Color.clear.frame(width: 44, height: 44) }
                    .disabled(disabled || !movable.contains(piece))
                    .accessibilityLabel(LudoAccessibility.pieceLabel(
                        piece: piece, progress: model.board.position(model.humanSeat, piece),
                        isMovable: !disabled && movable.contains(piece)))
            }
            ForEach(LudoSeat.allCases.filter { $0 != model.humanSeat }, id: \.self) { seat in
                Text(LudoAccessibility.seatSummary(seat: seat, goal: model.board.goalCount(seat),
                                                   yard: model.board.yardCount(seat)))
            }
        }
    }

    // MARK: - 案内の行（猫・吹き出し・サイコロ）

    private var catMood: LudoCatMood {
        if let winner = model.winner { return winner == model.humanSeat ? .won : .lost }
        return catReaction ?? .calm
    }

    private var catPose: CatArt.Pose {
        switch catMood {
        case .calm:      return .faceNormal
        case .pounce:    return .pounce
        case .cheer:     return .sitUp
        case .surprised: return .faceWow
        case .won:       return .belly
        case .lost:      return .sleep
        }
    }

    private var guideRow: some View {
        HStack(spacing: 8) {
            CatArt.image(catPose)
                .frame(width: 54, height: 48)
                .accessibilityHidden(true)
            Text(statusMessage)
                .themeBody(14, weight: .semibold, maxScale: 1.4)
                .foregroundStyle(Theme.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous).strokeBorder(Theme.cardBorder, lineWidth: 1))
                .shadow(color: Theme.cardShadow, radius: 4, y: 2)
            dieTray
        }
        .frame(maxWidth: .infinity)
    }

    /// サイコロ置き場。振った席の色で縁取り、止まった目を残す。自分が振れるときは押して振れる（「振る」と同じ）。
    private var dieTray: some View {
        // いまの目（Model）を優先し、手番が進んで消えたら最後に止まった目を残す。
        let roll = model.die.map { LudoShownRoll(seat: model.currentSeat, value: $0) } ?? shownRoll
        let seat = model.gameOver ? (roll?.seat ?? model.humanSeat) : (isTumbling ? model.currentSeat : (roll?.seat ?? model.currentSeat))
        let isCurrentRoll = model.die != nil && roll?.seat == model.currentSeat
        let face = isTumbling ? LudoMotion.flickerFace(final: roll?.value ?? 1, tick: flickerTick) : (roll?.value ?? 6)
        return Button { withGameAnimation { model.roll() } } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(Color(hex: LudoBoardStyle.wash(seat)))
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(canRollNow ? Theme.teal : Color(hex: LudoBoardStyle.color(seat)),
                                  lineWidth: canRollNow ? 3.5 : 2.5)
                tumblingDie(face: face)
                    .frame(width: 40, height: 40)
                    .opacity(roll == nil ? 0.3 : (isCurrentRoll || isTumbling ? 1 : 0.6))
            }
            .frame(width: 62, height: 62)
        }
        .buttonStyle(.pop)
        .disabled(!canRollNow)
        .accessibilityLabel(canRollNow ? tr("振る")
                            : (model.die.map { tr("%1$@の目 %2$lld", model.currentSeat.name, $0) } ?? tr("サイコロはまだ振っていません")))
        .accessibilityHint(canRollNow ? tr("サイコロを振ります") : tr("いまは振れません"))
    }

    /// 転がる演出つきのサイコロ。Reduce Motion のときは跳ねも回転もしない（目は止まった目だけ）。
    @ViewBuilder
    private func tumblingDie(face: Int) -> some View {
        if reduceMotion {
            LudoDieFace(value: face)
        } else {
            LudoDieFace(value: face)
                .keyframeAnimator(initialValue: LudoDieTumble(), trigger: rollSerial) { content, frame in
                    content
                        .rotationEffect(.degrees(frame.angle))
                        .offset(y: frame.lift)
                } keyframes: { _ in
                    KeyframeTrack(\.lift) {
                        for s in LudoMotion.tumbleSegments { CubicKeyframe(s.lift, duration: s.duration) }
                    }
                    KeyframeTrack(\.angle) {
                        for s in LudoMotion.tumbleSegments { CubicKeyframe(s.angle, duration: s.duration) }
                    }
                }
        }
    }

    // MARK: - 演出の進行

    /// サイコロが転がる間、目を切り替える。終わったら止まった目を見せる。
    private func runTumble() async {
        guard rollSerial > 0, isTumbling else { return }
        let ticks = Int((LudoMotion.rollDuration / LudoMotion.flickerStep).rounded())
        for _ in 0..<ticks {
            try? await Task.sleep(for: .seconds(LudoMotion.flickerStep))
            if Task.isCancelled { return }
            flickerTick += 1
        }
        isTumbling = false
    }

    /// 駒を 1 マスずつ進め、着地したら取った・ゴールの印と猫の反応を出す。Reduce Motion では反応だけ。
    private func runWalk(_ key: LudoWalkKey?) async {
        guard let key, key != finishedWalk else { return }
        if !reduceMotion {
            let path = LudoMotion.walkPath(key.move)
            for step in path.indices {
                try? await Task.sleep(for: .seconds(LudoMotion.stepDuration))
                if Task.isCancelled { return }
                let landing = step == path.count - 1
                let duration = landing && !key.move.captures.isEmpty ? LudoMotion.returnDuration : LudoMotion.stepDuration * 0.9
                withGameAnimation(.easeOut(duration: duration)) { walk = LudoWalkState(key: key, step: step) }
            }
        }
        finishedWalk = key
        walk = nil
        let move = key.move
        if !reduceMotion, !move.captures.isEmpty || move.reachesGoal {
            burstSerial += 1
            burst = LudoBurst(id: burstSerial,
                              center: LudoGeometry.center(seat: move.seat, piece: move.piece, progress: move.to),
                              seat: move.seat)
        }
        if let reaction = LudoCatMood.reaction(to: move, human: model.humanSeat) {
            catReaction = reaction
            reactionSerial += 1
        }
    }

    // MARK: - Controls

    private var gameControls: some View {
        GameOverflowBar(
            menuItems: [
                GameControlMenuItem(id: "resign", title: tr("投了"), systemImage: "flag.fill", isDestructive: true) {
                    showResignConfirm = true
                }
            ],
            actions: [
                GameActionItem(
                    id: "roll", title: tr("振る"), systemImage: "dice.fill", role: .primary,
                    isEnabled: canRollNow,
                    accessibilityHint: canRollNow ? tr("サイコロを振ります") : tr("いまは振れません")
                ) { withGameAnimation { model.roll() } },
            ]
        )
    }

    @ViewBuilder
    private var resultCard: some View {
        if let winner = model.winner {
            BoardGameResultCard(
                verdict: winner == model.humanSeat ? .win : .loss,
                reason: winner == model.humanSeat
                    ? tr("4 つの駒をすべてゴールに入れました")
                    : (model.didResign ? tr("投了しました") : tr("%@（CPU）が先に 4 つゴールしました", winner.name)),
                details: [tr("あなたのゴール %lld/4", model.board.goalCount(model.humanSeat))],
                record: model.recordResult
            ) { resultCardClosed = true }
        }
    }

    /// 対局中（振る・投了）と終局後（もう一回・レコメンド）で中身が入れ替わるが、
    /// 高さは常に終局後の最大構成に揃える（#148。高さの担保は `GameControlArea`）。
    private var controlArea: some View {
        GameControlArea(isFinished: model.gameOver, services: services, ladder: ladder, showsPlayStreak: false) {
            GameReplayBar(
                onReplay: { model.newGame(aiLevel: model.aiLevel) },
                onChangeSettings: { showNewGame = true }
            )
        } playing: {
            gameControls
        }
    }

    /// 勝ちが続いたら一段上の強さを勧める（#722）。並びは開始シートの「CPUの強さ」と同じ。
    private var ladder: DifficultyLadderPrompt? {
        DifficultyLadderPrompt(result: model.recordResult,
                               currentLevel: CPUStrength.ladderIndex(forLevel: model.aiLevel),
                               levelLabels: CPUStrength.labels) { index in
            model.newGame(aiLevel: CPUStrength.level(atLadderIndex: index))
        }
    }
}

// MARK: - 演出の状態

/// 駒が進む演出の対象（対局の通し番号 + 手）。
struct LudoWalkKey: Hashable {
    let serial: Int
    let move: LudoMove
}

/// 駒が進む演出の今の位置（`LudoMotion.walkPath` の何番目まで進んだか）。
struct LudoWalkState: Equatable {
    let key: LudoWalkKey
    let step: Int
}

/// 置き場に残す止まった目（振った席と目）。
struct LudoShownRoll: Equatable {
    let seat: LudoSeat
    let value: Int
}

/// 取った・ゴールしたマスの印（マス単位の中心）。
struct LudoBurst: Equatable {
    let id: Int
    let center: CGPoint
    let seat: LudoSeat
}

// MARK: - New Game Sheet

struct LudoNewGameSheet: View {
    @State private var level: Int
    let onStart: (Int) -> Void
    let onCancel: () -> Void

    init(aiLevel: Int, onStart: @escaping (Int) -> Void, onCancel: @escaping () -> Void) {
        _level = State(initialValue: aiLevel)
        self.onStart = onStart
        self.onCancel = onCancel
    }

    var body: some View {
        GameSetupSheet(
            kind: .versus,
            onStart: { onStart(level) }, onCancel: onCancel
        ) {
            GameSetupSection(tr("CPUの強さ")) {
                // 説明は `LudoEngine.bestMove` の中身と一致させる（#416）。
                CPUStrengthPicker(level: $level, details: [
                    tr("でたらめに動かす"), tr("一番進んだ駒を動かす"), tr("ゴール・取る・安全マスを優先"), tr("取られる危険まで見る"),
                ])
            }
        }
    }
}
