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
        case .gray: tr("赤")
        case .kuro: tr("紫")
        case .cream: tr("黄色")
        case .choco: tr("緑")
        case .chatora: tr("オレンジ")
        case .blue: tr("青")
        }
    }

    /// のれんと座布団の色（毛の色の中ほど）。色合い（黄・橙・緑・青）と明るさ（黒・灰）をはっきり離す。
    /// `choco` は茶色 → 桜色 → 緑（ミント）にした（会長 2026-12-19: 桜色と茶トラの橙が見分けにくい）。
    /// サバ白は暗めの壁に沈まないよう明るい灰にした（会長 2026-12-20: 色合いが見にくい）。
    /// 2026-12-26 会長「ペンキに落ちた猫たちの汚れを落とす」コンセプトへ変更: くすんだ色をやめ、ペンキの 6 色
    /// （赤・紫・黄・緑・オレンジ・青。蛍光までは行かない明るい色）にした。猫の絵の毛色
    /// （`Scripts/generate-catjam-coats.py` の COATS の中ほど）と同じ値。
    /// case 名は盤のデータに合わせてそのまま。
    var doorColor: Color {
        switch self {
        case .gray: Color(hex: 0xE8413C)
        case .kuro: Color(hex: 0x9B5BD9)
        case .cream: Color(hex: 0xFFC928)
        case .choco: Color(hex: 0x3CC060)
        case .chatora: Color(hex: 0xFF8A1F)
        case .blue: Color(hex: 0x3B7BF0)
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
            // 座布団の色をはっきり出す（会長 2026-12-20: 色合いが見にくい。前は 0.28 で白っぽかった）。
            .fill(coat.doorColor.opacity(0.5))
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

/// 動かない障害物 1 マス。壁と同じ暗い色・同じ木目で床にはめ込み、猫（明るい色の座布団）と見た目を分ける
/// （会長 2026-12-21: 障害物オブジェクトも動かせそうに見える）。前は色付きの角丸タイルに絵を載せていて、猫と同じ
/// 「動かせる駒」に見えた。いまは隙間なくマスを埋めるので、並んだ障害物は 1 つの壁のかたまりに見える。
/// 読み上げは盤の側で付ける。
struct CatJamFurnitureView: View {
    let room: CatJamRoom
    let cell: CGFloat

    var body: some View {
        let line = max(1, cell * 0.035)
        ZStack {
            Rectangle()
                .fill(LinearGradient(colors: [room.wall.top, room.wall.bottom], startPoint: .top, endPoint: .bottom))
            // 板張りの目（横 3 段・段ごとに継ぎ目をずらす）。動かない壁の一部だと分かる模様にする。
            Path { path in
                for row in 1..<3 {
                    let y = cell * CGFloat(row) / 3
                    path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: cell, y: y))
                }
                for row in 0..<3 {
                    let x = cell * (row % 2 == 0 ? 0.35 : 0.7)
                    path.move(to: CGPoint(x: x, y: cell * CGFloat(row) / 3))
                    path.addLine(to: CGPoint(x: x, y: cell * CGFloat(row + 1) / 3))
                }
            }
            .stroke(Color.black.opacity(0.22), lineWidth: line)
            // 床より一段高い角（上と左に明るい縁）。
            Rectangle()
                .strokeBorder(Color.white.opacity(0.16), lineWidth: line)
        }
        .frame(width: cell, height: cell)
        .accessibilityHidden(true)
    }
}

/// 壁の洗い場（ペンキの色の水場）。`along` は壁沿いの長さ、`depth` は厚み（壁の厚みより少し床へはみ出させ、
/// 床の上でも色が見えるようにする）。白い縁は付けない（会長 2026-12-21: 白枠でぱっと見わからん）。
/// 2026-12-26 会長「ペンキに落ちた猫たちの汚れを落とす」コンセプトへ変更: のれんの切れ目をやめ、白い泡を並べた
/// 洗い場にした。真ん中に水しずく（2 色以上の盤では首輪と同じ形の目印）を出す。
/// 猫が入るたびに `flutter` が増え、水がふわっと外へふくらんで戻る（Reduce Motion では揺らさない）。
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
        let corner = min(depth * 0.3, cell * 0.14)
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [door.coat.doorColor.opacity(0.92), door.coat.doorColor],
                                     startPoint: .top, endPoint: .bottom))
                .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.white))
            // 洗い場の泡（半マスごとに 1 つ。大きさを少しずつ変えて、石けんの泡に見せる）。
            ForEach(0..<(door.width * 2), id: \.self) { index in
                let at = along * (CGFloat(index) + 0.5) / CGFloat(door.width * 2)
                let bubble = depth * (index.isMultiple(of: 2) ? 0.34 : 0.24)
                Circle()
                    .fill(Color.white.opacity(0.55))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                    .frame(width: bubble, height: bubble)
                    .position(x: horizontal ? at : depth * (index.isMultiple(of: 2) ? 0.32 : 0.7),
                              y: horizontal ? depth * (index.isMultiple(of: 2) ? 0.32 : 0.7) : at)
            }
            if showsCharm {
                CatJamCharm(coat: door.coat, diameter: max(11, min(depth * 0.8, cell * 0.34)))
            } else {
                Image(systemName: "drop.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: depth * 0.5, height: depth * 0.5)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
            .strokeBorder(glowing ? Color(hex: 0xFFC83A) : Color.black.opacity(0.25), lineWidth: glowing ? 3 : 1.5))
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

/// 猫が出ていった洗い場の前に、泡がふわっと浮いて消える（2026-12-26 のペンキのコンセプトでハートから泡にした）。
struct CatJamCheer: View {
    let size: CGFloat
    @State private var risen = false

    var body: some View {
        Image(systemName: "bubbles.and.sparkles.fill")
            .resizable().scaledToFit()
            .foregroundStyle(Color(hex: 0x5BB8F0))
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
