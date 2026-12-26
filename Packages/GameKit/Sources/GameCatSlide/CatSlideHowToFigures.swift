import Core
import SwiftUI

/// 図入りの遊び方のねこの通り道の図。文言は `HowToPlayGuide.catSlide.items`（Core）と同じ順。
/// 盤全体ではなく、説明に要るマスだけを抜き出した小さな帯で描く。家具と猫の絵は本番の盤と同じものを使う。
@MainActor
enum CatSlideHowToFigures {
    static let items: [@MainActor @Sendable () -> AnyView] = [
        { AnyView(SlideFigure()) },
        { AnyView(ExitFigure()) },
        { AnyView(StarsFigure()) },
        { AnyView(GimmickFigure()) },
    ]

    fileprivate static let cell: CGFloat = 26

    /// 床の帯（`columns` マス × 1 マス）。
    fileprivate struct FloorStrip: View {
        let columns: Int
        var room: CatSlideRoom = .livingRoom

        var body: some View {
            HStack(spacing: 0) {
                ForEach(0..<columns, id: \.self) { _ in
                    Rectangle()
                        .fill(room.floor.top)
                        .overlay(Rectangle().stroke(room.floor.line.opacity(0.5), lineWidth: 1))
                        .frame(width: cell, height: cell)
                }
            }
        }
    }

    /// 動く向きを示す矢印。
    fileprivate struct Arrow: View {
        let systemName: String

        var body: some View {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold)) // fixed-size: 図の中の小さな矢印。文字ではないので拡大しない
                .foregroundStyle(Theme.tealText)
        }
    }

    /// 家具は長い向きにだけ滑り、押したぶん進む。
    private struct SlideFigure: View {
        var body: some View {
            ZStack(alignment: .leading) {
                FloorStrip(columns: 5)
                RoundedRectangle(cornerRadius: CGFloat(4))
                    .strokeBorder(Theme.teal, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: cell * 2, height: cell)
                    .offset(x: cell * 3)
                CatSlideFurniture(kind: .sofa, axis: .horizontal, length: 2, cell: cell)
                    .frame(width: cell * 2, height: cell)
                Arrow(systemName: "arrow.right")
                    .offset(x: cell * 2.2)
            }
            .frame(width: cell * 5, height: cell)
        }
    }

    /// 道があいたら、ねこを右の窓へ。
    private struct ExitFigure: View {
        var body: some View {
            HStack(spacing: 2) {
                ZStack(alignment: .leading) {
                    FloorStrip(columns: 4)
                    CatSlideCatPiece(mood: .dozing, cell: cell, basking: false)
                        .frame(width: cell, height: cell)
                    Arrow(systemName: "arrow.right")
                        .offset(x: cell * 1.6)
                }
                .frame(width: cell * 4, height: cell)
                RoundedRectangle(cornerRadius: CGFloat(3))
                    .fill(CatSlideRoom.livingRoom.outside.sky)
                    .overlay(RoundedRectangle(cornerRadius: CGFloat(3)).stroke(Color(hex: 0x8A6A4A), lineWidth: 1.5))
                    .frame(width: cell * 0.4, height: cell * 1.2)
            }
        }
    }

    /// 最短で★3、少し多めで★2、解ければ★1。
    private struct StarsFigure: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                ForEach([3, 2, 1], id: \.self) { stars in
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: i < stars ? "star.fill" : "star")
                                .font(.system(size: 12, weight: .semibold)) // fixed-size: 図の中の小さな★
                                .foregroundStyle(i < stars ? Color(hex: 0xF2B230) : Theme.fillMuted.opacity(0.5))
                        }
                    }
                }
            }
        }
    }

    /// 動かない植木鉢と、矢印の向きにしか進まないおそうじロボ。
    private struct GimmickFigure: View {
        var body: some View {
            HStack(spacing: 10) {
                ZStack {
                    FloorStrip(columns: 1, room: .study)
                    CatSlideFurniture(kind: .plant, axis: .horizontal, length: 1, cell: cell)
                        .frame(width: cell, height: cell)
                }
                ZStack(alignment: .leading) {
                    FloorStrip(columns: 4, room: .veranda)
                    CatSlideFurniture(kind: .robot, axis: .horizontal, length: 2, cell: cell)
                        .frame(width: cell * 2, height: cell)
                    Arrow(systemName: "arrow.right")
                        .offset(x: cell * 2.2)
                }
                .frame(width: cell * 4, height: cell)
            }
        }
    }
}
