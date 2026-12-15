import CoreGraphics
import ImageIO
import SwiftUI
import Core

/// 寝そべった猫の絵。**猫は会長の猫（CoreCatArt）の色違いの絵だけを使い、コードで猫を描かない**（会長 2026-12）。
///
/// 絵は `Resources/Cats/catjam_<毛色>_sleep.png`。「ねこは液体」の試作（feat/catsort-v2 の
/// `Scripts/generate-catsort-coats.py`）が CoreCatArt の寝ている絵（出所と利用条件は CoreCatArt と同じ＝
/// docs/design/cat-puzzle-2250/README.md「猫の絵の出所」）から、灰色の毛だけを塗り替えて書き出したものの複製。
/// 白い毛・輪郭・赤い首輪・金の鈴は元のまま。絵は 192×101（約 1.9:1）で、2 マスの猫にほぼそのままの比率で収まる。
enum CatJamArt {
    private static let images: [CatJamCoat: CGImage] = {
        var out: [CatJamCoat: CGImage] = [:]
        for coat in CatJamCoat.allCases {
            if let url = Bundle.module.url(forResource: "catjam_\(coat.fileKey)_sleep", withExtension: "png",
                                           subdirectory: "Cats"),
               let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                out[coat] = image
            }
        }
        return out
    }()

    static func cgImage(_ coat: CatJamCoat) -> CGImage? { images[coat] }

    /// 首輪のチャームを付ける所（寝ている絵の幅・高さに対する割合。あごの下）。
    static let charmAnchor = CGPoint(x: 0.22, y: 0.74)

    /// チャームの直径（1 マスの大きさから）。小さい画面でも形が読めるよう 11pt を下限にする。
    static func charmDiameter(cell: CGFloat) -> CGFloat { max(11, cell * 0.34) }

    /// 首輪の目印を出し始める毛色の数（5 色目から）。
    static let charmCoatThreshold = 5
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
        case .cream: tr("クリーム")
        case .choco: tr("チョコ")
        case .chatora: tr("茶トラ")
        case .blue: tr("ブルー")
        }
    }

    /// ドア（のれん）と座布団の色（毛の色の中ほど）。
    var doorColor: Color {
        switch self {
        case .gray: Color(hex: 0x8F8C8A)
        case .kuro: Color(hex: 0x2E2A30)
        case .cream: Color(hex: 0xE6C185)
        case .choco: Color(hex: 0x744830)
        case .chatora: Color(hex: 0xE5832B)
        case .blue: Color(hex: 0x6C84AE)
        }
    }

    /// 首輪のチャームの札の色。
    var charmColor: Color {
        switch self {
        case .gray: Color(hex: 0xC8262C)
        case .kuro: Color(hex: 0xC99A08)
        case .cream: Color(hex: 0x2E9E4A)
        case .choco: Color(hex: 0x8A4FD0)
        case .chatora: Color(hex: 0x2F6FD8)
        case .blue: Color(hex: 0xE45E9C)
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

/// 猫 1 匹（2 マス）。毛色の座布団に寝そべった絵を載せる。縦向きは絵を 90° 回して頭を上にする。
struct CatJamCatView: View {
    let coat: CatJamCoat
    let axis: CatJamAxis
    let cell: CGFloat
    let showsCharm: Bool
    /// ぐっすり猫が起きるまでの手数（0 なら起きている）。
    let sleepingTurns: Int

    var body: some View {
        let long = cell * CGFloat(CatJamBoard.catLength)
        let charm = CatJamArt.charmDiameter(cell: cell)
        ZStack {
            // 横向きの形で組んでから回す。
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                    .fill(coat.doorColor.opacity(0.28))
                    .background(RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous).fill(Color(hex: 0xFFF6E6)))
                    .overlay(RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                        .strokeBorder(coat.doorColor, lineWidth: max(2, cell * 0.07)))
                    .padding(cell * 0.05)
                sprite
                    .padding(.horizontal, cell * 0.1)
                    .padding(.vertical, cell * 0.06)
                    .frame(width: long, height: cell)
                if showsCharm {
                    CatJamCharm(coat: coat, diameter: charm)
                        .rotationEffect(.degrees(axis == .vertical ? -90 : 0))
                        .position(x: cell * 0.1 + (long - cell * 0.2) * CatJamArt.charmAnchor.x,
                                  y: cell * 0.06 + (cell - cell * 0.12) * CatJamArt.charmAnchor.y)
                }
            }
            .frame(width: long, height: cell)
            .rotationEffect(.degrees(axis == .vertical ? 90 : 0))
            if sleepingTurns > 0 {
                sleepBadge
            }
        }
        .frame(width: axis == .horizontal ? long : cell, height: axis == .horizontal ? cell : long)
        .saturation(sleepingTurns > 0 ? 0.55 : 1)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var sprite: some View {
        if let image = CatJamArt.cgImage(coat) {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
        } else {
            Image(systemName: "cat.fill").resizable().scaledToFit().foregroundStyle(coat.doorColor)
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

/// 動かない家具 1 マス（観葉植物・段ボール・クッションを場所で回す）。読み上げは盤の側で付ける。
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

/// 壁の猫ドア（毛色ののれん）。`along` は壁沿いの長さ、`depth` は壁の厚み。
/// のれんの切れ目は壁と直角に入れ、真ん中に肉球（5 色以上の盤では首輪と同じ形の目印）を出す。
struct CatJamDoorView: View {
    let door: CatJamDoor
    let cell: CGFloat
    let depth: CGFloat
    let showsCharm: Bool
    let glowing: Bool

    var body: some View {
        let along = cell * CGFloat(door.width) - cell * 0.08
        let horizontal = door.side.isVertical
        ZStack {
            RoundedRectangle(cornerRadius: depth * 0.3, style: .continuous)
                .fill(door.coat.doorColor)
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
            .strokeBorder(glowing ? Color(hex: 0xFFE27A) : Color.black.opacity(0.35), lineWidth: glowing ? 3 : 1.5))
        .frame(width: horizontal ? along : depth, height: horizontal ? depth : along)
        .accessibilityHidden(true)
    }
}

/// 部屋の床（板の目）と、まわりの壁。
struct CatJamRoom: View {
    let columns: Int
    let rows: Int
    let cell: CGFloat
    let wall: CGFloat

    var body: some View {
        let floorWidth = cell * CGFloat(columns), floorHeight = cell * CGFloat(rows)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: wall * 0.8, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xC79A6B), Color(hex: 0xA97A4E)], startPoint: .top, endPoint: .bottom))
                .frame(width: floorWidth + wall * 2, height: floorHeight + wall * 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: cell * 0.12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xF3DDB8), Color(hex: 0xE6C796)], startPoint: .top, endPoint: .bottom))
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
                .stroke(Color(hex: 0xC9A26A).opacity(0.45), lineWidth: 1)
            }
            .frame(width: floorWidth, height: floorHeight)
            .offset(x: wall, y: wall)
        }
        .frame(width: floorWidth + wall * 2, height: floorHeight + wall * 2, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// 猫が出ていったドアの前に、ハートがふわっと浮いて消える。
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
