import SwiftUI
import Core

/// お庭に囲まれた部屋の盤。床・壁・のれん・家具・猫を描き、猫のドラッグを受ける。
///
/// 猫は上下左右へ滑らせる（何マスでも 1 手）。同じ毛色ののれんへ体の幅をそろえて押し込むと、猫はのれんの向こうへ
/// 滑り込み、のれんがふわっと揺れて、お庭に出てきた猫が伸びをしながら歩いて去っていく（`CatJamWalker`）。
struct CatJamBoardView: View {
    let model: CatJamModel
    /// 広告を見ている間などは触らせない。
    let isLocked: Bool

    /// ドラッグ中の猫とずれ。指の動き（ずれ）は盤の本体から読まない（`CatJamDragState`）。
    @State private var drag = CatJamDragState()
    /// 指が触れている間。指が途中で奪われてドラッグが終わらなかったときに、猫を元へ戻すのに使う。
    @GestureState private var isTouching = false
    /// お庭を歩いている猫（出た順）。歩き終えたら外す。
    @State private var walkers: [Walker] = []
    /// のれんごとの、くぐった回数（揺らす合図）。
    @State private var flutters: [CatJamDoor: Int] = [:]
    /// 猫ごとの、動けなくてぷるっと揺れた回数（揺らす合図）。
    @State private var shakes: [Int: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 壁の厚みと、まわりのお庭の幅（1 マスに対する割合）。
    static let wallRatio: CGFloat = 0.38
    static let gardenRatio: CGFloat = 1.0

    private struct Walker: Identifiable {
        let cat: Int
        let departure: CatJamDeparture
        var id: Int { departure.serial }
    }

    private struct Metrics {
        let cell: CGFloat
        let wall: CGFloat
        let garden: CGFloat
        let columns: Int
        let rows: Int

        var roomSize: CGSize {
            CGSize(width: cell * CGFloat(columns) + wall * 2, height: cell * CGFloat(rows) + wall * 2)
        }

        var size: CGSize {
            CGSize(width: roomSize.width + garden * 2, height: roomSize.height + garden * 2)
        }

        /// 床の左上（盤の座標）。
        var floorOrigin: CGPoint { CGPoint(x: garden + wall, y: garden + wall) }
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = metrics(for: geo.size)
            ZStack(alignment: .topLeading) {
                CatJamGardenBackdrop(room: model.room)
                    .frame(width: metrics.size.width, height: metrics.size.height)
                CatJamRoomFloor(room: model.room, columns: metrics.columns, rows: metrics.rows,
                                cell: metrics.cell, wall: metrics.wall)
                    .offset(x: metrics.garden, y: metrics.garden)
                ForEach(Array(model.board.doors.enumerated()), id: \.offset) { _, door in
                    doorView(door, metrics)
                }
                ForEach(Array(model.board.furniture.sorted { ($0.row, $0.column) < ($1.row, $1.column) }), id: \.self) { spot in
                    CatJamFurnitureView(cell: metrics.cell, variant: spot.row * 7 + spot.column * 3)
                        .position(cellCenter(spot, metrics))
                }
                if let hint = model.hint, !model.isSolved {
                    hintMarks(hint, metrics)
                }
                // 猫は部屋（壁の外側の縁）で切り抜く。のれんを抜けた猫は壁の向こうへ消え、お庭の歩く猫に替わる。
                ZStack(alignment: .topLeading) {
                    // 外へ出た猫は、出ていく動き（`departures`）がある間だけ描く。途中から再開した盤で
                    // もう居ない猫（場所も出ていく動きも無い）は描かない。
                    ForEach(visibleCats) { cat in
                        catView(cat, metrics)
                    }
                }
                .frame(width: metrics.roomSize.width, height: metrics.roomSize.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: metrics.wall * 0.8, style: .continuous))
                .offset(x: metrics.garden, y: metrics.garden)
                ForEach(walkers) { walker in
                    walkerView(walker, metrics)
                }
                if let last = model.lastDeparture {
                    CatJamCheer(size: metrics.cell * 0.5)
                        .position(doorPoint(last.departure, cat: last.cat, metrics))
                        .id(last.departure.serial)
                }
            }
            .frame(width: metrics.size.width, height: metrics.size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(minHeight: 240)
        .allowsHitTesting(!isLocked)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("部屋"))
        .onChange(of: model.lastDeparture?.departure.serial) {
            guard let last = model.lastDeparture else { return }
            if let door = exitDoor(of: last) {
                flutters[door, default: 0] += 1
            }
            guard !reduceMotion else { return }
            let walker = Walker(cat: last.cat, departure: last.departure)
            walkers.append(walker)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(CatJamWalker.duration))
                walkers.removeAll { $0.id == walker.id }
            }
        }
        .onChange(of: model.bumpCount) {
            guard let cat = model.lastBumper, !reduceMotion else { return }
            shakes[cat, default: 0] += 1
        }
        .onChange(of: model.moves) {
            boardChangedWhileDragging()
        }
        .onChange(of: model.stageSerial) {
            walkers = []
            drag.reset()
        }
        .onChange(of: isTouching) { _, touching in
            // 離したのに `onEnded` が来なかった（電話・通知などで指が奪われた）ときは、猫を元へ戻す。
            guard !touching, drag.cat != nil else { return }
            play([]) { drag.reset() }
        }
    }

    private func metrics(for size: CGSize) -> Metrics {
        let columns = model.board.width, rows = model.board.height
        let extra = (Self.wallRatio + Self.gardenRatio) * 2
        let cell = max(16, min(72, floor(min(size.width / (CGFloat(columns) + extra),
                                             size.height / (CGFloat(rows) + extra)))))
        return Metrics(cell: cell, wall: floor(cell * Self.wallRatio), garden: floor(cell * Self.gardenRatio),
                       columns: columns, rows: rows)
    }

    private func cellCenter(_ spot: CatJamCell, _ m: Metrics) -> CGPoint {
        CGPoint(x: m.floorOrigin.x + (CGFloat(spot.column) + 0.5) * m.cell,
                y: m.floorOrigin.y + (CGFloat(spot.row) + 0.5) * m.cell)
    }

    // MARK: - のれん

    private func doorCenter(_ door: CatJamDoor, _ m: Metrics) -> CGPoint {
        let floorWidth = CGFloat(m.columns) * m.cell, floorHeight = CGFloat(m.rows) * m.cell
        let start = CGFloat(door.offset) * m.cell
        let along = CGFloat(door.width) * m.cell
        let o = m.floorOrigin
        switch door.side {
        case .up: return CGPoint(x: o.x + start + along / 2, y: o.y - m.wall / 2)
        case .down: return CGPoint(x: o.x + start + along / 2, y: o.y + floorHeight + m.wall / 2)
        case .left: return CGPoint(x: o.x - m.wall / 2, y: o.y + start + along / 2)
        case .right: return CGPoint(x: o.x + floorWidth + m.wall / 2, y: o.y + start + along / 2)
        }
    }

    private func doorView(_ door: CatJamDoor, _ m: Metrics) -> some View {
        CatJamDoorView(door: door, cell: m.cell, depth: m.wall * 0.86, showsCharm: model.showsCharms,
                       glowing: model.isSolved || hintDoor == door, flutter: flutters[door] ?? 0)
            .position(doorCenter(door, m))
    }

    /// 出ていった猫がくぐったのれん。
    private func exitDoor(of last: (cat: Int, departure: CatJamDeparture)) -> CatJamDoor? {
        let cat = model.board.cats[last.cat]
        let body = model.board.cells(of: last.cat, at: last.departure.origin)
        let direction = last.departure.direction
        let span = direction.isVertical ? Set(body.map(\.column)) : Set(body.map(\.row))
        let low = span.min() ?? 0
        return model.board.doors.first { door in
            door.side == direction && door.coat == cat.coat && door.offset == low && door.width == span.count
        }
    }

    /// 出ていった猫の、のれんの外側（ハートが浮く所・歩く猫が顔を出す所）。
    private func doorPoint(_ departure: CatJamDeparture, cat: Int, _ m: Metrics) -> CGPoint {
        let center = catFrame(cat, origin: departure.origin, m)
        let o = m.floorOrigin
        let floorWidth = CGFloat(m.columns) * m.cell, floorHeight = CGFloat(m.rows) * m.cell
        switch departure.direction {
        case .up: return CGPoint(x: center.midX, y: o.y - m.wall - m.garden * 0.45)
        case .down: return CGPoint(x: center.midX, y: o.y + floorHeight + m.wall + m.garden * 0.45)
        case .left: return CGPoint(x: o.x - m.wall - m.garden * 0.45, y: center.midY)
        case .right: return CGPoint(x: o.x + floorWidth + m.wall + m.garden * 0.45, y: center.midY)
        }
    }

    // MARK: - 猫

    /// 猫の置き場所の枠（盤の座標）。
    private func catFrame(_ index: Int, origin: CatJamCell, _ m: Metrics) -> CGRect {
        let cat = model.board.cats[index]
        let horizontal = cat.axis == .horizontal || cat.isKitten
        let width = horizontal ? m.cell * CGFloat(cat.length) : m.cell
        let height = horizontal ? m.cell : m.cell * CGFloat(cat.length)
        return CGRect(x: m.floorOrigin.x + CGFloat(origin.column) * m.cell, y: m.floorOrigin.y + CGFloat(origin.row) * m.cell,
                      width: width, height: height)
    }

    /// 盤に居る猫と、いま出ていくところの猫。
    private var visibleCats: [CatJamCat] {
        let board = model.board
        let departures = model.departures
        return board.cats.filter { cat in
            let isInRoom: Bool = board.positions[cat.id] != nil
            let isLeaving: Bool = departures[cat.id] != nil
            return isInRoom || isLeaving
        }
    }

    private func catView(_ cat: CatJamCat, _ m: Metrics) -> some View {
        let index = cat.id
        let departure = model.departures[index]
        let origin = model.board.positions[index] ?? departure?.origin ?? CatJamCell(row: 0, column: 0)
        let frame = catFrame(index, origin: origin, m)
        // 切り抜きの枠（部屋）の座標に直す。
        var x = frame.midX - m.garden
        var y = frame.midY - m.garden
        if let departure {
            // 壁の外まで（体の長さ + 壁 + 少し）滑り出る。
            let out = m.cell * (CGFloat(cat.length) + 0.6) + m.wall
            x += CGFloat(departure.direction.columnStep) * out
            y += CGFloat(departure.direction.rowStep) * out
        }
        let isDragging = drag.cat == index
        let sleeping = model.board.positions[index] == nil ? 0 : model.board.turnsUntilAwake(index)
        return CatJamCatView(coat: cat.coat, axis: cat.axis, length: cat.length, cell: m.cell,
                             showsCharm: model.showsCharms, sleepingTurns: sleeping,
                             glowing: model.hint?.cat == index)
            .frame(width: frame.width, height: frame.height)
            .scaleEffect(isDragging ? 1.05 : 1)
            .shadow(color: .black.opacity(isDragging ? 0.25 : 0.1), radius: isDragging ? 6 : 2, y: isDragging ? 4 : 1)
            // 動けない向きへ引いたら、ぷるっと首を振る（猫ごとに数えるので、ほかの猫が当たっても揺れない）。
            .keyframeAnimator(initialValue: CGFloat(0), trigger: shakes[index] ?? 0) { content, wobble in
                content
                    .offset(x: wobble)
                    .rotationEffect(.degrees(Double(wobble) * 0.6))
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-4, duration: 0.06)
                    CubicKeyframe(4, duration: 0.08)
                    CubicKeyframe(-2, duration: 0.07)
                    CubicKeyframe(0, duration: 0.07)
                }
            }
            // 当たり判定と読み上げは猫の大きさのうちに付ける（`.position` の後ろだと盤全体が当たり判定になる）。
            .contentShape(Rectangle())
            .gesture(dragGesture(cat, cell: m.cell))
            .allowsHitTesting(departure == nil && !model.isSolved)
            .accessibilityHidden(departure != nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel(cat))
            .accessibilityValue(accessibilityValue(cat))
            .accessibilityAction(named: tr("上へ")) { accessibleSlide(index, .up) }
            .accessibilityAction(named: tr("下へ")) { accessibleSlide(index, .down) }
            .accessibilityAction(named: tr("左へ")) { accessibleSlide(index, .left) }
            .accessibilityAction(named: tr("右へ")) { accessibleSlide(index, .right) }
            // 指についてくるずれは、この小さな modifier だけが読む（盤の本体は指の動きで描き直さない）。
            .modifier(CatJamDragShift(drag: drag, cat: index))
            .position(x: x, y: y)
            .zIndex(isDragging ? 2 : (departure == nil ? 1 : 0))
    }

    /// お庭を歩いて去る猫。上下ののれんから出たら近い方の端へ横歩き、左右ののれんからはそのまま外へ。
    private func walkerView(_ walker: Walker, _ m: Metrics) -> some View {
        let cat = model.board.cats[walker.cat]
        let from = doorPoint(walker.departure, cat: walker.cat, m)
        let height = m.cell * 0.85
        let to: CGPoint
        switch walker.departure.direction {
        case .up, .down:
            let toLeft = from.x < m.size.width / 2
            to = CGPoint(x: toLeft ? -height : m.size.width + height, y: from.y)
        case .left:
            to = CGPoint(x: -height * 1.4, y: from.y + m.cell * 0.4)
        case .right:
            to = CGPoint(x: m.size.width + height * 1.4, y: from.y + m.cell * 0.4)
        }
        return CatJamWalker(coat: cat.coat, isKitten: cat.isKitten, from: from, to: to, height: height,
                            start: walker.departure.date)
    }

    // MARK: - ヒント

    /// ヒントの手で外へ出る猫が向かうのれん。
    private var hintDoor: CatJamDoor? {
        guard let hint = model.hint, let grid = model.board.occupancy() else { return nil }
        guard hint.distance > model.board.reach(hint.cat, hint.direction, grid: grid) else { return nil }
        return model.board.exitDoor(hint.cat, hint.direction, grid: grid)
    }

    /// ヒント: 動かす猫を光らせ（猫の座布団）、行き先の点線の枠と向きの矢印を出す。外へ出る手はのれんを光らせる。
    @ViewBuilder
    private func hintMarks(_ hint: CatJamMove, _ m: Metrics) -> some View {
        if let origin = model.board.positions[hint.cat] {
            let frame = catFrame(hint.cat, origin: origin, m)
            let arrow = arrowName(hint.direction)
            if hintDoor == nil {
                let target = catFrame(hint.cat, origin: origin.moved(hint.direction, by: hint.distance), m)
                RoundedRectangle(cornerRadius: m.cell * 0.25, style: .continuous)
                    .strokeBorder(Color(hex: 0xE0A030), style: StrokeStyle(lineWidth: 2.5, dash: [6, 4]))
                    .frame(width: target.width - 4, height: target.height - 4)
                    .position(x: target.midX, y: target.midY)
                    .allowsHitTesting(false)
            }
            Image(systemName: arrow)
                .resizable().scaledToFit()
                .foregroundStyle(Color(hex: 0xE0A030))
                .shadow(color: .white, radius: 2)
                .frame(width: m.cell * 0.42, height: m.cell * 0.42)
                .position(x: frame.midX + CGFloat(hint.direction.columnStep) * (frame.width / 2 + m.cell * 0.25),
                          y: frame.midY + CGFloat(hint.direction.rowStep) * (frame.height / 2 + m.cell * 0.25))
                .zIndex(3)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func arrowName(_ direction: CatJamDirection) -> String {
        switch direction {
        case .up: "arrowshape.up.fill"
        case .down: "arrowshape.down.fill"
        case .left: "arrowshape.left.fill"
        case .right: "arrowshape.right.fill"
        }
    }

    // MARK: - ドラッグ

    /// 軸ごとの、負の向き・正の向き（横なら左・右、縦なら上・下）。
    private func directions(_ axis: CatJamAxis) -> (negative: CatJamDirection, positive: CatJamDirection) {
        axis == .horizontal ? (.left, .right) : (.up, .down)
    }

    /// `cat` が `board` で `axis` に沿って動ける幅（つかんだときと、曲がったときにだけ数える）。
    private func room(_ cat: Int, _ axis: CatJamAxis, on board: CatJamBoard) -> CatJamDrag.Room {
        guard let grid = board.occupancy(), board.isAwake(cat) else {
            return CatJamDrag.Room(isAwake: false)
        }
        let (negative, positive) = directions(axis)
        return CatJamDrag.Room(reachLow: board.reach(cat, negative, grid: grid),
                               reachHigh: board.reach(cat, positive, grid: grid),
                               exitLow: board.exitDoor(cat, negative, grid: grid) != nil,
                               exitHigh: board.exitDoor(cat, positive, grid: grid) != nil)
    }

    private func rooms(_ cat: Int, on board: CatJamBoard) -> [CatJamAxis: CatJamDrag.Room] {
        [.horizontal: room(cat, .horizontal, on: board), .vertical: room(cat, .vertical, on: board)]
    }

    /// 猫のドラッグ。指を動かしている間は猫が指の位置にそのままつき（ぶつかる所でゴムのように止まる）、
    /// 離したら一番近いマスへ、速く弾いたら勢いのまま端まで（合うのれんがあれば外まで）滑る。判定は `CatJamDrag`。
    /// 離さずに向きを変えれば角で曲がってついてくる。盤は離すまで動かさない（曲がるたびに盤を描き直さない）。
    private func dragGesture(_ cat: CatJamCat, cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                // 2 本目の指: ほかの猫をつかんでいる間は何もしない（つかんでいる猫を横取りしない）。
                if let held = drag.cat, held != cat.id { return }
                if drag.cat == nil {
                    grab(cat.id)
                }
                drag.lastTranslation = value.translation
                // いまの区間の起点からの指の動き。
                let translation = CGSize(width: value.translation.width - drag.base.width,
                                         height: value.translation.height - drag.base.height)
                if let axis = drag.axis, let room = drag.rooms[axis], let board = drag.board {
                    // 向きを変えた: 一番近いマスで曲がって、指についていく（横に動かしてから、離さずに縦へ、など）。
                    let along = (axis == .horizontal ? translation.width : translation.height) / cell
                    let across = (axis == .horizontal ? translation.height : translation.width) / cell
                    let next = perpendicular(axis)
                    let (negative, positive) = directions(axis)
                    let steps = CatJamDrag.turn(along: along, across: across, room: room) { steps, isPositive in
                        let moved: CatJamBoard? = steps == 0 ? board
                            : board.applying(CatJamMove(cat: cat.id, direction: steps > 0 ? positive : negative,
                                                        distance: abs(steps)))
                        guard let moved else { return false }
                        let side = self.room(cat.id, next, on: moved)
                        guard side.isAwake else { return false }
                        return isPositive ? (side.reachHigh > 0 || side.exitHigh) : (side.reachLow > 0 || side.exitLow)
                    }
                    if let steps {
                        turn(cat.id, axis: axis, steps: steps, translation: value.translation, cell: cell)
                        return
                    }
                } else if drag.axis == nil {
                    drag.axis = CatJamDrag.axis(for: translation)
                }
                follow(value.translation, cell: cell)
            }
            .onEnded { value in
                guard drag.cat == cat.id else { return }
                var path = drag.path
                if let axis = drag.axis, let room = drag.rooms[axis] {
                    let translation = CGSize(width: value.translation.width - drag.base.width,
                                             height: value.translation.height - drag.base.height)
                    let pulled = (axis == .horizontal ? translation.width : translation.height) / cell
                    let speed = (axis == .horizontal ? value.velocity.width : value.velocity.height) / cell
                    switch CatJamDrag.resolve(pulled: pulled, velocity: speed, room: room) {
                    case .stay:
                        break
                    case .bump:
                        // 動けない向きへ引いた（壁・家具・猫に当たった、寝ている）。
                        model.bump(cat.id)
                        if !room.isAwake {
                            AccessibilityNotification.Announcement(tr("ぐっすり寝ていて、まだ動かない")).post()
                        }
                    case .slide(let isPositive, let distance):
                        path.append(axis, isPositive ? distance : -distance)
                    }
                }
                play(path.moves(cat: cat.id)) { drag.reset() }
            }
    }

    private func perpendicular(_ axis: CatJamAxis) -> CatJamAxis {
        axis == .horizontal ? .vertical : .horizontal
    }

    /// 猫をつかむ。動ける幅は、つかんだとき（と曲がったとき、盤が変わったとき）にだけ数える。
    private func grab(_ cat: Int) {
        drag.start = model.board
        drag.board = model.board
        drag.path = CatJamDrag.Path()
        drag.rooms = rooms(cat, on: model.board)
        drag.axis = nil
        drag.base = .zero
        drag.residual = .zero
        drag.fade = 1
        drag.cat = cat
    }

    /// 指の動きに猫を合わせる。猫の絵のずれは、曲がり角までに進んだマス + いまの軸の動き + 曲がった直後の寄せ残り。
    private func follow(_ translation: CGSize, cell: CGFloat) {
        var shift = CGSize(width: CGFloat(drag.path.columns) * cell, height: CGFloat(drag.path.rows) * cell)
        if let axis = drag.axis, let room = drag.rooms[axis] {
            let moved = axis == .horizontal ? translation.width - drag.base.width : translation.height - drag.base.height
            let along = CatJamDrag.follow(moved / cell, room: room) * cell
            if axis == .horizontal { shift.width += along } else { shift.height += along }
            // 曲がった先の列（行）へ、新しい軸へ動かすにつれて寄せていく（一度寄せた分は戻さない）。
            let progress = (abs(moved) - drag.fadeFrom) / (CatJamDrag.settle * cell)
            drag.fade = max(drag.fade, min(max(progress, 0), 1))
        }
        let keep = 1 - drag.fade
        drag.offset = CGSize(width: shift.width + drag.residual.width * keep,
                             height: shift.height + drag.residual.height * keep)
    }

    /// 曲がり角: いまの軸で `steps` マス進めた所を道のりに足し、そこから直角の軸でついていく。
    /// 本物の盤は動かさない。猫の絵はいまの所から途切れずに続き、指を新しい軸へ動かすにつれて曲がった先の列へ寄る。
    private func turn(_ cat: Int, axis: CatJamAxis, steps: Int, translation: CGSize, cell: CGFloat) {
        let drawn = drag.offset
        if steps != 0 {
            var path = drag.path
            path.append(axis, steps)
            guard let start = drag.start, let board = path.applied(to: start, cat: cat) else { return }
            drag.path = path
            drag.board = board
            drag.rooms = rooms(cat, on: board)
        }
        // いまの軸の指の動きは起点に繰り込む。直角の向きのこれまでの動きは、そのまま新しい軸の動きとして使う。
        if axis == .horizontal { drag.base.width = translation.width } else { drag.base.height = translation.height }
        drag.axis = perpendicular(axis)
        // 寄せ残りなしで描く位置を出し、いま描いている位置との差を寄せ残りにする（絵が飛ばない）。
        drag.residual = .zero
        drag.fade = 1
        follow(translation, cell: cell)
        drag.residual = CGSize(width: drawn.width - drag.offset.width, height: drawn.height - drag.offset.height)
        let moved = axis == .horizontal ? translation.height - drag.base.height : translation.width - drag.base.width
        drag.fadeFrom = abs(moved)
        drag.fade = 0
        drag.offset = drawn
    }

    /// つかんでいる間に、ドラッグの外で盤が変わった（「戻す」など）。いまの盤から道のりを数え直し、
    /// いまの指の位置を起点にする（古い盤のせいで動ける向きを断らない）。
    private func boardChangedWhileDragging() {
        guard let cat = drag.cat, drag.start != model.board else { return }
        guard model.board.positions.indices.contains(cat), model.board.positions[cat] != nil else {
            drag.reset()
            return
        }
        drag.start = model.board
        drag.board = model.board
        drag.path = CatJamDrag.Path()
        drag.rooms = rooms(cat, on: model.board)
        drag.base = drag.lastTranslation
        drag.axis = nil
        drag.residual = .zero
        drag.fade = 1
        drag.offset = .zero
    }

    /// 道のりを演出つきで指す（1 区間が 1 手）。外へ出る手はのれんへ吸い込まれるように、ふつうの手はばねで。
    /// 道のりが空なら、猫を元の場所へ戻すだけ。
    private func play(_ path: [CatJamMove], also: () -> Void = {}) {
        // 指せる所まで（盤はつかんでいる間に変わらないので、ふつうは全部指せる）。
        var board = model.board
        var moves: [CatJamMove] = []
        for move in path {
            guard let next = board.applying(move) else { break }
            moves.append(move)
            board = next
        }
        guard let last = moves.last else {
            withGameAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { also() }
            return
        }
        let exits = board.positions[last.cat] == nil
        // 外へ出る手は等速で滑らせ、指を離した勢いのままのれんをくぐらせる（出だしが遅い easeIn だと、離した所で一度止まって見える）。
        // 長さはお庭を歩き出す猫（`CatJamWalker.slide`）と揃え、くぐり終える前から外の猫を重ねて出す。
        let animation: Animation = exits ? .linear(duration: CatJamWalker.slide) : .spring(response: 0.3, dampingFraction: 0.82)
        withGameAnimation(animation) {
            for move in moves {
                guard model.move(move.cat, move.direction, distance: move.distance) else { break }
            }
            also()
        }
    }

    private func accessibleSlide(_ cat: Int, _ direction: CatJamDirection) {
        guard model.board.isAwake(cat) else {
            model.bump(cat)
            AccessibilityNotification.Announcement(tr("ぐっすり寝ていて、まだ動かない")).post()
            return
        }
        guard let grid = model.board.occupancy() else { return }
        let reach = model.board.reach(cat, direction, grid: grid)
        if model.board.exitDoor(cat, direction, grid: grid) != nil {
            play([CatJamMove(cat: cat, direction: direction, distance: reach + 1)])
            AccessibilityNotification.Announcement(tr("お庭へおでかけした")).post()
        } else if reach > 0 {
            play([CatJamMove(cat: cat, direction: direction, distance: reach)])
        } else {
            model.bump(cat)
            AccessibilityNotification.Announcement(tr("そちらには動かせない")).post()
        }
    }

    // MARK: - 読み上げ

    private func accessibilityLabel(_ cat: CatJamCat) -> String {
        if cat.isKitten { return tr("%@の子ねこ", cat.coat.name) }
        let axis = cat.axis == .horizontal ? tr("横向き") : tr("縦向き")
        return tr("%1$@のねこ（%2$@）", cat.coat.name, axis)
    }

    private func accessibilityValue(_ cat: CatJamCat) -> String {
        guard let origin = model.board.positions[cat.id] else { return tr("お庭へおでかけした") }
        let place = tr("%1$lld 行目・%2$lld 列目から", origin.row + 1, origin.column + 1)
        let wait = model.board.turnsUntilAwake(cat.id)
        return wait > 0 ? tr("%1$@。ぐっすり寝ていて、あと %2$lld 手で起きる", place, wait) : place
    }
}

/// ドラッグ中の猫を指の位置までずらす。ずれ（`CatJamDragState.offset`）を読むのはここだけにして、
/// 指が動くたびに描き直すのを、この猫のずらしだけに閉じ込める。
private struct CatJamDragShift: ViewModifier {
    let drag: CatJamDragState
    let cat: Int

    func body(content: Content) -> some View {
        content.offset(drag.cat == cat ? drag.offset : .zero)
    }
}
