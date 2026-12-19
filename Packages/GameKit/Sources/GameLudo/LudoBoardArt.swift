import SwiftUI
import Core

// MARK: - 盤の色

/// 盤・駒の色（#3376 の作り直し）。`Color` は成分を取り出せないので数値で持つ（`Theme.Hex` と同じ理由）。
///
/// 4 色は原色ではなく、彩度を落とした煉瓦・深緑・からし・藍にそろえる（会長「デザインが終わってる」2026-12 の作り直し）。
/// 盤は生成りの紙、縁はバックギャモンの盤と同じ系統の木（`BackgammonBoardStyle.frame`）。
public enum LudoBoardStyle {
    /// マスの紙。
    public static let paper: UInt32 = 0xFAF3E3
    /// 陣地の中庭（紙より少し明るい）。
    public static let courtyard: UInt32 = 0xFFFBF2
    /// マス目の線。
    public static let line: UInt32 = 0xD9CBB0
    /// ★（安全マス）の色。
    public static let star: UInt32 = 0xA8987F
    /// 木の縁（上が明るく、下が深い）。
    public static let woodLight: UInt32 = 0xA87650
    public static let woodDeep: UInt32 = 0x744A2E

    public static let red: UInt32 = 0xCC5546
    public static let green: UInt32 = 0x3E9065
    public static let yellow: UInt32 = 0xDDA63B
    public static let blue: UInt32 = 0x3E70B5

    /// 席の色（地）。
    public static func color(_ seat: LudoSeat) -> UInt32 {
        switch seat {
        case .red:    return red
        case .green:  return green
        case .yellow: return yellow
        case .blue:   return blue
        }
    }

    /// 席の色の影の側（駒の厚み・中央の三角の奥・窪みの影）。
    public static func deep(_ seat: LudoSeat) -> UInt32 { mix(color(seat), 0x2A1E16, 0.32) }
    /// 席の色の光の側（駒の照り・窪みの底）。
    public static func light(_ seat: LudoSeat) -> UInt32 { mix(color(seat), 0xFFFFFF, 0.42) }
    /// 席の色を紙に薄く溶かした色（陣地の窪み・サイコロ置き場の地）。
    public static func wash(_ seat: LudoSeat) -> UInt32 { mix(color(seat), paper, 0.78) }

    /// 2 色を `t`（0〜1。1 で `b`）で混ぜる。
    public static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ shift: UInt32) -> Double { Double((v >> shift) & 0xFF) }
        func blend(_ shift: UInt32) -> UInt32 {
            UInt32((ch(a, shift) * (1 - t) + ch(b, shift) * t).rounded()) << shift
        }
        return blend(16) | blend(8) | blend(0)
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

    public static let singleScale: CGFloat = 0.8
    public static let stackedScale: CGFloat = 0.54
    /// 陣地の窪みに収まる駒（窪みの直径 1.3 マスより少し小さい）。
    public static let yardScale: CGFloat = 0.92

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
                    result.append(Placed(ref: ref, center: center, scale: yardScale))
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
            if members.count > 4 {
                // 5 駒以上（別の色が同じ安全マスに入った）は格子に並べ直し、小さくして重ねない。
                let cols = Int(Double(members.count).squareRoot().rounded(.up))
                let rows = (members.count + cols - 1) / cols
                // 1 マスを cols 等分した間隔に、その 9 割の直径の駒を置く（直径 ≦ 間隔なので隣と重ならず、マスからもはみ出ない）。
                let step = 1 / CGFloat(cols)
                let scale = step * 0.9
                for (i, (ref, center)) in members.enumerated() {
                    let dx = (CGFloat(i % cols) - CGFloat(cols - 1) / 2) * step
                    let dy = (CGFloat(i / cols) - CGFloat(rows - 1) / 2) * step
                    result.append(Placed(ref: ref, center: CGPoint(x: center.x + dx, y: center.y + dy), scale: scale))
                }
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
///
/// 陣地は色の地に紙の中庭を置き、駒の置き場は窪み（上が影・下が照り）に見せる。手番の席の陣地は白い縁で囲む（静止の印）。
struct LudoBoardCanvas: View {
    let cell: CGFloat
    /// 手番の席（陣地を白い縁で囲む）。終局後は nil。
    var currentSeat: LudoSeat?

    var body: some View {
        Canvas { ctx, _ in
            let n = CGFloat(LudoGeometry.gridSize)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: n * cell, height: n * cell)),
                     with: .color(Color(hex: LudoBoardStyle.paper)))

            func rect(_ c: LudoGeometry.Cell) -> CGRect {
                CGRect(x: CGFloat(c.col) * cell, y: CGFloat(c.row) * cell, width: cell, height: cell)
            }
            func color(_ hex: UInt32) -> Color { Color(hex: hex) }
            let lineColor = color(LudoBoardStyle.line)
            let hair = max(0.5, cell * 0.03)

            // 陣地。
            for seat in LudoSeat.allCases {
                let o = LudoGeometry.yardOrigin(seat)
                let area = CGRect(x: CGFloat(o.col) * cell, y: CGFloat(o.row) * cell, width: cell * 6, height: cell * 6)
                ctx.fill(Path(area), with: .linearGradient(
                    Gradient(colors: [color(LudoBoardStyle.mix(LudoBoardStyle.color(seat), 0xFFFFFF, 0.12)),
                                      color(LudoBoardStyle.color(seat)),
                                      color(LudoBoardStyle.mix(LudoBoardStyle.color(seat), 0x2A1E16, 0.12))]),
                    startPoint: CGPoint(x: area.minX, y: area.minY), endPoint: CGPoint(x: area.maxX, y: area.maxY)))
                // 中庭（紙）。縁の内側に影を落として、色の地より一段低く見せる。
                let yard = area.insetBy(dx: cell * 0.72, dy: cell * 0.72)
                let yardPath = Path(roundedRect: yard, cornerRadius: cell * 0.7, style: .continuous)
                ctx.fill(yardPath, with: .color(color(LudoBoardStyle.courtyard)))
                ctx.stroke(yardPath, with: .linearGradient(
                    Gradient(colors: [Color.black.opacity(0.22), Color.black.opacity(0.0)]),
                    startPoint: CGPoint(x: yard.midX, y: yard.minY), endPoint: CGPoint(x: yard.midX, y: yard.minY + cell * 0.6)),
                    lineWidth: cell * 0.16)
                ctx.stroke(yardPath, with: .color(color(LudoBoardStyle.deep(seat)).opacity(0.35)), lineWidth: hair * 1.5)
                // 駒の置き場（窪み）。上の縁が影、下の縁が照り。
                for piece in 0..<LudoBoard.piecesPerSeat {
                    let p = LudoGeometry.yardSpot(seat, piece: piece)
                    let r = cell * 0.62
                    let hole = CGRect(x: p.x * cell - r, y: p.y * cell - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: hole), with: .linearGradient(
                        Gradient(colors: [color(LudoBoardStyle.mix(LudoBoardStyle.wash(seat), LudoBoardStyle.deep(seat), 0.35)),
                                          color(LudoBoardStyle.wash(seat))]),
                        startPoint: CGPoint(x: hole.midX, y: hole.minY), endPoint: CGPoint(x: hole.midX, y: hole.maxY)))
                    ctx.stroke(Path(ellipseIn: hole.insetBy(dx: hair, dy: hair)), with: .linearGradient(
                        Gradient(colors: [Color.black.opacity(0.18), Color.white.opacity(0.9)]),
                        startPoint: CGPoint(x: hole.midX, y: hole.minY), endPoint: CGPoint(x: hole.midX, y: hole.maxY)),
                        lineWidth: hair * 2)
                }
                if seat == currentSeat {
                    // 手番の席: 陣地の内側を白い縁で囲む（4 色どれの上でも見える）。
                    let ring = area.insetBy(dx: cell * 0.14, dy: cell * 0.14)
                    ctx.stroke(Path(roundedRect: ring, cornerRadius: cell * 0.4, style: .continuous),
                               with: .color(.white.opacity(0.95)), lineWidth: cell * 0.14)
                }
            }

            // 外周。スタートマスはその色で塗り、白い★（安全）を置く。
            let startColors = Dictionary(uniqueKeysWithValues: LudoSeat.allCases.map { ($0.startTrackIndex, $0) })
            for (index, c) in LudoGeometry.track.enumerated() {
                let r = rect(c)
                if let seat = startColors[index] {
                    ctx.fill(Path(r), with: .color(color(LudoBoardStyle.color(seat))))
                    ctx.fill(Self.starPath(in: r.insetBy(dx: cell * 0.2, dy: cell * 0.2)), with: .color(.white.opacity(0.92)))
                } else if LudoGeometry.starTrackIndices.contains(index) {
                    ctx.fill(Path(r), with: .color(color(LudoBoardStyle.mix(LudoBoardStyle.paper, LudoBoardStyle.star, 0.12))))
                    ctx.fill(Self.starPath(in: r.insetBy(dx: cell * 0.17, dy: cell * 0.17)), with: .color(color(LudoBoardStyle.star)))
                }
            }

            // ゴール手前の直線。外側から中央へ少しずつ濃くする。
            for seat in LudoSeat.allCases {
                for (i, c) in LudoGeometry.homeColumn(seat).enumerated() {
                    let t = Double(i) / 4 * 0.25
                    ctx.fill(Path(rect(c)), with: .color(color(LudoBoardStyle.mix(LudoBoardStyle.color(seat), 0x2A1E16, t))))
                }
                // 直線の入口の矢印（外周の最後のマス → 自分の色の直線）。
                if let t = LudoBoard.trackIndex(seat: seat, progress: LudoBoard.lastTrackProgress) {
                    let from = rect(LudoGeometry.track[t])
                    let to = rect(LudoGeometry.homeColumn(seat)[0])
                    ctx.fill(Self.arrowPath(in: from.insetBy(dx: cell * 0.24, dy: cell * 0.24),
                                            toward: CGPoint(x: to.midX - from.midX, y: to.midY - from.midY)),
                             with: .color(color(LudoBoardStyle.color(seat))))
                }
            }

            // マス目の線（外周と直線をまとめて 1 本の太さで引く）。
            var grid = Path()
            for c in LudoGeometry.track { grid.addRect(rect(c)) }
            for seat in LudoSeat.allCases { for c in LudoGeometry.homeColumn(seat) { grid.addRect(rect(c)) } }
            ctx.stroke(grid, with: .color(lineColor), lineWidth: hair * 1.4)

            // 中央のゴール（4 色の三角。外側が明るく、中央へ深くなる）。
            let lo = 6 * cell, hi = 9 * cell, mid = 7.5 * cell
            let center = CGPoint(x: mid, y: mid)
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
                path.addLine(to: center)
                path.closeSubpath()
                let edgeMid = CGPoint(x: (pts[0].x + pts[1].x) / 2, y: (pts[0].y + pts[1].y) / 2)
                ctx.fill(path, with: .linearGradient(
                    Gradient(colors: [color(LudoBoardStyle.mix(LudoBoardStyle.color(seat), 0xFFFFFF, 0.1)),
                                      color(LudoBoardStyle.deep(seat))]),
                    startPoint: edgeMid, endPoint: center))
            }
            var seams = Path()
            seams.move(to: CGPoint(x: lo, y: lo)); seams.addLine(to: CGPoint(x: hi, y: hi))
            seams.move(to: CGPoint(x: hi, y: lo)); seams.addLine(to: CGPoint(x: lo, y: hi))
            ctx.stroke(seams, with: .color(color(LudoBoardStyle.paper).opacity(0.85)), lineWidth: hair * 2.4)
            ctx.stroke(Path(CGRect(x: lo, y: lo, width: hi - lo, height: hi - lo)), with: .color(lineColor), lineWidth: hair * 1.4)
            // 真ん中の小さな円盤（ゴールの印）。
            let medal = CGRect(x: mid - cell * 0.42, y: mid - cell * 0.42, width: cell * 0.84, height: cell * 0.84)
            ctx.fill(Path(ellipseIn: medal.offsetBy(dx: 0, dy: cell * 0.05)), with: .color(.black.opacity(0.18)))
            ctx.fill(Path(ellipseIn: medal), with: .color(color(LudoBoardStyle.courtyard)))
            ctx.fill(Self.starPath(in: medal.insetBy(dx: cell * 0.17, dy: cell * 0.17)), with: .color(color(0xC9A24A)))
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

    /// `rect` の中に、`direction` の向きを指す三角の矢印。
    static func arrowPath(in rect: CGRect, toward direction: CGPoint) -> Path {
        let len = max(hypot(direction.x, direction.y), 0.001)
        let d = CGPoint(x: direction.x / len, y: direction.y / len)
        let n = CGPoint(x: -d.y, y: d.x)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let h = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: CGPoint(x: c.x + d.x * h, y: c.y + d.y * h))
        path.addLine(to: CGPoint(x: c.x - d.x * h * 0.6 + n.x * h * 0.8, y: c.y - d.y * h * 0.6 + n.y * h * 0.8))
        path.addLine(to: CGPoint(x: c.x - d.x * h * 0.6 - n.x * h * 0.8, y: c.y - d.y * h * 0.6 - n.y * h * 0.8))
        path.closeSubpath()
        return path
    }
}

/// 盤の木の縁（厚みの影と、うっすらした木目）。盤（`LudoBoardCanvas`）はこの内側に置く。
struct LudoWoodFrame: View {
    let side: CGFloat

    var body: some View {
        ZStack {
            // 盤の厚み（下にずらした深い色）と、机に落ちる影。
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(Color(hex: LudoBoardStyle.mix(LudoBoardStyle.woodDeep, 0x000000, 0.25)))
                .offset(y: max(3, side * 0.012))
                .shadow(color: .black.opacity(0.22), radius: 8, y: 6)
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: LudoBoardStyle.woodLight), Color(hex: LudoBoardStyle.woodDeep)],
                                     startPoint: .top, endPoint: .bottom))
            Canvas { ctx, size in
                // 木目: ゆるく波打つ細い線を数本。
                for i in 0..<9 {
                    let y0 = size.height * (CGFloat(i) + 0.5) / 9
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y0))
                    p.addCurve(to: CGPoint(x: size.width, y: y0 + size.height * 0.012 * (i.isMultiple(of: 2) ? 1 : -1)),
                               control1: CGPoint(x: size.width * 0.3, y: y0 - size.height * 0.02),
                               control2: CGPoint(x: size.width * 0.7, y: y0 + size.height * 0.025))
                    ctx.stroke(p, with: .color(.black.opacity(0.07)), lineWidth: max(0.6, side * 0.003))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            // 上の縁の照り。
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)],
                                             startPoint: .top, endPoint: .center), lineWidth: 1.5)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

// MARK: - 駒

/// 駒 1 つ。上から見たコマ（厚み・照り・つまみ）を描く。
/// 動かせる駒は白と青緑の二重の輪、直前に動いた駒は黄の輪（どちらも静止の印。Reduce Motion でも同じ見た目）。
struct LudoPieceView: View {
    let seat: LudoSeat
    let diameter: CGFloat
    let isMovable: Bool
    let isLastMoved: Bool

    var body: some View {
        let d = diameter
        let base = Color(hex: LudoBoardStyle.color(seat))
        let deep = Color(hex: LudoBoardStyle.deep(seat))
        let light = Color(hex: LudoBoardStyle.light(seat))
        ZStack {
            // 盤に落ちる影。
            Ellipse()
                .fill(Color.black.opacity(0.3))
                .frame(width: d * 0.96, height: d * 0.62)
                .offset(x: d * 0.04, y: d * 0.26)
                .blur(radius: max(0.5, d * 0.05))
            // 厚み（下の縁）。
            Circle()
                .fill(deep)
                .offset(y: d * 0.08)
            // 天面。左上から光が当たる。
            Circle()
                .fill(RadialGradient(colors: [light, base, deep], center: UnitPoint(x: 0.34, y: 0.3),
                                     startRadius: 0, endRadius: d * 0.72))
            Circle()
                .strokeBorder(Color.white.opacity(0.92), lineWidth: max(1, d * 0.07))
            // つまみ。
            Circle()
                .fill(RadialGradient(colors: [light, base], center: UnitPoint(x: 0.35, y: 0.3),
                                     startRadius: 0, endRadius: d * 0.26))
                .frame(width: d * 0.44, height: d * 0.44)
                .shadow(color: deep.opacity(0.7), radius: max(0.5, d * 0.03), y: d * 0.04)
            // 照り。
            Ellipse()
                .fill(Color.white.opacity(0.6))
                .frame(width: d * 0.22, height: d * 0.12)
                .rotationEffect(.degrees(-30))
                .offset(x: -d * 0.17, y: -d * 0.2)
            if isLastMoved {
                Circle()
                    .strokeBorder(Theme.Fill.yellow, lineWidth: max(2, d * 0.09))
                    .padding(-max(2.5, d * 0.1))
            }
            if isMovable {
                Circle()
                    .strokeBorder(Color.white, lineWidth: max(4.5, d * 0.17))
                    .padding(-max(5, d * 0.2))
                Circle()
                    .strokeBorder(Theme.teal, lineWidth: max(3, d * 0.11))
                    .padding(-max(4.5, d * 0.18))
            }
        }
        .offset(y: -d * 0.04)
        .frame(width: d, height: d)
    }
}

// MARK: - サイコロ

/// サイコロ 1 個（目 1〜6）。白い角丸の立方体を斜め上から見た形（下に厚み）。1 の目だけ珊瑚色（サイコロ役づくりと同じ）。
struct LudoDieFace: View {
    let value: Int

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
                    .fill(Color(hex: 0xD9CFC0))
                    .offset(y: s * 0.06)
                RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white, Color(hex: 0xF1EBE1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.14), lineWidth: max(0.5, s * 0.02)))
                ForEach(Array(LudoDieFace.pips(value).enumerated()), id: \.offset) { _, p in
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: value == 1 ? 0xC93D2E : 0x2B2624),
                                                      Color(hex: value == 1 ? 0xE2685A : 0x4A3B33)],
                                             center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: s * 0.12))
                        .frame(width: s * (value == 1 ? 0.24 : 0.17), height: s * (value == 1 ? 0.24 : 0.17))
                        .position(x: p.x * s, y: p.y * s)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// 目 1〜6 の点の位置（0〜1 の座標）。
    static func pips(_ value: Int) -> [CGPoint] {
        let l: CGFloat = 0.27, c: CGFloat = 0.5, r: CGFloat = 0.73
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

/// サイコロが転がる 1 コマ（`keyframeAnimator` の値）。
struct LudoDieTumble {
    var lift: CGFloat = 0
    var angle: Double = 0
}

// MARK: - 取った・ゴールした印

/// 取った・ゴールしたマスに 1 回だけ広がって消える輪と粒。Reduce Motion のときは View が出さない。
struct LudoBurstView: View {
    let color: Color
    let diameter: CGFloat
    @State private var expanded = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(color, lineWidth: max(2, diameter * 0.08))
                .scaleEffect(expanded ? 1.5 : 0.4)
            ForEach(0..<8, id: \.self) { i in
                Circle()
                    .fill(i.isMultiple(of: 2) ? color : Theme.Fill.yellow)
                    .frame(width: diameter * 0.14, height: diameter * 0.14)
                    .offset(y: -(expanded ? diameter * 0.85 : diameter * 0.2))
                    .rotationEffect(.degrees(Double(i) * 45))
            }
        }
        .frame(width: diameter, height: diameter)
        .opacity(expanded ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withGameAnimation(.easeOut(duration: LudoMotion.burstDuration)) { expanded = true }
        }
    }
}
