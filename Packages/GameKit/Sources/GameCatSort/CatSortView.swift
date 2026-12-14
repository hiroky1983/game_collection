import SwiftUI
import Core
import CoreCatArt

/// ねこの仕分けパズル（#3569・モック）の画面（遊び方は「ねこは液体」。4 案から残した 1 つ）。
///
/// 器をタップで選び（一番上の猫が上へ伸びる）、移動先をタップで注ぐ。できない手は器を軽く揺らして断る。
/// 盤は部屋（障子の窓・棚・畳）に器が並んだ 1 枚の絵（`CatSortBoardPainter`）。案内役は会長の猫（`CoreCatArt`）。
/// 盤の下に「元に戻す」「やり直し」とステージの切り替え、クリアしたら「次のステージ」。ライフ制・広告・解析・保存は無い。
struct CatSortView: View {
    private let services: GameServices
    private let rule: CatSortRule
    @State private var model: CatSortModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// 演出の起点の時刻（盤の絵は時刻から 1 コマずつ作る）。
    @State private var selectedAt = Date.distantPast
    @State private var pourAt = Date.distantPast
    @State private var rejectAt = Date.distantPast
    /// 演出の間だけ時計を動かす（終わったら止めて描き直しをやめる）。
    @State private var animating = false
    @State private var animationToken = 0
    /// 案内役の猫の一時的な反応（そろった・断った）。
    @State private var reaction: CatSortGuideMood?
    @State private var reactionToken = 0
    /// クリアのカードは、そろって眠る猫と会長の猫を少し見せてから出す。
    @State private var showsClearCard = false

    init(rule: CatSortRule, services: GameServices) {
        self.rule = rule
        self.services = services
        #if DEBUG
        _model = State(initialValue: CatSortModel(rule: rule, stage: Self.launchStage, board: CatSortDebugProbe.board))
        #else
        _model = State(initialValue: CatSortModel(rule: rule, stage: Self.launchStage))
        #endif
    }

    /// 動作確認用: 起動引数 `-catSortStage 12` でそのステージから始める（DEBUG のときだけ）。
    private static var launchStage: Int {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-catSortStage"), i + 1 < args.count, let stage = Int(args[i + 1]) {
            return stage
        }
        #endif
        return 1
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            guideRow
            board
                .gameClearCard(isPresented: showsClearCard && model.isSolved, title: tr("クリア！"),
                               details: [tr("ステージ %lld", model.stage), tr("手数 %lld", model.moves)],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            controls
            RecommendationArea(services: services, isFinished: model.isSolved, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: rule.title, review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        #if DEBUG
        .task { await debugAutoplay() }
        #endif
        .onChange(of: model.selected) { _, selected in
            if selected != nil { selectedAt = .now }
        }
        .onChange(of: model.isSolved) { _, solved in
            guard solved else { showsClearCard = false; return }
            let pour = CatSortMotion.totalDuration(count: model.lastMove?.count ?? 1)
            let delay = reduceMotion ? 0.3 : pour + CatSortMotion.clearCardDelay
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                if model.isSolved { withGameAnimation { showsClearCard = true } }
            }
        }
        .onChange(of: model.moveCount) { _, _ in
            pourAt = .now
            runAnimation(for: CatSortMotion.totalDuration(count: model.lastMove?.count ?? 1) + CatSortMotion.sparkleDuration)
            if model.completedStack != nil, !model.isSolved {
                // そろった猫が器に収まって寄り添ってから、案内役の会長の猫が喜ぶ。
                let move = model.moveCount
                let delay = reduceMotion ? 0 : CatSortMotion.totalDuration(count: model.lastMove?.count ?? 1)
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    if move == model.moveCount { react(.cheer) }
                }
            }
        }
        .onChange(of: model.rejectionCount) { _, _ in
            rejectAt = .now
            runAnimation(for: CatSortMotion.shakeDuration)
            react(.surprised)
            if let reason = model.rejection {
                AccessibilityNotification.Announcement(reason.message(rule: rule)).post()
            }
        }
    }

    // MARK: - 上の段（名前・手数・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                CatArt.image(.sleep)
                    .frame(width: 46, height: 30)
                    .accessibilityHidden(true)
                Text(rule.title)
                    .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(tr("手数 %lld", model.moves))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
                    .lineLimit(1)
            }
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
            HStack(spacing: 6) {
                Text(tr("ステージ %1$lld / %2$lld", model.stage, CatSortGenerator.stageCount))
                    .scaledFont(16, weight: .heavy, design: .rounded)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                ForEach(gimmickBadges, id: \.self) { symbol in
                    Image(systemName: symbol)
                        .scaledFont(13, weight: .bold)
                        .foregroundStyle(Theme.inkSubText)
                        .accessibilityHidden(true)
                }
            }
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

    /// ステージにある仕掛けの印（毛糸玉・箱）。
    private var gimmickBadges: [String] {
        let gimmicks = CatSortGenerator.spec(rule: rule, stage: model.stage).gimmicks
        return CatSortGimmick.allCases.filter(gimmicks.contains).map(\.symbol)
    }

    // MARK: - 案内（会長の猫と吹き出し）

    private var mood: CatSortGuideMood {
        if model.isSolved { return .won }
        if let reaction { return reaction }
        return model.selected == nil ? .calm : .ready
    }

    private var guideRow: some View {
        HStack(spacing: 8) {
            CatArt.image(mood.pose)
                .frame(width: 54, height: 46)
                .accessibilityHidden(true)
                .id(mood)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            Text(guideMessage)
                .scaledFont(14, weight: .semibold, design: .rounded, maxScale: 1.4)
                .foregroundStyle(model.rejection != nil && !model.isSolved ? Theme.coralText : Theme.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(Theme.cardBorder, lineWidth: 1))
                .shadow(color: Theme.cardShadow, radius: 4, y: 2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .gameAnimation(.spring(response: 0.3, dampingFraction: 0.7), value: mood)
    }

    /// 吹き出しの文。クリア → 断った理由 → そろった → 新しい仕掛けの説明（最初の 1 手まで）→ 遊び方 → 次にすること。
    private var guideMessage: String {
        if model.isSolved { return tr("クリア！ 次のステージへ進もう") }
        if let reason = model.rejection { return reason.message(rule: rule) }
        if reaction == .cheer { return tr("そろった！ 寄り添ってお昼寝中") }
        if model.selected == nil, model.moves == 0 {
            return model.introducedGimmick?.introduction ?? rule.howTo
        }
        return model.selected == nil ? tr("動かしたい%@をタップ", rule.containerName)
                                     : tr("置きたい%@をタップ", rule.containerName)
    }

    // MARK: - 盤

    private var board: some View {
        GeometryReader { geo in
            let layout = CatSortLayout(size: geo.size, capacities: model.board.capacities)
            #if DEBUG
            let _ = CatSortDebugProbe.log(layout)
            #endif
            TimelineView(AnimationTimelineSchedule(minimumInterval: nil, paused: !clockRunning)) { timeline in
                Canvas { context, _ in
                    CatSortBoardPainter.draw(frame(at: timeline.date), layout: layout, context: &context)
                }
            }
            .overlay {
                ForEach(model.board.stacks.indices, id: \.self) { index in
                    let hit = layout.hitRect(index)
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: hit.width, height: hit.height)
                        .position(x: hit.midX, y: hit.midY)
                        .onTapGesture { tap(index) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(accessibilityLabel(index))
                        .accessibilityAddTraits(model.selected == index ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { tap(index) }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if model.isSolved {
                    // クリア: 会長の猫が畳でごろん。
                    CatArt.image(.belly)
                        .frame(width: min(110, geo.size.width * 0.3), height: min(80, geo.size.height * 0.22))
                        .padding(8)
                        .accessibilityHidden(true)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
            .strokeBorder(Theme.cardBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 240)
    }

    private var clockRunning: Bool {
        !reduceMotion && (animating || model.selected != nil)
    }

    /// 時刻 `date` に見せる盤の 1 コマ。
    private func frame(at date: Date) -> CatSortFrame {
        var frame = CatSortFrame(board: model.board, selected: model.selected, dark: colorScheme == .dark)
        if model.selected != nil {
            if reduceMotion {
                frame.lift = 1
            } else {
                let t = date.timeIntervalSince(selectedAt)
                frame.lift = CatSortMotion.easeOut(CatSortMotion.clamp(t / CatSortMotion.liftDuration))
                frame.liftWobble = CGFloat(sin(t * 7))
            }
        }
        if !reduceMotion, let move = model.lastMove {
            let elapsed = date.timeIntervalSince(pourAt)
            let total = CatSortMotion.totalDuration(count: move.count)
            if elapsed < total {
                frame.pour = move
                frame.pourElapsed = elapsed
            }
            let afterPour = elapsed - total
            if let completed = model.completedStack, afterPour >= 0, afterPour < CatSortMotion.sparkleDuration {
                frame.sparkleIndex = completed
                frame.sparkle = CGFloat(afterPour / CatSortMotion.sparkleDuration)
            }
        }
        if let index = model.rejectedStack {
            let elapsed = date.timeIntervalSince(rejectAt)
            if elapsed < CatSortMotion.shakeDuration {
                frame.shakeIndex = index
                frame.shakeOffset = CatSortMotion.shake(CGFloat(elapsed / CatSortMotion.shakeDuration))
            }
        }
        return frame
    }

    #if DEBUG
    /// 動作確認用: 起動引数 `-catSortAutoplay 3` で、ソルバーの手順を 2 手すぐ指し、1.5 秒後に 3 手目を演出つきで指す
    /// （注いでいる途中・クリアの画面をシミュレータで撮るため）。`-catSortSelect` なら最後の手は選ぶところで止める。
    private func debugAutoplay() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-catSortAutoplay"), i + 1 < args.count, let count = Int(args[i + 1]),
              count > 0 else { return }
        let steps = Array(CatSortGenerator.puzzle(rule: rule, stage: model.stage).solution.prefix(count))
        for step in steps.dropLast() {
            model.tap(step.from)
            model.tap(step.to)
        }
        guard let last = steps.last else { return }
        try? await Task.sleep(for: .seconds(1.5))
        tap(last.from)
        guard !args.contains("-catSortSelect") else { return }
        try? await Task.sleep(for: .seconds(0.6))
        tap(last.to)
    }
    #endif

    private func runAnimation(for duration: TimeInterval) {
        guard !reduceMotion else { return }
        animationToken += 1
        let token = animationToken
        animating = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            if token == animationToken { animating = false }
        }
    }

    private func react(_ mood: CatSortGuideMood) {
        reactionToken += 1
        let token = reactionToken
        withGameAnimation { reaction = mood }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            if token == reactionToken { withGameAnimation { reaction = nil } }
        }
    }

    private func tap(_ index: Int) {
        withGameAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { model.tap(index) }
    }

    // MARK: - 盤の下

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
                Button { withGameAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { model.undo() } } label: {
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

    // MARK: - 読み上げ

    private func accessibilityLabel(_ index: Int) -> String {
        let board = model.board
        let items = board.stacks[index]
        var parts: [String] = []
        parts.append(items.isEmpty ? tr("空") : items.map(\.spokenName).joined(separator: ", "))
        if board.isComplete(index) { parts.append(tr("そろった")) }
        let name = CatSortVesselStyle.style(for: index, board: board).name
        return tr("%1$@ %2$lld、%3$@", name, index + 1, parts.joined(separator: ", "))
    }
}

/// 案内役の猫（会長の猫）の様子。
enum CatSortGuideMood: Hashable {
    /// ふだん（器を選ぶ前）。
    case calm
    /// 器を選んで、置き場所を待っている。
    case ready
    /// 器がそろった。
    case cheer
    /// できない手で断った。
    case surprised
    /// クリア。
    case won

    var pose: CatArt.Pose {
        switch self {
        case .calm: .sitFront
        case .ready: .pounce
        case .cheer: .sitUp
        case .surprised: .faceWow
        case .won: .stretch
        }
    }
}

extension CatSortGimmick {
    /// 初登場のステージで出す 1 行の説明。
    var introduction: String {
        switch self {
        case .sizes: tr("器の大きさはいろいろ。その器ちょうどに満杯でそろう")
        case .yarn: tr("毛糸玉は 1 個ずつ動く。空の器か毛糸玉の上に置けて、最後は全部かごへ")
        case .boxed: tr("箱入り猫は注げず 1 匹ずつ動く。毛色が同じならふつうの猫とそろう")
        }
    }

    /// ステージの横に出す印。
    var symbol: String {
        switch self {
        case .sizes: "ruler.fill"
        case .yarn: "basket.fill"
        case .boxed: "shippingbox.fill"
        }
    }
}

extension CatSortItem {
    /// 読み上げの名前。
    var spokenName: String {
        switch self {
        case .cat(let coat): coat.name
        case .boxed(let coat): tr("箱入りの%@", coat.name)
        case .yarn: tr("毛糸玉")
        }
    }
}
