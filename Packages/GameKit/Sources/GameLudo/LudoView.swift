import SwiftUI
import Core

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

    public init(services: GameServices) {
        self.services = services
        _model = State(initialValue: LudoModel(services: services))
    }

    public var body: some View {
        VStack(spacing: 8) {
            statusBar
            Spacer(minLength: 0)
            board
                .layoutPriority(1)
                .boardGameResultCard(isPresented: model.gameOver && !resultCardClosed) { resultCard }
            Text(statusMessage)
                .themeBody(14, weight: .semibold)
                .foregroundStyle(Theme.inkSubText)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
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
        .task(id: PausableTurn(key: model.aiTurnKey, paused: isHowToPlayOpen || showNewGame)) {
            guard !isHowToPlayOpen, !showNewGame else { return }
            guard await PausableTurn.waitWhileThinking({ model.isThinking }) else { return }
            await model.performAIMoveIfNeeded()
        }
        // CPU が動いた（パスした）ことを 1 回ずつ読み上げる（#3062）。
        .cpuMoveAnnouncement(key: model.aiTurnKey, cpuMoveKey: model.lastCPUMoveKey) {
            LudoAccessibility.cpuAnnouncement(event: model.lastEvent)
        }
        .task {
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
            HStack(spacing: 6) {
                if let die = model.die, !model.gameOver {
                    Circle()
                        .fill(Color(hex: LudoBoardStyle.color(model.currentSeat)))
                        .frame(width: 10, height: 10)
                    LudoDieFace(value: die)
                        .frame(width: 30, height: 30)
                }
            }
            .frame(minWidth: 46, minHeight: 30, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.die.map { tr("%1$@の目 %2$lld", model.currentSeat.name, $0) } ?? tr("サイコロはまだ振っていません"))
        }
    }

    /// 盤の下の案内。
    private var statusMessage: String {
        if model.gameOver { return " " }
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

    private var board: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(LudoGeometry.gridSize)
            ZStack(alignment: .topLeading) {
                LudoBoardCanvas(cell: cell)
                yardLabels(cell: cell)
                pieces(cell: cell)
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .stroke(Color(hex: LudoBoardStyle.line), lineWidth: 1.5))
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { val in
                        guard !model.isAITurn, !model.gameOver, model.phase == .move else { return }
                        model.tap(atGrid: CGPoint(x: val.location.x / cell, y: val.location.y / cell))
                    }
            )
            .accessibilityRepresentation { accessibilityPieces }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// 陣地の縁に、誰の陣地かとゴールの数を出す。
    private func yardLabels(cell: CGFloat) -> some View {
        ForEach(LudoSeat.allCases, id: \.self) { seat in
            let o = LudoGeometry.yardOrigin(seat)
            let who = seat == model.humanSeat ? tr("あなた") : tr("%@ CPU", seat.name)
            VStack(spacing: 0) {
                Text(verbatim: who)
                    .font(.system(size: cell * 0.5, weight: .heavy, design: .rounded)) // fixed-size: 盤のマスに比例させる盤の部品
                    .frame(height: cell)
                Spacer(minLength: 0)
                Text(tr("ゴール %lld/4", model.board.goalCount(seat)))
                    .font(.system(size: cell * 0.5, weight: .heavy, design: .rounded)) // fixed-size: 盤のマスに比例させる盤の部品
                    .monospacedDigit()
                    .frame(height: cell)
            }
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: cell * 6, height: cell * 6)
            .offset(x: CGFloat(o.col) * cell, y: CGFloat(o.row) * cell)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func pieces(cell: CGFloat) -> some View {
        let placed = LudoPieceLayout.place(board: model.board)
        let movable = model.isAITurn ? Set<Int>() : model.movablePieces
        let lastMoved: LudoPieceRef? = {
            if case let .moved(m) = model.lastEvent { return LudoPieceRef(seat: m.seat, piece: m.piece) }
            return nil
        }()
        return ForEach(placed, id: \.ref) { p in
            let isMovable = p.ref.seat == model.humanSeat && movable.contains(p.ref.piece)
            LudoPieceView(seat: p.ref.seat, diameter: cell * p.scale,
                          isMovable: isMovable, isLastMoved: lastMoved == p.ref)
                .position(x: p.center.x * cell, y: p.center.y * cell)
                .zIndex(isMovable ? 2 : 1)
                .allowsHitTesting(false)
        }
        .gameAnimation(.easeInOut(duration: 0.25), value: model.board)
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
                    isEnabled: model.canRoll,
                    accessibilityHint: model.canRoll ? tr("サイコロを振ります") : tr("いまは振れません")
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
                    : tr("%@（CPU）が先に 4 つゴールしました", winner.name),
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

// MARK: - 盤の色

/// 盤・駒の色。`Color` は成分を取り出せないので数値で持つ（`Theme.Hex` と同じ理由）。
public enum LudoBoardStyle {
    public static let paper: UInt32 = 0xFBF6EC
    public static let line: UInt32 = 0xC9BBA3
    public static let star: UInt32 = 0x9A8C78
    public static let red: UInt32 = 0xE0533F
    public static let green: UInt32 = 0x3E9F62
    public static let yellow: UInt32 = 0xE9A91E
    public static let blue: UInt32 = 0x3A78CF

    public static func color(_ seat: LudoSeat) -> UInt32 {
        switch seat {
        case .red:    return red
        case .green:  return green
        case .yellow: return yellow
        case .blue:   return blue
        }
    }
}

// MARK: - 駒の並べ方

/// 駒の描く位置（マス単位）。同じマスに複数の駒がいるときは、小さくして 2 × 2 に並べる。
public enum LudoPieceLayout {
    public struct Placed: Sendable {
        public let ref: LudoPieceRef
        public let center: CGPoint
        /// マスに対する駒の直径の割合。
        public let scale: CGFloat
    }

    public static let singleScale: CGFloat = 0.78
    public static let stackedScale: CGFloat = 0.5

    public static func place(board: LudoBoard) -> [Placed] {
        var groups: [String: [(LudoPieceRef, CGPoint)]] = [:]
        var order: [String] = []
        var result: [Placed] = []
        for seat in LudoSeat.allCases {
            for piece in 0..<LudoBoard.piecesPerSeat {
                let progress = board.position(seat, piece)
                let center = LudoGeometry.center(seat: seat, piece: piece, progress: progress)
                let ref = LudoPieceRef(seat: seat, piece: piece)
                if progress == LudoBoard.yard {
                    result.append(Placed(ref: ref, center: center, scale: singleScale))
                } else if progress == LudoBoard.goal {
                    result.append(Placed(ref: ref, center: center, scale: 0.42))
                } else {
                    let key = "\(Int(center.x * 2))-\(Int(center.y * 2))"
                    if groups[key] == nil { order.append(key) }
                    groups[key, default: []].append((ref, center))
                }
            }
        }
        for key in order {
            let members = groups[key]!
            if members.count == 1 {
                result.append(Placed(ref: members[0].0, center: members[0].1, scale: singleScale))
                continue
            }
            for (i, (ref, center)) in members.enumerated() {
                let slot = i % 4
                let dx: CGFloat = slot % 2 == 0 ? -0.22 : 0.22
                let dy: CGFloat = slot < 2 ? -0.22 : 0.22
                result.append(Placed(ref: ref, center: CGPoint(x: center.x + dx, y: center.y + dy), scale: stackedScale))
            }
        }
        return result
    }
}

// MARK: - 盤の描画

/// 盤（陣地・外周・★・ゴールの直線・中央のゴール）。駒は上に別の View で重ねる（位置をアニメーションさせるため）。
struct LudoBoardCanvas: View {
    let cell: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            let n = CGFloat(LudoGeometry.gridSize)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: n * cell, height: n * cell)),
                     with: .color(Color(hex: LudoBoardStyle.paper)))

            func rect(_ c: LudoGeometry.Cell) -> CGRect {
                CGRect(x: CGFloat(c.col) * cell, y: CGFloat(c.row) * cell, width: cell, height: cell)
            }
            let lineColor = Color(hex: LudoBoardStyle.line)

            // 陣地（6 × 6 の色の区画 + 白い庭 + 駒の置き場）。
            for seat in LudoSeat.allCases {
                let o = LudoGeometry.yardOrigin(seat)
                let color = Color(hex: LudoBoardStyle.color(seat))
                ctx.fill(Path(CGRect(x: CGFloat(o.col) * cell, y: CGFloat(o.row) * cell, width: cell * 6, height: cell * 6)),
                         with: .color(color))
                let inner = CGRect(x: (CGFloat(o.col) + 1) * cell, y: (CGFloat(o.row) + 1) * cell, width: cell * 4, height: cell * 4)
                ctx.fill(Path(roundedRect: inner, cornerRadius: cell * 0.5), with: .color(.white))
                for piece in 0..<LudoBoard.piecesPerSeat {
                    let p = LudoGeometry.yardSpot(seat, piece: piece)
                    let r = cell * 0.55
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x * cell - r, y: p.y * cell - r, width: r * 2, height: r * 2)),
                             with: .color(color.opacity(0.22)))
                }
            }

            // 外周。スタートマスはその色で塗る。
            let startColors = Dictionary(uniqueKeysWithValues: LudoSeat.allCases.map { ($0.startTrackIndex, $0) })
            for (index, c) in LudoGeometry.track.enumerated() {
                let r = rect(c)
                if let seat = startColors[index] {
                    ctx.fill(Path(r), with: .color(Color(hex: LudoBoardStyle.color(seat))))
                } else {
                    ctx.fill(Path(r), with: .color(.white))
                }
                ctx.stroke(Path(r), with: .color(lineColor), lineWidth: 0.75)
                if LudoGeometry.starTrackIndices.contains(index) {
                    ctx.fill(Self.starPath(in: r.insetBy(dx: cell * 0.14, dy: cell * 0.14)),
                             with: .color(Color(hex: LudoBoardStyle.star)))
                }
                if startColors[index] != nil {
                    // スタートマスにも安全の印（白い★）。
                    ctx.fill(Self.starPath(in: r.insetBy(dx: cell * 0.2, dy: cell * 0.2)), with: .color(.white.opacity(0.85)))
                }
            }

            // ゴール手前の直線。
            for seat in LudoSeat.allCases {
                for c in LudoGeometry.homeColumn(seat) {
                    let r = rect(c)
                    ctx.fill(Path(r), with: .color(Color(hex: LudoBoardStyle.color(seat))))
                    ctx.stroke(Path(r), with: .color(lineColor), lineWidth: 0.75)
                }
            }

            // 中央のゴール（4 色の三角）。
            let lo = 6 * cell, hi = 9 * cell, mid = 7.5 * cell
            let triangles: [(LudoSeat, [CGPoint])] = [
                (.green, [CGPoint(x: lo, y: lo), CGPoint(x: lo, y: hi)]),
                (.yellow, [CGPoint(x: lo, y: lo), CGPoint(x: hi, y: lo)]),
                (.blue, [CGPoint(x: hi, y: lo), CGPoint(x: hi, y: hi)]),
                (.red, [CGPoint(x: lo, y: hi), CGPoint(x: hi, y: hi)]),
            ]
            for (seat, pts) in triangles {
                var path = Path()
                path.move(to: pts[0])
                path.addLine(to: pts[1])
                path.addLine(to: CGPoint(x: mid, y: mid))
                path.closeSubpath()
                ctx.fill(path, with: .color(Color(hex: LudoBoardStyle.color(seat))))
                ctx.stroke(path, with: .color(.white.opacity(0.6)), lineWidth: 1)
            }
        }
        .frame(width: cell * CGFloat(LudoGeometry.gridSize), height: cell * CGFloat(LudoGeometry.gridSize))
        .accessibilityHidden(true)
    }

    /// 五芒星。
    static func starPath(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.45
        for i in 0..<10 {
            let r = i % 2 == 0 ? outer : inner
            let a = -Double.pi / 2 + Double(i) * Double.pi / 5
            let p = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// 駒 1 つ。動かせる駒は青緑の太い輪、直前に動いた駒は黄の輪（どちらも静止の印。Reduce Motion でも同じ見た目）。
struct LudoPieceView: View {
    let seat: LudoSeat
    let diameter: CGFloat
    let isMovable: Bool
    let isLastMoved: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.22))
                .offset(y: diameter * 0.06)
            Circle()
                .fill(Color(hex: LudoBoardStyle.color(seat)))
            Circle()
                .strokeBorder(Color.white, lineWidth: max(1.5, diameter * 0.1))
            Circle()
                .fill(Color.white.opacity(0.35))
                .frame(width: diameter * 0.34, height: diameter * 0.34)
            if isLastMoved {
                Circle()
                    .strokeBorder(Theme.yellow, lineWidth: 2.5)
                    .padding(-3)
            }
            if isMovable {
                Circle()
                    .strokeBorder(Theme.teal, lineWidth: 3.5)
                    .padding(-5)
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

/// サイコロ 1 個（目 1〜6）。
struct LudoDieFace: View {
    let value: Int

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
                        .stroke(Color.black.opacity(0.3), lineWidth: 1))
                ForEach(Array(LudoDieFace.pips(value).enumerated()), id: \.offset) { _, p in
                    Circle()
                        .fill(Color(hex: 0x2B2624))
                        .frame(width: s * 0.18, height: s * 0.18)
                        .position(x: p.x * s, y: p.y * s)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// 目 1〜6 の点の位置（0〜1 の座標）。
    static func pips(_ value: Int) -> [CGPoint] {
        let l: CGFloat = 0.25, c: CGFloat = 0.5, r: CGFloat = 0.75
        switch value {
        case 1: return [CGPoint(x: c, y: c)]
        case 2: return [CGPoint(x: l, y: l), CGPoint(x: r, y: r)]
        case 3: return [CGPoint(x: l, y: l), CGPoint(x: c, y: c), CGPoint(x: r, y: r)]
        case 4: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        case 5: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: c, y: c), CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        case 6: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: l, y: c), CGPoint(x: r, y: c), CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        default: return []
        }
    }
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
