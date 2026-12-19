import SwiftUI
import Core

/// クリアの演出の段。盤の上の猫が伸びをして → 窓から出て → 外の景色を歩いて去る → カード。
enum CatSlideClearPhase: Equatable {
    case playing
    /// 窓辺で伸び。
    case stretching
    /// 窓から外へ出ていく。
    case leaving
    /// 外の景色を歩いて去る。`start` は場面の始まり。
    case outside(start: Date)
    /// クリアのカード（演出を終えた・飛ばした）。
    case card
}

/// 盤（部屋の床・窓・家具・猫・ヒント）。家具はドラッグで自分の向きにだけ滑り、指に吸いつき、
/// 壁や家具に当たると少しだけ押し返される。置いたら少し沈む。
struct CatSlideBoardView: View {
    let model: CatSlideModel
    let phase: CatSlideClearPhase
    /// 猫がのぞいている間（当たったとき）。
    let catPeeking: Bool
    let isLocked: Bool

    /// ドラッグ中のもの・ずらした量（pt。動ける幅の外は少しだけ伸びる）。
    @State private var dragging: Int?
    @State private var dragOffset: CGFloat = 0
    /// このドラッグで当たりをもう知らせたか（1 回のドラッグで 1 回だけ鳴らす）。
    @State private var bumpedThisDrag = false
    /// 置いた直後に少し沈むもの。
    @State private var settling: Int?
    /// 当たられて揺れているもの。
    @State private var shaking: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            // 6 マス＋右の壁の窓（0.45 マス）が幅に、6 マスが高さに収まる大きさ。
            let cell = max(16, floor(min(geo.size.width / (CGFloat(CatSlideBoard.size) + 0.5),
                                         geo.size.height / CGFloat(CatSlideBoard.size))))
            let windowWidth = cell * 0.45
            ZStack(alignment: .topLeading) {
                CatSlideRoomFloor(room: model.room, cell: cell, windowWidth: windowWidth, glowing: model.isSolved)
                if let hint = model.hint {
                    hintTarget(hint, cell: cell)
                }
                ForEach(model.board.pieces) { piece in
                    pieceView(piece, cell: cell)
                }
                if let hint = model.hint {
                    hintArrow(hint, cell: cell)
                }
            }
            .frame(width: cell * CGFloat(CatSlideBoard.size) + windowWidth + 2,
                   height: cell * CGFloat(CatSlideBoard.size), alignment: .topLeading)
            // 窓から出た猫は窓の外で見えなくなる。
            .clipped()
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(10)
        .background(LinearGradient(colors: [model.room.wall.top, model.room.wall.bottom], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 220)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("部屋"))
        .onChange(of: model.bumpCount) {
            guard let target = model.lastBumped ?? model.lastBumper, !reduceMotion else { return }
            withGameAnimation(.spring(response: 0.08, dampingFraction: 0.5)) { shaking = target }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                // 戻りは弾ませて、ぶつかった手応えにする。
                withGameAnimation(.interpolatingSpring(stiffness: 520, damping: 9)) {
                    if shaking == target { shaking = nil }
                }
            }
        }
        .onChange(of: model.stageSerial) {
            dragging = nil
            dragOffset = 0
            settling = nil
            shaking = nil
        }
    }

    // MARK: - 1 つぶん

    private func frame(of piece: CatSlidePiece, cell: CGFloat, at start: Int) -> CGRect {
        let horizontal = piece.axis == .horizontal
        let width = horizontal ? cell * CGFloat(piece.length) : cell
        let height = horizontal ? cell : cell * CGFloat(piece.length)
        let origin = horizontal ? CGPoint(x: CGFloat(start) * cell, y: CGFloat(piece.lane) * cell)
                                : CGPoint(x: CGFloat(piece.lane) * cell, y: CGFloat(start) * cell)
        return CGRect(origin: origin, size: CGSize(width: width, height: height))
    }

    private func pieceView(_ piece: CatSlidePiece, cell: CGFloat) -> some View {
        let index = piece.id
        let rect = frame(of: piece, cell: cell, at: model.board.positions[index])
        let horizontal = piece.axis == .horizontal
        let isDragging = dragging == index
        let shift = isDragging ? dragOffset : 0
        let isCat = piece.kind == .cat
        let leaving = isCat && phase != .playing && phase != .stretching
        let isHinted = model.hint?.piece == index
        return Group {
            if isCat {
                CatSlideCatPiece(mood: catMood, cell: cell, basking: model.isSolved)
            } else {
                CatSlideFurniture(kind: piece.kind, axis: piece.axis, length: piece.length, cell: cell)
            }
        }
        .padding(cell * 0.05)
        .frame(width: rect.width, height: rect.height)
        .overlay {
            if isHinted {
                RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                    .strokeBorder(Color(hex: 0xFFC83D), lineWidth: max(3, cell * 0.08))
                    .shadow(color: Color(hex: 0xFFC83D).opacity(0.9), radius: 6)
                    .padding(cell * 0.02)
            }
        }
        .scaleEffect(isDragging ? 1.05 : (settling == index ? 0.95 : 1))
        .shadow(color: .black.opacity(isDragging ? 0.28 : (piece.kind.isFixed ? 0.05 : 0.12)),
                radius: isDragging ? 7 : 2, y: isDragging ? 5 : 1)
        .offset(x: shaking == index && horizontal ? Self.shake : 0,
                y: shaking == index && !horizontal ? Self.shake : 0)
        // 当たり判定と読み上げは家具の大きさのうちに付ける（`.position` の後ろに付けると盤全体が当たり判定になる）。
        .contentShape(Rectangle())
        .gesture(dragGesture(piece, cell: cell))
        .allowsHitTesting(!model.isSolved && !isLocked && !piece.kind.isFixed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CatSlideAccessibility.label(piece))
        .accessibilityValue(CatSlideAccessibility.value(piece, board: model.board, hinted: isHinted))
        .accessibilityHint(model.isSolved || piece.kind.isFixed ? "" : CatSlideAccessibility.hint(piece))
        .accessibilityAdjustableAction { direction in
            guard !piece.kind.isFixed, !isLocked else { return }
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
        .offset(x: leaving ? cell * 2.8 : 0)
        .animation(reduceMotion ? nil : .easeIn(duration: 0.8), value: leaving)
        .position(x: rect.midX, y: rect.midY)
        .zIndex(isDragging ? 2 : (isCat ? 1 : 0))
    }

    /// 当たったときに揺れる幅（pt）。
    private static let shake: CGFloat = 3

    private var catMood: CatSlideCatMood {
        switch phase {
        case .playing: catPeeking ? .peeking : .dozing
        case .stretching: .stretching
        default: .walking
        }
    }

    // MARK: - ドラッグ

    private func dragGesture(_ piece: CatSlidePiece, cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if dragging != piece.id {
                    dragging = piece.id
                    bumpedThisDrag = false
                }
                // 動ける幅は毎回いまの盤から測る（ドラッグが途中で打ち切られて古い幅が残らないように）。
                let range = model.board.slideRange(piece.id)
                let along = piece.axis == .horizontal ? value.translation.width : value.translation.height
                let low = CGFloat(range.lowerBound) * cell
                let high = CGFloat(range.upperBound) * cell
                // 動ける幅の外は 1/4 だけ伸びる（最大 0.18 マス）。指を離すと戻る。
                let overshoot: CGFloat
                if along > high { overshoot = min((along - high) * 0.25, cell * 0.18) }
                else if along < low { overshoot = max((along - low) * 0.25, -cell * 0.18) }
                else { overshoot = 0 }
                dragOffset = min(max(along, low), high) + overshoot
                if abs(overshoot) > cell * 0.08, !bumpedThisDrag {
                    bumpedThisDrag = true
                    model.bump(piece.id, towardPositive: overshoot > 0)
                }
            }
            .onEnded { _ in
                let delta = Int((dragOffset / cell).rounded())
                let index = piece.id
                withGameAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    if delta != 0, model.slide(index, by: delta) { settling = index }
                    dragging = nil
                    dragOffset = 0
                }
                guard settling == index else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    withGameAnimation(.spring(response: 0.25, dampingFraction: 0.55)) {
                        if settling == index { settling = nil }
                    }
                }
            }
    }

    // MARK: - ヒント（動かすものを光らせ、行き先に点線の枠と矢印）

    private func hintTarget(_ hint: CatSlideMove, cell: CGFloat) -> some View {
        let piece = model.board.pieces[hint.piece]
        let rect = frame(of: piece, cell: cell, at: model.board.positions[hint.piece] + hint.delta)
        return RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
            .strokeBorder(Color(hex: 0xF0A020), style: StrokeStyle(lineWidth: max(2, cell * 0.05), dash: [cell * 0.12, cell * 0.08]))
            .background(RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous).fill(Color(hex: 0xFFE7A0).opacity(0.45)))
            .padding(cell * 0.06)
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func hintArrow(_ hint: CatSlideMove, cell: CGFloat) -> some View {
        let piece = model.board.pieces[hint.piece]
        let from = frame(of: piece, cell: cell, at: model.board.positions[hint.piece])
        let to = frame(of: piece, cell: cell, at: model.board.positions[hint.piece] + hint.delta)
        let symbol: String
        switch (piece.axis, hint.delta > 0) {
        case (.horizontal, true): symbol = "arrow.right.circle.fill"
        case (.horizontal, false): symbol = "arrow.left.circle.fill"
        case (.vertical, true): symbol = "arrow.down.circle.fill"
        case (.vertical, false): symbol = "arrow.up.circle.fill"
        }
        return Image(systemName: symbol)
            .resizable().scaledToFit()
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.white, Color(hex: 0xF08A20))
            .frame(width: cell * 0.6, height: cell * 0.6)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
            .position(x: (from.midX + to.midX) / 2, y: (from.midY + to.midY) / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 読み上げの文言（盤の 1 つずつ）。
enum CatSlideAccessibility {
    static func label(_ piece: CatSlidePiece) -> String {
        if piece.kind == .plant { return tr("植木鉢（動かせない）") }
        if piece.kind == .robot {
            return piece.axis == .horizontal ? tr("おそうじロボ（右にだけ進む）") : tr("おそうじロボ（下にだけ進む）")
        }
        let axis = piece.axis == .horizontal ? tr("横向き") : tr("縦向き")
        return tr("%1$@（%2$@・長さ %3$lld）", piece.kind.name, axis, piece.length)
    }

    static func value(_ piece: CatSlidePiece, board: CatSlideBoard, hinted: Bool) -> String {
        let start = board.positions[piece.id] + 1
        let end = start + piece.length - 1
        let lane = piece.lane + 1
        let place: String
        if piece.length == 1 {
            place = tr("%1$lld 行目・%2$lld 列目", lane, start)
        } else if piece.axis == .horizontal {
            place = tr("%1$lld 行目・%2$lld〜%3$lld 列目", lane, start, end)
        } else {
            place = tr("%1$lld 列目・%2$lld〜%3$lld 行目", lane, start, end)
        }
        return hinted ? tr("%@、ヒントで光っています", place) : place
    }

    static func hint(_ piece: CatSlidePiece) -> String {
        if piece.kind == .robot {
            return piece.axis == .horizontal ? tr("上にスワイプで右へ動かします。左へは戻せません")
                                             : tr("下にスワイプで下へ動かします。上へは戻せません")
        }
        return piece.axis == .horizontal ? tr("上にスワイプで右へ、下にスワイプで左へ動かします")
                                         : tr("上にスワイプで上へ、下にスワイプで下へ動かします")
    }
}
