import SwiftUI
import Core
import CoreCatArt
import CoreOjisanPixel

/// ねこのお散歩（一筆書き・企画倉庫のモック）の画面。
///
/// 会長の猫を指でなぞって、おじさんの家の床を 1 マスずつ歩かせる。通ったマスには毛糸が残り、二度と通れない。
/// 空いているマスを全部通ったらクリアで、猫が最後のマスで丸くなって寝る。VoiceOver ではマスをダブルタップで 1 歩ずつ進める。
/// 広告・解析・中断データの保存はつながない（モック）。
struct CatWalkView: View {
    private let services: GameServices
    @State private var model = CatWalkModel()
    /// いまのなぞりの始点。始点が変わったら新しいなぞりとみなして `beginStroke` を呼ぶ
    /// （割り込みで `onEnded` が来ずに終わったなぞりがあっても、次のなぞりを取りこぼさない）。
    @State private var strokeStart: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(services: GameServices) {
        self.services = services
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            board
                .gameClearCard(isPresented: model.isSolved, title: tr("クリア！"),
                               details: [tr("ステージ %lld", model.stage), tr("歩数 %lld", model.path.count - 1)],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            RecommendationArea(services: services, isFinished: model.isSolved, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: tr("ねこのお散歩"), review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.rejectionCount) { _, _ in
            if let reason = model.rejection {
                AccessibilityNotification.Announcement(reason.message).post()
            }
        }
        .onChange(of: model.isSolved) { _, solved in
            if solved {
                AccessibilityNotification.Announcement(tr("全部まわったね。ゆっくりおやすみ")).post()
            }
        }
    }

    // MARK: - 上の段（名前・遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("ねこのお散歩"))
                    .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("残り %lld マス", model.remaining))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(tr("寝床の猫を指でなぞって歩かせよう。空いているマスを全部 1 回ずつ通ればクリア。毛糸の残ったマスはもう通れないよ。"))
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
            Text(tr("ステージ %1$lld / %2$lld", model.stage, CatWalkStageBank.stageCount))
                .scaledFont(16, weight: .heavy, design: .rounded)
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .frame(maxWidth: .infinity)
            Button {
                withGameAnimation { model.startStage(model.stage + 1) }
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

    /// 盤の外枠。マスの大きさは幅と高さの両方に収まる方で決める（SE でも Pro Max でもはみ出さない）。
    private var board: some View {
        GeometryReader { geo in
            let puzzle = model.puzzle
            let cellSide = max(8, min(geo.size.width / CGFloat(puzzle.width), geo.size.height / CGFloat(puzzle.height)))
            let boardSize = CGSize(width: cellSide * CGFloat(puzzle.width), height: cellSide * CGFloat(puzzle.height))
            ZStack(alignment: .topLeading) {
                CatWalkFloor(puzzle: puzzle, visited: Set(model.path), cellSide: cellSide)
                nextStepMarks(cellSide: cellSide)
                CatWalkYarn(puzzle: puzzle, path: model.path, cellSide: cellSide)
                catOnHead(cellSide: cellSide)
                accessibilityCells(cellSide: cellSide)
            }
            .frame(width: boardSize.width, height: boardSize.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(dragGesture(cellSide: cellSide))
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(10)
        .background(
            LinearGradient(colors: [Color(hex: 0xFBEFD9), Color(hex: 0xE9D2AE)], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 220)
    }

    private func center(_ cell: Int, cellSide: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(model.puzzle.col(cell)) + 0.5) * cellSide,
                y: (CGFloat(model.puzzle.row(cell)) + 0.5) * cellSide)
    }

    /// 猫が次に歩けるマスに、うすい足あとを出す（どこへ行けるかを絵で示す）。
    private func nextStepMarks(cellSide: CGFloat) -> some View {
        let next = model.isSolved ? [] : model.puzzle.neighbors(model.head).filter {
            CatWalkRules.canStep(model.puzzle, path: model.path, to: $0)
        }
        return ForEach(next, id: \.self) { cell in
            Image(systemName: "pawprint.fill")
                .resizable().scaledToFit()
                .foregroundStyle(Color(hex: 0x9C7A54).opacity(0.35))
                .frame(width: cellSide * 0.32, height: cellSide * 0.32)
                .position(center(cell, cellSide: cellSide))
                .accessibilityHidden(true)
        }
    }

    /// 道の先頭を歩く猫。出発前は正面に座り、歩き出したら横向き（歩いた向きに反転）、クリアしたら丸くなって寝る。
    private func catOnHead(cellSide: CGFloat) -> some View {
        let pose: CatArt.Pose = model.isSolved ? .sleep : (model.path.count == 1 ? .sitFront : .sitSide)
        let size = cellSide * (model.isSolved ? 1.25 : 1.0)
        return CatArt.image(pose)
            .frame(width: size, height: size)
            // 横向きの絵は左向きなので、右へ歩いたときは反転する。
            .scaleEffect(x: pose == .sitSide && model.facesRight ? -1 : 1, y: 1)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .position(center(model.head, cellSide: cellSide))
            .gameAnimation(.spring(response: 0.22, dampingFraction: 0.8), value: model.head)
            .gameAnimation(.spring(response: 0.45, dampingFraction: 0.6), value: model.isSolved)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 指の位置のマス。盤の外なら nil。
    private func cell(at point: CGPoint, cellSide: CGFloat) -> Int? {
        let col = Int((point.x / cellSide).rounded(.down))
        let row = Int((point.y / cellSide).rounded(.down))
        guard (0..<model.puzzle.width).contains(col), (0..<model.puzzle.height).contains(row) else { return nil }
        return row * model.puzzle.width + col
    }

    private func dragGesture(cellSide: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !model.isSolved else { return }
                if strokeStart != value.startLocation {
                    strokeStart = value.startLocation
                    if let start = cell(at: value.startLocation, cellSide: cellSide) {
                        model.beginStroke(at: start)
                    }
                }
                if let current = cell(at: value.location, cellSide: cellSide) {
                    model.extendStroke(to: current)
                }
            }
            .onEnded { _ in
                strokeStart = nil
                model.endStroke()
            }
    }

    /// VoiceOver 用のマスの並び。見た目は上の層で描き、読み上げと操作（ダブルタップで 1 歩）だけをここに置く。
    private func accessibilityCells(cellSide: CGFloat) -> some View {
        ForEach(0..<model.puzzle.cellCount, id: \.self) { cell in
            Color.clear
                .frame(width: cellSide, height: cellSide)
                .offset(x: CGFloat(model.puzzle.col(cell)) * cellSide, y: CGFloat(model.puzzle.row(cell)) * cellSide)
                .accessibilityElement()
                .accessibilityLabel(CatWalkAccessibility.cellLabel(model.puzzle, path: model.path, cell: cell))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { withGameAnimation { model.tap(cell) } }
        }
    }

    // MARK: - 盤の下

    /// 歩けなかった理由か、クリアのおじさんの一言。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isSolved {
                HStack(spacing: 10) {
                    OjisanPixel.faceImage(.cheer)
                        .frame(width: 40, height: 37.5)
                    Text(tr("全部まわったね。ゆっくりおやすみ"))
                        .scaledFont(15, weight: .bold, design: .rounded, maxScale: 1.4)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .popCard(corner: Theme.cornerSmall)
                }
                .accessibilityElement(children: .combine)
                .transition(.opacity.gameAnimation(.easeOut(duration: 0.3), reduceMotion: reduceMotion))
            } else if let reason = model.rejection {
                Label(reason.message, systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.coralText)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            } else {
                Text(model.path.count == 1 ? tr("寝床の猫から、となりのマスへなぞってみよう")
                                           : tr("戻りたいときは、通ってきた毛糸をなぞり戻そう"))
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 40)
    }

    private var controls: some View {
        HStack(spacing: 10) {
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
                Button { withGameAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { model.undo() } } label: {
                    Label(tr("元に戻す"), systemImage: "arrow.uturn.backward")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.undo, shape: .block))
                .disabled(!model.canUndo)
                Button { withGameAnimation { model.restart() } } label: {
                    Label(tr("やり直し"), systemImage: "arrow.counterclockwise")
                        .scaledFont(16, weight: .bold, design: .rounded)
                }
                .buttonStyle(.game(.skip, shape: .block))
                .disabled(model.path.count == 1)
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
}

// MARK: - 盤の絵

/// 床（板張りのマス目）・家具・寝床。
struct CatWalkFloor: View {
    let puzzle: CatWalkPuzzle
    let visited: Set<Int>
    let cellSide: CGFloat

    /// 家具の絵（マスの番号で決まった順に選ぶ。乱数は使わない）。
    private static let furniture = ["sofa.fill", "chair.lounge.fill", "lamp.floor.fill", "cabinet.fill",
                                    "tv.fill", "washer.fill", "chair.fill", "books.vertical.fill"]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<puzzle.cellCount, id: \.self) { cell in
                tile(cell)
                    .frame(width: cellSide, height: cellSide)
                    .offset(x: CGFloat(puzzle.col(cell)) * cellSide, y: CGFloat(puzzle.row(cell)) * cellSide)
            }
        }
        .frame(width: cellSide * CGFloat(puzzle.width), height: cellSide * CGFloat(puzzle.height), alignment: .topLeading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func tile(_ cell: Int) -> some View {
        let light = (puzzle.row(cell) + puzzle.col(cell)).isMultiple(of: 2)
        let wood = light ? Color(hex: 0xF3DDB8) : Color(hex: 0xEACD9F)
        ZStack {
            Rectangle().fill(visited.contains(cell) ? Color(hex: 0xFCE9E4) : wood)
            Rectangle().stroke(Color(hex: 0xC9A47A).opacity(0.55), lineWidth: 0.8)
            if puzzle.blocked.contains(cell) {
                RoundedRectangle(cornerRadius: cellSide * 0.14, style: .continuous)
                    .fill(Color(hex: 0x8A6A4A))
                    .padding(cellSide * 0.06)
                Image(systemName: Self.furniture[(cell * 5 + 3) % Self.furniture.count])
                    .resizable().scaledToFit()
                    .foregroundStyle(Color(hex: 0xF7E6CC))
                    .padding(cellSide * 0.24)
            } else if cell == puzzle.start {
                // 猫の寝床（ふかふかのクッション）。
                Ellipse()
                    .fill(Color(hex: 0xF4A9B8))
                    .overlay(Ellipse().strokeBorder(Color(hex: 0xD97A8F), lineWidth: max(1, cellSide * 0.05)))
                    .frame(width: cellSide * 0.86, height: cellSide * 0.62)
                    .offset(y: cellSide * 0.12)
            }
        }
    }
}

/// 猫が通った道に残る毛糸（赤い太い線に、撚りの見える細い破線を重ねる）。
struct CatWalkYarn: View {
    let puzzle: CatWalkPuzzle
    let path: [Int]
    let cellSide: CGFloat

    private func center(_ cell: Int) -> CGPoint {
        CGPoint(x: (CGFloat(puzzle.col(cell)) + 0.5) * cellSide, y: (CGFloat(puzzle.row(cell)) + 0.5) * cellSide)
    }

    var body: some View {
        let line = Path { p in
            guard let first = path.first else { return }
            p.move(to: center(first))
            for cell in path.dropFirst() { p.addLine(to: center(cell)) }
        }
        ZStack {
            line.stroke(Color(hex: 0xD9475B),
                        style: StrokeStyle(lineWidth: cellSide * 0.2, lineCap: .round, lineJoin: .round))
            line.stroke(Color(hex: 0xF5A3AE),
                        style: StrokeStyle(lineWidth: cellSide * 0.06, lineCap: .round, lineJoin: .round,
                                           dash: [cellSide * 0.12, cellSide * 0.1]))
        }
        .frame(width: cellSide * CGFloat(puzzle.width), height: cellSide * CGFloat(puzzle.height), alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 文言

extension CatWalkRejection {
    var message: String {
        switch self {
        case .furniture: tr("家具があって通れないよ")
        case .visited: tr("毛糸のあるマスはもう通れないよ")
        case .notAdjacent: tr("猫のとなりのマスを選んでね")
        }
    }
}

/// VoiceOver の読み上げ。
enum CatWalkAccessibility {
    /// 「3 行 4 列、毛糸あり」のように、位置とそのマスの様子を読む。
    static func cellLabel(_ puzzle: CatWalkPuzzle, path: [Int], cell: Int) -> String {
        let position = tr("%1$lld 行 %2$lld 列", puzzle.row(cell) + 1, puzzle.col(cell) + 1)
        let state: String
        if cell == path.last {
            state = CatWalkRules.isSolved(puzzle, path: path) ? tr("猫が寝ている") : tr("猫がいる")
        } else if puzzle.blocked.contains(cell) {
            state = tr("家具")
        } else if path.contains(cell) {
            state = cell == puzzle.start ? tr("寝床、毛糸あり") : tr("毛糸あり")
        } else if CatWalkRules.canStep(puzzle, path: path, to: cell) {
            state = tr("次に歩ける")
        } else {
            state = tr("空き")
        }
        return tr("%1$@、%2$@", position, state)
    }
}
