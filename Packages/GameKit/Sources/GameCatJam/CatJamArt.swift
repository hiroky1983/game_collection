import CoreGraphics
import ImageIO
import SwiftUI
import Core

/// 猫の絵のポーズ。部屋の中は寝そべり、子ねこはおすわり、お庭へ出たら伸びをして歩き、クリアのあとは横向きに座る。
enum CatJamPose: CaseIterable, Sendable {
    case sleep
    case stretch
    case sitFront
    case sitSide

    var fileKey: String {
        switch self {
        case .sleep: "sleep"
        case .stretch: "stretch"
        case .sitFront: "sit_front"
        case .sitSide: "sit_side"
        }
    }
}

/// 猫の絵。**猫は会長の猫（CoreCatArt）の色違いの絵だけを使い、コードで猫を描かない**（会長 2026-12）。
///
/// 絵は `Resources/Cats/catjam_<毛色>_<ポーズ>.png`。`Scripts/generate-catjam-coats.py` が CoreCatArt の絵
/// （出所と利用条件は CoreCatArt と同じ＝docs/design/cat-puzzle-2250/README.md「猫の絵の出所」）から、
/// 灰色の毛だけを塗り替えて書き出したもの。白い毛・輪郭・赤い首輪・金の鈴は元のまま。
/// 寝そべりは 192×101（約 1.9:1）で 2 マスの猫にほぼそのままの比率で収まる。伸びは右向き、横座りは左向き。
enum CatJamArt {
    private struct Key: Hashable {
        let coat: CatJamCoat
        let pose: CatJamPose
    }

    private static let images: [Key: CGImage] = {
        var out: [Key: CGImage] = [:]
        for coat in CatJamCoat.allCases {
            for pose in CatJamPose.allCases {
                if let url = Bundle.module.url(forResource: "catjam_\(coat.fileKey)_\(pose.fileKey)", withExtension: "png",
                                               subdirectory: "Cats"),
                   let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                    out[Key(coat: coat, pose: pose)] = image
                }
            }
        }
        return out
    }()

    static func cgImage(_ coat: CatJamCoat, _ pose: CatJamPose = .sleep) -> CGImage? {
        images[Key(coat: coat, pose: pose)]
    }

    /// 絵（見つからなければ猫の形の記号。テストの束から読めないとき用）。
    @ViewBuilder
    static func image(_ coat: CatJamCoat, _ pose: CatJamPose) -> some View {
        if let image = cgImage(coat, pose) {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
        } else {
            Image(systemName: "cat.fill").resizable().scaledToFit().foregroundStyle(coat.doorColor)
        }
    }

    /// 首輪のチャームを付ける所（寝ている絵の幅・高さに対する割合。あごの下）。
    static let charmAnchor = CGPoint(x: 0.22, y: 0.74)
    /// 子ねこ（おすわり）の首輪の所。
    static let kittenCharmAnchor = CGPoint(x: 0.5, y: 0.6)

    /// チャームの直径（1 マスの大きさから）。小さい画面でも形が読めるよう 11pt を下限にする。
    static func charmDiameter(cell: CGFloat) -> CGFloat { max(11, cell * 0.34) }

    /// 首輪の目印を出し始める毛色の数。色だけで見分けにくいので、2 色の盤から出す（会長 2026-12-19）。
    static let charmCoatThreshold = 2
}

extension CatJamCoat {
    /// 絵のファイル名に使う名前。
    var fileKey: String {
        switch self {
        case .gray: "gray"
        case .kuro: "kuro"
        case .cream: "cream"
        case .choco: "choco"
        case .chatora: "chatora"
        case .blue: "blue"
        }
    }

    /// 読み上げ・説明に使う毛色の名前。
    var name: String {
        switch self {
        case .gray: tr("サバ白")
        case .kuro: tr("黒")
        case .cream: tr("レモン")
        case .choco: tr("ミント")
        case .chatora: tr("茶トラ")
        case .blue: tr("ブルー")
        }
    }

    /// のれんと座布団の色（毛の色の中ほど）。色合い（黄・橙・緑・青）と明るさ（黒・灰）をはっきり離す。
    /// `choco` は茶色 → 桜色 → 緑（ミント）にした（会長 2026-12-19: 桜色と茶トラの橙が見分けにくい）。
    /// case 名は盤のデータに合わせてそのまま。
    var doorColor: Color {
        switch self {
        case .gray: Color(hex: 0x8F8C8A)
        case .kuro: Color(hex: 0x2E2A30)
        case .cream: Color(hex: 0xF2C200)
        case .choco: Color(hex: 0x22A845)
        case .chatora: Color(hex: 0xE04E0A)
        case .blue: Color(hex: 0x2558E0)
        }
    }

    /// 首輪のチャームの札の色。
    var charmColor: Color {
        switch self {
        case .gray: Color(hex: 0xC8262C)
        case .kuro: Color(hex: 0xC99A08)
        case .cream: Color(hex: 0x8A4FD0)
        case .choco: Color(hex: 0xE45E9C)
        case .chatora: Color(hex: 0x2F6FD8)
        case .blue: Color(hex: 0xF29A1C)
        }
    }

    /// チャームの形（色を使わない目印。▲■★♥◆●）。
    var charmSymbol: String {
        switch self {
        case .gray: "triangle.fill"
        case .kuro: "square.fill"
        case .cream: "star.fill"
        case .choco: "heart.fill"
        case .chatora: "diamond.fill"
        case .blue: "circle.fill"
        }
    }
}

/// 首輪のチャーム（札の色の丸に、白い形）。
struct CatJamCharm: View {
    let coat: CatJamCoat
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(.white)
            Circle().fill(coat.charmColor).padding(diameter * 0.08)
            Image(systemName: coat.charmSymbol)
                .resizable().scaledToFit()
                .foregroundStyle(.white)
                .padding(diameter * 0.26)
        }
        .overlay(Circle().strokeBorder(Color(hex: 0x3A2E28).opacity(0.75), lineWidth: max(0.8, diameter * 0.07)))
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// 猫 1 匹。毛色の座布団に寝そべった絵（子ねこは 1 マスの座布団におすわり）を載せる。
/// 縦向きの猫は絵を 90° 回して頭を上にする。起きている猫はゆっくり寝息を立てる（Reduce Motion では止める）。
struct CatJamCatView: View {
    let coat: CatJamCoat
    let axis: CatJamAxis
    let length: Int
    let cell: CGFloat
    let showsCharm: Bool
    /// ぐっすり猫が起きるまでの手数（0 なら起きている）。
    let sleepingTurns: Int
    /// ヒントで光らせる。
    var glowing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isKitten: Bool { length == 1 }

    var body: some View {
        let long = cell * CGFloat(length)
        ZStack {
            // 横向きの形で組んでから回す。
            ZStack(alignment: .topLeading) {
                cushion
                breathingSprite
                    .padding(.horizontal, isKitten ? cell * 0.1 : cell * 0.1)
                    .padding(.vertical, isKitten ? cell * 0.08 : cell * 0.06)
                    .frame(width: long, height: cell)
                if showsCharm {
                    let anchor = isKitten ? CatJamArt.kittenCharmAnchor : CatJamArt.charmAnchor
                    CatJamCharm(coat: coat, diameter: CatJamArt.charmDiameter(cell: cell) * (isKitten ? 0.85 : 1))
                        .rotationEffect(.degrees(axis == .vertical && !isKitten ? -90 : 0))
                        .position(x: cell * 0.1 + (long - cell * 0.2) * anchor.x,
                                  y: cell * 0.06 + (cell - cell * 0.12) * anchor.y)
                }
            }
            .frame(width: long, height: cell)
            .rotationEffect(.degrees(axis == .vertical && !isKitten ? 90 : 0))
            if sleepingTurns > 0 {
                sleepBadge
            }
        }
        .frame(width: axis == .horizontal || isKitten ? long : cell, height: axis == .horizontal || isKitten ? cell : long)
        .saturation(sleepingTurns > 0 ? 0.55 : 1)
        .accessibilityHidden(true)
    }

    private var cushion: some View {
        let shape = RoundedRectangle(cornerRadius: cell * (isKitten ? 0.36 : 0.3), style: .continuous)
        return shape
            .fill(coat.doorColor.opacity(0.28))
            .background(shape.fill(Color(hex: 0xFFF6E6)))
            .overlay(shape.strokeBorder(glowing ? Color(hex: 0xFFC83A) : coat.doorColor,
                                        lineWidth: glowing ? max(3, cell * 0.1) : max(2, cell * 0.07)))
            .shadow(color: glowing ? Color(hex: 0xFFC83A).opacity(0.9) : .clear, radius: glowing ? cell * 0.18 : 0)
            .padding(cell * 0.05)
    }

    /// 寝息（起きている猫だけ。ぐっすり猫はもっとゆっくり深く）。時刻から計算するので描き直しで途切れない。
    private var breathingSprite: some View {
        TimelineView(AnimationTimelineSchedule(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let period = sleepingTurns > 0 ? 3.6 : 2.6
            // 猫ごとに位相をずらして、そろって膨らまないようにする。
            let phase = Double(coat.rawValue) * 0.7 + Double(length) * 0.3
            let breath = reduceMotion ? 1 : 1 + 0.03 * CGFloat(sin((t + phase) * 2 * .pi / period))
            CatJamArt.image(coat, isKitten ? .sitFront : .sleep)
                .scaleEffect(x: 1, y: breath, anchor: .bottom)
        }
    }

    /// ぐっすり寝ている印（zzz と、起きるまでの手数）。
    private var sleepBadge: some View {
        HStack(spacing: 1) {
            Image(systemName: "zzz")
                .font(.system(size: max(10, cell * 0.24), weight: .heavy)) // fixed-size: 猫のマスの寸法に比例させる札の文字（図形のジオメトリに従う）
            Text("\(sleepingTurns)")
                .font(.system(size: max(11, cell * 0.28), weight: .heavy, design: .rounded)) // fixed-size: 猫のマスの寸法に比例させる札の文字（図形のジオメトリに従う）
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, cell * 0.1).padding(.vertical, cell * 0.04)
        .background(Capsule().fill(Color(hex: 0x4A5A8C)))
        .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .padding(cell * 0.02)
    }
}

/// 動かない家具 1 マス（観葉植物・段ボール・本を場所で回す）。読み上げは盤の側で付ける。
struct CatJamFurnitureView: View {
    let cell: CGFloat
    let variant: Int

    var body: some View {
        let corner = cell * 0.18
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: corner * 0.7, style: .continuous)
                .fill(palette.inner)
                .padding(cell * 0.12)
            Image(systemName: symbol)
                .resizable().scaledToFit()
                .foregroundStyle(palette.symbol)
                .frame(width: cell * 0.44, height: cell * 0.44)
        }
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
            .strokeBorder(palette.bottom.opacity(0.9), lineWidth: max(1.5, cell * 0.04)))
        .padding(cell * 0.05)
        .frame(width: cell, height: cell)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        ["leaf.fill", "shippingbox.fill", "books.vertical.fill"][variant % 3]
    }

    private var palette: (top: Color, bottom: Color, inner: Color, symbol: Color) {
        switch variant % 3 {
        case 0: (Color(hex: 0x7FB3A3), Color(hex: 0x4E8775), Color(hex: 0x9CC8BA), .white.opacity(0.9))
        case 1: (Color(hex: 0xD9A866), Color(hex: 0xAF7D3E), Color(hex: 0xE6BE84), Color(hex: 0x7A5420))
        default: (Color(hex: 0xA97A52), Color(hex: 0x7A5233), Color(hex: 0xC4976C), .white.opacity(0.85))
        }
    }
}

/// 壁ののれん（毛色の布）。`along` は壁沿いの長さ、`depth` は壁の厚み。
/// のれんの切れ目は壁と直角に入れ、真ん中に肉球（2 色以上の盤では首輪と同じ形の目印）を出す。
/// 猫がくぐるたびに `flutter` が増え、布がふわっと外へふくらんで戻る（Reduce Motion では揺らさない）。
struct CatJamDoorView: View {
    let door: CatJamDoor
    let cell: CGFloat
    let depth: CGFloat
    let showsCharm: Bool
    let glowing: Bool
    var flutter = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let along = cell * CGFloat(door.width) - cell * 0.08
        let horizontal = door.side.isVertical
        ZStack {
            RoundedRectangle(cornerRadius: depth * 0.3, style: .continuous)
                .fill(LinearGradient(colors: [door.coat.doorColor.opacity(0.92), door.coat.doorColor],
                                     startPoint: .top, endPoint: .bottom))
            // のれんの切れ目（半マスごと）。
            ForEach(1..<(door.width * 2), id: \.self) { index in
                let at = along * CGFloat(index) / CGFloat(door.width * 2)
                Rectangle()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: horizontal ? 1.5 : depth, height: horizontal ? depth : 1.5)
                    .position(x: horizontal ? at : depth / 2, y: horizontal ? depth / 2 : at)
            }
            if showsCharm {
                CatJamCharm(coat: door.coat, diameter: max(11, min(depth * 0.9, cell * 0.34)))
            } else {
                Image(systemName: "pawprint.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: depth * 0.55, height: depth * 0.55)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: depth * 0.3, style: .continuous)
            .strokeBorder(glowing ? Color(hex: 0xFFC83A) : Color.black.opacity(0.35), lineWidth: glowing ? 3 : 1.5))
        .shadow(color: glowing ? Color(hex: 0xFFC83A).opacity(0.8) : .clear, radius: glowing ? 6 : 0)
        .frame(width: horizontal ? along : depth, height: horizontal ? depth : along)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? 0 : flutter) { content, bulge in
            // 壁と直角の向きにふくらむ（布が外へ押し出されて戻る）。
            content.scaleEffect(x: horizontal ? 1 : bulge, y: horizontal ? bulge : 1)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(1.45, duration: 0.18)
                SpringKeyframe(1, duration: 0.6, spring: .bouncy)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 部屋の床（畳の目）と、まわりの壁。色は部屋ごと。
struct CatJamRoomFloor: View {
    let room: CatJamRoom
    let columns: Int
    let rows: Int
    let cell: CGFloat
    let wall: CGFloat

    var body: some View {
        let floorWidth = cell * CGFloat(columns), floorHeight = cell * CGFloat(rows)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: wall * 0.8, style: .continuous)
                .fill(LinearGradient(colors: [room.wall.top, room.wall.bottom], startPoint: .top, endPoint: .bottom))
                .frame(width: floorWidth + wall * 2, height: floorHeight + wall * 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: cell * 0.12, style: .continuous)
                    .fill(LinearGradient(colors: [room.floor.top, room.floor.bottom], startPoint: .top, endPoint: .bottom))
                Path { path in
                    for index in 1..<max(columns, 1) {
                        let x = cell * CGFloat(index)
                        path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: floorHeight))
                    }
                    for index in 1..<max(rows, 1) {
                        let y = cell * CGFloat(index)
                        path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: floorWidth, y: y))
                    }
                }
                .stroke(room.floor.line.opacity(0.45), lineWidth: 1)
            }
            .frame(width: floorWidth, height: floorHeight)
            .offset(x: wall, y: wall)
        }
        .frame(width: floorWidth + wall * 2, height: floorHeight + wall * 2, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// 部屋のまわりのお庭（草の色・ところどころの草と花）。猫はここを歩いて去っていく。
struct CatJamGardenBackdrop: View {
    let room: CatJamRoom

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [room.garden.top, room.garden.bottom], startPoint: .top, endPoint: .bottom)
                ForEach(0..<14, id: \.self) { index in
                    let spot = Self.spot(index)
                    Image(systemName: index.isMultiple(of: 3) ? "camera.macro" : "leaf.fill")
                        .resizable().scaledToFit()
                        .foregroundStyle(index.isMultiple(of: 3) ? Color(hex: 0xF29BB0).opacity(0.75) : room.garden.accent.opacity(0.55))
                        .frame(width: 10, height: 10)
                        .rotationEffect(.degrees(index.isMultiple(of: 2) ? -18 : 14))
                        .position(x: size.width * spot.x, y: size.height * spot.y)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// 草・花を置く所（盤の外周寄りに散らす。決まった並びなので描き直しても動かない）。
    private static func spot(_ index: Int) -> CGPoint {
        let points: [CGPoint] = [
            CGPoint(x: 0.04, y: 0.1), CGPoint(x: 0.03, y: 0.45), CGPoint(x: 0.05, y: 0.8),
            CGPoint(x: 0.96, y: 0.18), CGPoint(x: 0.97, y: 0.55), CGPoint(x: 0.95, y: 0.92),
            CGPoint(x: 0.2, y: 0.03), CGPoint(x: 0.55, y: 0.02), CGPoint(x: 0.82, y: 0.04),
            CGPoint(x: 0.3, y: 0.97), CGPoint(x: 0.66, y: 0.98), CGPoint(x: 0.12, y: 0.96),
            CGPoint(x: 0.9, y: 0.75), CGPoint(x: 0.08, y: 0.28),
        ]
        return points[index % points.count]
    }
}

/// 猫が出ていったのれんの前に、ハートがふわっと浮いて消える。
struct CatJamCheer: View {
    let size: CGFloat
    @State private var risen = false

    var body: some View {
        Image(systemName: "heart.fill")
            .resizable().scaledToFit()
            .foregroundStyle(Color(hex: 0xF06A8A))
            .frame(width: size, height: size)
            .scaleEffect(risen ? 1.15 : 0.4)
            .offset(y: risen ? -size * 1.1 : 0)
            .opacity(risen ? 0 : 1)
            .onAppear {
                withGameAnimation(.easeOut(duration: 0.9)) { risen = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
