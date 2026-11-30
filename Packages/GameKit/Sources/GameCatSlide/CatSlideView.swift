import SwiftUI
import Core
import CoreCatArt
import CoreOjisanPixel

/// ねこの通り道（企画倉庫のデモ）の画面。
///
/// 家具をドラッグで自分の向きにだけ滑らせ（何マスでも 1 手）、猫を右の窓辺（日だまり）へ出す。
/// 盤の下に「元に戻す」「やり直し」とステージの切り替え、クリアしたら猫がくつろぐ絵とおじさんの一言、★（最短手数との比較）。
/// 広告・解析・中断データの保存はつながない（モック）。
struct CatSlideView: View {
    private let services: GameServices
    @State private var model: CatSlideModel
    /// ドラッグ中のもの・ずらした量（pt。動ける幅で止める）。
    @State private var dragging: Int?
    @State private var dragOffset: CGFloat = 0
    /// クリアの絵を少し見せてからカードを出す。`clearSerial` はクリアのたびに増やし、古い待ちを捨てる。
    @State private var showsClearCard = false
    @State private var clearSerial = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `model` はテストで途中の盤から描くときだけ渡す。
    init(services: GameServices, model: CatSlideModel = CatSlideModel()) {
        self.services = services
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            board
                .gameClearCard(isPresented: showsClearCard, title: tr("クリア！"),
                               details: [tr("ステージ %lld", model.stage),
                                         tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves),
                                         starsText],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            RecommendationArea(services: services, isFinished: model.isSolved, showsPlayStreak: false)
        }
        .padding()
        .gameChrome(title: tr("ねこの通り道"), review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.isSolved) { _, solved in
            guard solved else {
                showsClearCard = false
                return
            }
            AccessibilityNotification.Announcement(tr("ねこが日だまりに着いた！ クリア")).post()
            clearSerial += 1
            let serial = clearSerial
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.4 : 1.4))
                guard model.isSolved, clearSerial == serial else { return }
                showsClearCard = true
            }
        }
    }

    // MARK: - 上の段（題・手数・遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("ねこの通り道"))
                    .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(tr("家具をドラッグすると、向きに沿ってだけ滑ります。ねこを右の窓辺の日だまりまで出したらクリア"))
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
                goToStage(model.stage - 1)
            } label: {
                Image(systemName: "chevron.left")
                    .scaledFont(15, weight: .heavy)
            }
            .buttonStyle(.game(.skip))
            .disabled(model.stage <= 1)
            .accessibilityLabel(tr("前のステージ"))
            Text(tr("ステージ %1$lld / %2$lld", model.stage, CatSlideStages.count))
                .scaledFont(16, weight: .heavy, design: .rounded)
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .frame(maxWidth: .infinity)
            Button {
                goToStage(model.stage + 1)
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
            // 6 マス＋右の壁の窓（0.45 マス）が幅に、6 マスが高さに収まる大きさ。
            let cell = max(16, floor(min(geo.size.width / (CGFloat(CatSlideBoard.size) + 0.5),
                                         geo.size.height / CGFloat(CatSlideBoard.size))))
            let windowWidth = cell * 0.45
            ZStack(alignment: .topLeading) {
                CatSlideRoom(cell: cell, windowWidth: windowWidth, glowing: model.isSolved)
                ForEach(model.board.pieces) { piece in
                    pieceView(piece, cell: cell)
                }
            }
            .frame(width: cell * CGFloat(CatSlideBoard.size) + windowWidth + 2,
                   height: cell * CGFloat(CatSlideBoard.size), alignment: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(10)
        .background(LinearGradient(colors: [Color(hex: 0xFFF6E6), Color(hex: 0xF5E2C4)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 220)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("部屋"))
    }

    private func pieceView(_ piece: CatSlidePiece, cell: CGFloat) -> some View {
        let index = piece.id
        let start = CGFloat(model.board.positions[index])
        let lane = CGFloat(piece.lane)
        let horizontal = piece.axis == .horizontal
        let width = horizontal ? cell * CGFloat(piece.length) : cell
        let height = horizontal ? cell : cell * CGFloat(piece.length)
        let origin = horizontal ? CGPoint(x: start * cell, y: lane * cell) : CGPoint(x: lane * cell, y: start * cell)
        let isDragging = dragging == index
        let shift = isDragging ? dragOffset : 0
        return Group {
            if piece.kind == .cat {
                CatSlideCatPiece(pose: catPose, cell: cell, basking: model.isSolved)
            } else {
                CatSlideFurniture(kind: piece.kind, axis: piece.axis, cell: cell)
            }
        }
        .padding(cell * 0.05)
        .frame(width: width, height: height)
        .scaleEffect(isDragging ? 1.04 : 1)
        .shadow(color: .black.opacity(isDragging ? 0.25 : 0.1), radius: isDragging ? 6 : 2, y: isDragging ? 4 : 1)
        // 当たり判定と読み上げは家具の大きさのうちに付ける。`.position` の後ろに付けると、
        // どの家具も盤全体を当たり判定にしてしまい、一番上の家具が指を全部受け取って他が動かない。
        .contentShape(Rectangle())
        .gesture(dragGesture(piece, cell: cell))
        .allowsHitTesting(!model.isSolved)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(piece))
        .accessibilityValue(accessibilityValue(piece))
        .accessibilityHint(model.isSolved ? "" : (horizontal ? tr("上にスワイプで右へ、下にスワイプで左へ動かします")
                                                             : tr("上にスワイプで上へ、下にスワイプで下へ動かします")))
        .accessibilityAdjustableAction { direction in
            // 横は「増やす」で右へ、縦は「増やす」で上へ（スワイプの向きと画面の向きを揃える）。
            let step: Int
            switch direction {
            case .increment: step = horizontal ? 1 : -1
            case .decrement: step = horizontal ? -1 : 1
            @unknown default: return
            }
            let moved = withGameAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { model.slide(index, by: step) }
            if !moved && !model.isSolved {
                AccessibilityNotification.Announcement(tr("そちらには動かせない")).post()
            }
        }
        .offset(x: horizontal ? shift : 0, y: horizontal ? 0 : shift)
        .position(x: origin.x + width / 2, y: origin.y + height / 2)
        .zIndex(isDragging ? 1 : 0)
    }

    private func dragGesture(_ piece: CatSlidePiece, cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                // 動ける幅は毎回いまの盤から測る（ドラッグが途中で打ち切られて古い幅が残らないように）。
                dragging = piece.id
                let range = model.board.slideRange(piece.id)
                let along = piece.axis == .horizontal ? value.translation.width : value.translation.height
                dragOffset = min(max(along, CGFloat(range.lowerBound) * cell), CGFloat(range.upperBound) * cell)
            }
            .onEnded { _ in
                let delta = Int((dragOffset / cell).rounded())
                withGameAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                    if delta != 0 { model.slide(piece.id, by: delta) }
                    dragging = nil
                    dragOffset = 0
                }
            }
    }

    /// 遊んでいる間は寝そべり、クリアしたら日だまりでくつろぐ（ステージごとにお腹見せ・伸びを交互に）。
    private var catPose: CatArt.Pose {
        guard model.isSolved else { return .sleep }
        return model.stage.isMultiple(of: 2) ? .stretch : .belly
    }

    // MARK: - 盤の下

    /// クリアしたらおじさんの一言と★、遊んでいる間は操作のこつ。高さは常に確保して盤が跳ねないようにする。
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
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { index in
                                Image(systemName: index < model.stars ? "star.fill" : "star")
                                    .scaledFont(13, weight: .bold)
                                    .foregroundStyle(Color(hex: 0xE0A030))
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .popCard(corner: Theme.cornerSmall)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("%1$@ %2$@", ojisanLine, starsText))
                .transition(.opacity)
            } else {
                Text(tr("ねこは横にだけ動けるよ。前をふさぐ家具をどかそう"))
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 44)
    }

    private var ojisanLine: String {
        switch model.stars {
        case 3: tr("最短で出られたね！ 日だまり、ぽかぽかだ")
        case 2: tr("いい日だまりだねえ。もう少し近道もあるよ")
        default: tr("ふう、やっと出られた。ゆっくりおやすみ")
        }
    }

    private var starsText: String {
        tr("★ %lld / 3", model.stars)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if model.isSolved {
                if model.hasNextStage {
                    Button { goToStage(model.stage + 1) } label: {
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
            goToStage(model.stage + 1)
        }
    }

    private func goToStage(_ stage: Int) {
        withGameAnimation { model.startStage(stage) }
    }

    // MARK: - 読み上げ

    private func accessibilityLabel(_ piece: CatSlidePiece) -> String {
        let axis = piece.axis == .horizontal ? tr("横向き") : tr("縦向き")
        return tr("%1$@（%2$@・長さ %3$lld）", piece.kind.name, axis, piece.length)
    }

    private func accessibilityValue(_ piece: CatSlidePiece) -> String {
        let start = model.board.positions[piece.id] + 1
        let end = start + piece.length - 1
        let lane = piece.lane + 1
        return piece.axis == .horizontal ? tr("%1$lld 行目・%2$lld〜%3$lld 列目", lane, start, end)
                                         : tr("%1$lld 列目・%2$lld〜%3$lld 行目", lane, start, end)
    }
}
