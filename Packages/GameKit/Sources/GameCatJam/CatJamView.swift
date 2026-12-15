import SwiftUI
import Core
import CoreOjisanPixel

/// ねこのおでかけ（企画倉庫のデモ）の画面。
///
/// 猫をドラッグで上下左右に滑らせ（何マスでも 1 手）、同じ毛色の猫ドア（のれん）へ、のれんの幅と体の幅が合う向きで
/// 押し込むと外へ出ていく。全員出たらクリア。盤の下に「元に戻す」「やり直し」とステージの切り替え、
/// クリアしたらおじさんの一言と★（最短手数との比較）。広告・解析・中断データの保存はつながない（モック）。
struct CatJamView: View {
    private let services: GameServices
    @State private var model: CatJamModel
    /// ドラッグ中の猫・決まった軸・ずらした量（pt。動ける幅で止める）。
    @State private var dragging: Int?
    @State private var dragAxis: CatJamAxis?
    @State private var dragOffset: CGFloat = 0
    /// クリアの絵を少し見せてからカードを出す。`clearSerial` はクリアのたびに増やし、古い待ちを捨てる。
    @State private var showsClearCard = false
    @State private var clearSerial = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 壁の厚み（1 マスに対する割合）。
    private static let wallRatio: CGFloat = 0.38

    /// `model` はテストで途中の盤から描くときだけ渡す。
    init(services: GameServices, model: CatJamModel? = nil) {
        self.services = services
        _model = State(initialValue: model ?? CatJamModel(stage: Self.launchStage))
    }

    /// 動作確認用: 起動引数 `-catJamStage 7` でそのステージから始める（DEBUG のときだけ）。
    private static var launchStage: Int {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-catJamStage"), i + 1 < args.count, let stage = Int(args[i + 1]) {
            return stage
        }
        #endif
        return 1
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            board
                .gameClearCard(isPresented: showsClearCard && model.isCleared, title: tr("クリア！"),
                               details: [tr("ステージ %lld", model.stage),
                                         tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves),
                                         starsText],
                               primaryAction: nextStageAction)
                .layoutPriority(1)
            messageLine
            controls
            RecommendationArea(services: services, isFinished: model.isCleared, showsPlayStreak: false)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .gameChrome(title: tr("ねこのおでかけ"), review: services.review,
                    newGame: GameChromeNewGame(.solo, hasProgressToLose: model.hasProgressToLose) {
                        withGameAnimation { model.restart() }
                    },
                    hidesHowToPlay: true)
        .onChange(of: model.isCleared) { _, cleared in
            guard cleared else {
                showsClearCard = false
                return
            }
            AccessibilityNotification.Announcement(tr("みんなお庭へおでかけした！ クリア")).post()
            clearSerial += 1
            let serial = clearSerial
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.4 : 1.4))
                guard model.isCleared, clearSerial == serial else { return }
                showsClearCard = true
            }
        }
        #if DEBUG
        .task { await debugAutoplay() }
        #endif
    }

    // MARK: - 上の段（題・手数・遊び方・ステージ）

    private var header: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("ねこのおでかけ"))
                    .scaledFont(20, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(tr("手数 %1$lld（最短 %2$lld）", model.moves, model.minimumMoves))
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
            }
            Text(tr("ねこを同じ毛色ののれんへ滑らせよう。のれんの幅と体の幅がぴったりなら、お庭へおでかけ"))
                .scaledFont(13, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.inkSubText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            stagePicker
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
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
            Text(tr("ステージ %1$lld / %2$lld", model.stage, CatJamStages.count))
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
            let columns = CGFloat(model.board.width), rows = CGFloat(model.board.height)
            let cell = max(16, min(72, floor(min(geo.size.width / (columns + Self.wallRatio * 2),
                                                 geo.size.height / (rows + Self.wallRatio * 2)))))
            let wall = floor(cell * Self.wallRatio)
            let size = CGSize(width: cell * columns + wall * 2, height: cell * rows + wall * 2)
            ZStack(alignment: .topLeading) {
                CatJamRoom(columns: model.board.width, rows: model.board.height, cell: cell, wall: wall)
                ForEach(Array(model.board.doors.enumerated()), id: \.offset) { _, door in
                    doorView(door, cell: cell, wall: wall)
                }
                ForEach(Array(model.board.furniture.sorted { ($0.row, $0.column) < ($1.row, $1.column) }), id: \.self) { spot in
                    CatJamFurnitureView(cell: cell, variant: spot.row * 7 + spot.column * 3)
                        .position(x: wall + (CGFloat(spot.column) + 0.5) * cell, y: wall + (CGFloat(spot.row) + 0.5) * cell)
                }
                // 猫は部屋（壁の外側の縁）で切り抜く。ドアを抜けた猫は壁の向こうへ消えていく。
                ZStack(alignment: .topLeading) {
                    ForEach(model.board.cats) { cat in
                        catView(cat, cell: cell, wall: wall)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: wall * 0.8, style: .continuous))
                if let last = model.lastDeparture {
                    CatJamCheer(size: cell * 0.5)
                        .position(cheerPoint(last.departure, cat: last.cat, cell: cell, wall: wall))
                        .id(last.departure.serial)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(6)
        .background(LinearGradient(colors: [Color(hex: 0xE8F5D8), Color(hex: 0xCFE8B4)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 5)
        .frame(minHeight: 220)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("部屋"))
    }

    private func doorView(_ door: CatJamDoor, cell: CGFloat, wall: CGFloat) -> some View {
        let start = CGFloat(door.offset) * cell + wall
        let along = CGFloat(door.width) * cell
        let floorWidth = CGFloat(model.board.width) * cell, floorHeight = CGFloat(model.board.height) * cell
        let center: CGPoint
        switch door.side {
        case .up: center = CGPoint(x: start + along / 2, y: wall / 2)
        case .down: center = CGPoint(x: start + along / 2, y: wall + floorHeight + wall / 2)
        case .left: center = CGPoint(x: wall / 2, y: start + along / 2)
        case .right: center = CGPoint(x: wall + floorWidth + wall / 2, y: start + along / 2)
        }
        return CatJamDoorView(door: door, cell: cell, depth: wall * 0.86, showsCharm: showsCharms,
                              glowing: model.isCleared)
            .position(center)
    }

    private var showsCharms: Bool { model.board.coatCount >= CatJamArt.charmCoatThreshold }

    private func catView(_ cat: CatJamCat, cell: CGFloat, wall: CGFloat) -> some View {
        let index = cat.id
        let departure = model.departures[index]
        let origin = model.board.positions[index] ?? departure?.origin ?? CatJamCell(row: 0, column: 0)
        let horizontal = cat.axis == .horizontal
        let length = CGFloat(CatJamBoard.catLength)
        let width = horizontal ? cell * length : cell
        let height = horizontal ? cell : cell * length
        var x = wall + CGFloat(origin.column) * cell + width / 2
        var y = wall + CGFloat(origin.row) * cell + height / 2
        if let departure {
            // 壁の外まで（体の長さ + 壁 + 少し）滑り出る。
            let out = cell * (length + 0.6) + wall
            x += CGFloat(departure.direction.columnStep) * out
            y += CGFloat(departure.direction.rowStep) * out
        }
        let isDragging = dragging == index
        let shift = isDragging ? dragOffset : 0
        let sleeping = model.board.positions[index] == nil ? 0 : model.board.turnsUntilAwake(index)
        return CatJamCatView(coat: cat.coat, axis: cat.axis, cell: cell, showsCharm: showsCharms, sleepingTurns: sleeping)
            .frame(width: width, height: height)
            .scaleEffect(isDragging ? 1.05 : (departure == nil ? 1 : 0.9))
            .shadow(color: .black.opacity(isDragging ? 0.25 : 0.1), radius: isDragging ? 6 : 2, y: isDragging ? 4 : 1)
            // 当たり判定と読み上げは猫の大きさのうちに付ける（`.position` の後ろだと盤全体が当たり判定になる）。
            .contentShape(Rectangle())
            .gesture(dragGesture(cat, cell: cell))
            .allowsHitTesting(departure == nil && !model.isCleared)
            .accessibilityHidden(departure != nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel(cat))
            .accessibilityValue(accessibilityValue(cat))
            .accessibilityAction(named: tr("上へ")) { accessibleSlide(index, .up) }
            .accessibilityAction(named: tr("下へ")) { accessibleSlide(index, .down) }
            .accessibilityAction(named: tr("左へ")) { accessibleSlide(index, .left) }
            .accessibilityAction(named: tr("右へ")) { accessibleSlide(index, .right) }
            .offset(x: dragAxis == .horizontal ? shift : 0, y: dragAxis == .vertical ? shift : 0)
            .position(x: x, y: y)
            .zIndex(isDragging ? 2 : (departure == nil ? 1 : 0))
    }

    /// 出ていった猫のドアの前（ハートが浮く所）。
    private func cheerPoint(_ departure: CatJamDeparture, cat: Int, cell: CGFloat, wall: CGFloat) -> CGPoint {
        let horizontal = model.board.cats[cat].axis == .horizontal
        let length = CGFloat(CatJamBoard.catLength)
        let width = horizontal ? cell * length : cell
        let height = horizontal ? cell : cell * length
        var x = wall + CGFloat(departure.origin.column) * cell + width / 2
        var y = wall + CGFloat(departure.origin.row) * cell + height / 2
        switch departure.direction {
        case .up: y = wall * 0.5
        case .down: y = wall * 1.5 + CGFloat(model.board.height) * cell - wall
        case .left: x = wall * 0.5
        case .right: x = wall * 1.5 + CGFloat(model.board.width) * cell - wall
        }
        return CGPoint(x: x, y: y)
    }

    // MARK: - ドラッグ

    /// 軸ごとの、負の向き・正の向き（横なら左・右、縦なら上・下）。
    private func directions(_ axis: CatJamAxis) -> (negative: CatJamDirection, positive: CatJamDirection) {
        axis == .horizontal ? (.left, .right) : (.up, .down)
    }

    /// `cat` を `axis` に沿って動かせる幅（マス。外へ出られる向きは + 0.7 マス、ドアへ頭を入れるところまで）。
    private func dragLimits(_ cat: Int, _ axis: CatJamAxis) -> (low: CGFloat, high: CGFloat,
                                                                 reachLow: Int, reachHigh: Int, exitLow: Bool, exitHigh: Bool) {
        guard let grid = model.board.occupancy(), model.board.isAwake(cat) else { return (0, 0, 0, 0, false, false) }
        let (negative, positive) = directions(axis)
        let reachLow = model.board.reach(cat, negative, grid: grid)
        let reachHigh = model.board.reach(cat, positive, grid: grid)
        let exitLow = model.board.exitDoor(cat, negative, grid: grid) != nil
        let exitHigh = model.board.exitDoor(cat, positive, grid: grid) != nil
        return (-(CGFloat(reachLow) + (exitLow ? 0.7 : 0)), CGFloat(reachHigh) + (exitHigh ? 0.7 : 0),
                reachLow, reachHigh, exitLow, exitHigh)
    }

    private func dragGesture(_ cat: CatJamCat, cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                if dragging != cat.id {
                    dragging = cat.id
                    dragAxis = nil
                }
                // 最初に大きく動いた向きで軸を決め、そのドラッグの間は変えない。
                if dragAxis == nil {
                    let w = abs(value.translation.width), h = abs(value.translation.height)
                    guard max(w, h) > 8 else { return }
                    dragAxis = w >= h ? .horizontal : .vertical
                }
                guard let axis = dragAxis else { return }
                let limits = dragLimits(cat.id, axis)
                let along = axis == .horizontal ? value.translation.width : value.translation.height
                dragOffset = min(max(along, limits.low * cell), limits.high * cell)
            }
            .onEnded { _ in
                defer { if dragging == cat.id || dragging == nil { dragAxis = nil } }
                guard let axis = dragAxis else {
                    dragging = nil
                    dragOffset = 0
                    return
                }
                let limits = dragLimits(cat.id, axis)
                let (negative, positive) = directions(axis)
                let moved = dragOffset / cell
                var move: (CatJamDirection, Int)?
                if limits.exitHigh, moved > CGFloat(limits.reachHigh) + 0.3 {
                    move = (positive, limits.reachHigh + 1)
                } else if limits.exitLow, moved < -(CGFloat(limits.reachLow) + 0.3) {
                    move = (negative, limits.reachLow + 1)
                } else {
                    let delta = Int(moved.rounded())
                    let clamped = min(max(delta, -limits.reachLow), limits.reachHigh)
                    if clamped > 0 { move = (positive, clamped) } else if clamped < 0 { move = (negative, -clamped) }
                }
                if !model.board.isAwake(cat.id) {
                    AccessibilityNotification.Announcement(tr("ぐっすり寝ていて、まだ動かない")).post()
                }
                play(move.map { (cat.id, $0.0, $0.1) }) {
                    dragging = nil
                    dragOffset = 0
                }
            }
    }

    /// 1 手を演出つきで指す。外へ出る手はゆっくり、ふつうの手はばねで。
    private func play(_ move: (cat: Int, direction: CatJamDirection, distance: Int)?, also: () -> Void = {}) {
        guard let move else {
            withGameAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { also() }
            return
        }
        let reach = model.board.occupancy().map { model.board.reach(move.cat, move.direction, grid: $0) } ?? 0
        let exits = move.distance > reach
        let animation: Animation = exits ? .easeIn(duration: 0.5) : .spring(response: 0.3, dampingFraction: 0.82)
        withGameAnimation(animation) {
            model.move(move.cat, move.direction, distance: move.distance)
            also()
        }
    }

    private func accessibleSlide(_ cat: Int, _ direction: CatJamDirection) {
        guard model.board.isAwake(cat) else {
            AccessibilityNotification.Announcement(tr("ぐっすり寝ていて、まだ動かない")).post()
            return
        }
        guard let grid = model.board.occupancy() else { return }
        let reach = model.board.reach(cat, direction, grid: grid)
        if model.board.exitDoor(cat, direction, grid: grid) != nil {
            play((cat, direction, reach + 1))
            AccessibilityNotification.Announcement(tr("お庭へおでかけした")).post()
        } else if reach > 0 {
            play((cat, direction, reach))
        } else {
            AccessibilityNotification.Announcement(tr("そちらには動かせない")).post()
        }
    }

    // MARK: - 盤の下

    /// クリアしたらおじさんの一言と★、遊んでいる間は残りの猫の数とこつ。高さは常に確保して盤が跳ねないようにする。
    private var messageLine: some View {
        ZStack {
            if model.isCleared {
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
                Text(tr("あと %lld 匹。のれんの幅と、ねこの体の幅をそろえよう", model.board.remainingCats))
                    .scaledFont(13, weight: .semibold, design: .rounded)
                    .foregroundStyle(Theme.inkSubText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: 40)
    }

    private var ojisanLine: String {
        switch model.stars {
        case 3: tr("最短でみんなおでかけ！ お庭はぽかぽかだ")
        case 2: tr("みんな出られたねえ。もう少し近道もあるよ")
        default: tr("ふう、やっと全員お庭へ。ゆっくりひなたぼっこしな")
        }
    }

    private var starsText: String {
        tr("★ %lld / 3", model.stars)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if model.isCleared {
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

    private func accessibilityLabel(_ cat: CatJamCat) -> String {
        let axis = cat.axis == .horizontal ? tr("横向き") : tr("縦向き")
        return tr("%1$@のねこ（%2$@）", cat.coat.name, axis)
    }

    private func accessibilityValue(_ cat: CatJamCat) -> String {
        guard let origin = model.board.positions[cat.id] else { return tr("お庭へおでかけした") }
        let row = origin.row + 1, column = origin.column + 1
        let place = tr("%1$lld 行目・%2$lld 列目から", row, column)
        let wait = model.board.turnsUntilAwake(cat.id)
        return wait > 0 ? tr("%1$@。ぐっすり寝ていて、あと %2$lld 手で起きる", place, wait) : place
    }

    // MARK: - 動作確認

    #if DEBUG
    /// 動作確認用: 起動引数 `-catJamAutoplay 0` で、1.5 秒待ってからソルバーの最短手順を 0.9 秒ごとに演出つきで指す
    /// （0 なら最後まで、n なら最初の n 手。シミュレータで出ていく様子を撮るため・DEBUG だけ）。
    private func debugAutoplay() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-catJamAutoplay"), i + 1 < args.count, let count = Int(args[i + 1]) else { return }
        guard let solution = CatJamSolver.solve(model.board) else { return }
        let steps = count > 0 ? Array(solution.prefix(count)) : solution
        try? await Task.sleep(for: .seconds(1.5))
        for step in steps {
            play((step.cat, step.direction, step.distance))
            try? await Task.sleep(for: .seconds(0.9))
        }
    }
    #endif
}
