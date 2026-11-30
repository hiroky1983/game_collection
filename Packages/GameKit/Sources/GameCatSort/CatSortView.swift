import SwiftUI
import Core

/// ねこの仕分けパズル（#3569・モック）の画面（遊び方は「ねこは液体」。4 案から残した 1 つ）。
///
/// 器をタップで選び（一番上の猫が持ち上がる）、移動先をタップで動かす。できない手は器を軽く揺らして断る。
/// 盤の下に「元に戻す」「やり直し」とステージの切り替え、クリアしたら「次のステージ」。ライフ制・広告・解析・保存は無い。
struct CatSortView: View {
    private let services: GameServices
    private let rule: CatSortRule
    @State private var model: CatSortModel
    @Namespace private var catSpace
    /// 器ごとの「揺れ」の回数（増やすと 1 回揺れる）。
    @State private var shakes: [Int: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(rule: CatSortRule, services: GameServices) {
        self.rule = rule
        self.services = services
        _model = State(initialValue: CatSortModel(rule: rule))
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            board
                .gameClearCard(isPresented: model.isSolved, title: tr("クリア！"),
                               details: [tr("ステージ %lld", model.stage), tr("手数 %lld", model.moves)],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            RecommendationArea(services: services, isFinished: model.isSolved, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: rule.title, review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.rejectionCount) { _, _ in
            guard let index = model.rejectedStack else { return }
            withGameAnimation(.linear(duration: 0.36)) { shakes[index, default: 0] += 1 }
            if let reason = model.rejection {
                AccessibilityNotification.Announcement(reason.message(rule: rule)).post()
            }
        }
    }

    // MARK: - 上の段（案の名前・1 行の遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(rule.title)
                    .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("手数 %lld", model.moves))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(rule.howTo)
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
            Text(tr("ステージ %1$lld / %2$lld", model.stage, CatSortGenerator.stageCount))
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

    private var board: some View {
        GeometryReader { geo in
            columnBoard(size: geo.size)
                .frame(width: geo.size.width, height: geo.size.height)
                .gameAnimation(.easeOut(duration: 0.12), value: model.selected)
        }
        .padding(10)
        .background(CatSortBackdrop())
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 220)
    }

    /// 縦に積む器。器が 6 つ以上なら 2 段に分ける。
    private func columnBoard(size: CGSize) -> some View {
        let count = model.board.stacks.count
        let rows = count > 5 ? 2 : 1
        let perRow = Int((Double(count) / Double(rows)).rounded(.up))
        let columnWidth = size.width / CGFloat(perRow)
        let rowHeight = size.height / CGFloat(rows)
        // 器の中の段数（持ち上げのぶんを足す）。
        let extra: CGFloat = 1.2
        // 器の幅は猫の 1.2 倍なので、列の幅に収まる大きさにする。
        let widthRatio: CGFloat = 0.74
        let catSize = max(14, min(columnWidth * widthRatio, (rowHeight - 16) / (CGFloat(model.board.capacity) + extra)))
        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(Array(stride(from: row * perRow, to: min(count, (row + 1) * perRow), by: 1)), id: \.self) { index in
                        column(index, catSize: catSize)
                            .frame(width: columnWidth, height: rowHeight)
                    }
                }
            }
        }
    }

    private func column(_ index: Int, catSize: CGFloat) -> some View {
        let cats = model.cats[index]
        let isSelected = model.selected == index
        let lifted = liftedCount(index)
        let complete = model.board.isComplete(index)
        return CatSortContainer(capacity: model.board.capacity, catSize: catSize,
                                isSelected: isSelected, isComplete: complete) {
            VStack(spacing: catSize * 0.04) {
                ForEach(Array(cats.enumerated().reversed()), id: \.element.id) { position, cat in
                    catView(cat, size: catSize)
                        .offset(y: isSelected && position >= cats.count - lifted ? -catSize * 0.4 : 0)
                }
            }
        }
        .modifier(CatSortShake(animatableData: CGFloat(shakes[index] ?? 0)))
        .contentShape(Rectangle())
        .onTapGesture { tap(index) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(index))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { tap(index) }
    }

    /// 猫 1 匹。器をまたいで同じ猫として動かす（`matchedGeometryEffect`）。注いだ猫がとろっと伸び縮みする。
    private func catView(_ cat: CatSortCat, size: CGFloat) -> some View {
        let pouring = !reduceMotion && model.lastMovedIDs.contains(cat.id)
        return CatSortCatFace(coat: cat.coat)
            .frame(width: size, height: size)
            .keyframeAnimator(initialValue: CatSortStretch(), trigger: model.moveCount) { content, value in
                content.scaleEffect(x: pouring ? value.x : 1, y: pouring ? value.y : 1, anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    CubicKeyframe(1.9, duration: 0.16)
                    CubicKeyframe(0.7, duration: 0.16)
                    SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
                }
                KeyframeTrack(\.x) {
                    CubicKeyframe(0.55, duration: 0.16)
                    CubicKeyframe(1.25, duration: 0.16)
                    SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
                }
            }
            .matchedGeometryEffect(id: cat.id, in: catSpace)
    }

    /// 選んだ器で持ち上げて見せる猫の数（上の同じ柄の連続）。
    private func liftedCount(_ index: Int) -> Int {
        guard model.selected == index else { return 0 }
        return model.board.topRunLength(index)
    }

    private func tap(_ index: Int) {
        withGameAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { model.tap(index) }
    }

    // MARK: - 盤の下

    /// 断った理由か、次にすること。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isSolved {
                Text(tr("クリア！ 次のステージへ進もう"))
                    .scaledFont(15, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.tealText)
            } else if let reason = model.rejection {
                Label(reason.message(rule: rule), systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.coralText)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            } else {
                Text(model.selected == nil ? tr("動かしたい%@をタップ", rule.containerName)
                                           : tr("置きたい%@をタップ", rule.containerName))
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
            }
        }
        .frame(minHeight: 32)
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
        let cats = model.board.stacks[index]
        var parts: [String] = []
        parts.append(cats.isEmpty ? tr("空") : cats.map(\.name).joined(separator: ", "))
        if model.board.isComplete(index) { parts.append(tr("そろった")) }
        return tr("%1$@ %2$lld、%3$@", rule.containerName, index + 1, parts.joined(separator: ", "))
    }
}

/// 注いだ猫の伸び縮み（横・縦の倍率）。
struct CatSortStretch {
    var x: CGFloat = 1
    var y: CGFloat = 1
}

/// 断ったときの横揺れ（`animatableData` を 1 増やすと 1 往復半揺れる）。
struct CatSortShake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(animatableData * .pi * 3), y: 0))
    }
}
