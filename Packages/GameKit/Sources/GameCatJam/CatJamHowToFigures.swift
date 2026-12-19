import Core
import SwiftUI

/// 図入りの遊び方のねこのおでかけの図。文言は `HowToPlayGuide.catJam.items`（Core）と同じ順。
/// 盤全体ではなく、説明に要るマスだけを抜き出した小さな帯で描く。猫とのれんの絵は本番の盤と同じものを使う。
@MainActor
enum CatJamHowToFigures {
    static let items: [@MainActor @Sendable () -> AnyView] = [
        { AnyView(SlideFigure()) },
        { AnyView(ExitFigure()) },
        { AnyView(TimeFigure()) },
        { AnyView(GimmickFigure()) },
    ]

    fileprivate static let cell: CGFloat = 26
    fileprivate static let wall: CGFloat = 10

    /// 床の帯（`columns` マス × `rows` マス）。
    fileprivate struct FloorStrip: View {
        let columns: Int
        var rows = 1
        var room: CatJamRoom = .livingRoom

        var body: some View {
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { _ in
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

    /// 右の壁と、そこに掛かったのれん（`width` マスぶん）。
    fileprivate struct RightWall: View {
        let rows: Int
        let door: CatJamDoor?

        var body: some View {
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(LinearGradient(colors: [CatJamRoom.livingRoom.wall.top, CatJamRoom.livingRoom.wall.bottom],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: wall, height: cell * CGFloat(rows))
                if let door {
                    CatJamDoorView(door: door, cell: cell, depth: wall * 0.9, showsCharm: false, glowing: false)
                        .frame(height: cell * CGFloat(door.width))
                        .offset(y: cell * CGFloat(door.offset))
                }
            }
            .frame(width: wall, height: cell * CGFloat(rows), alignment: .top)
        }
    }

    /// ねこは上下左右どの向きにも滑り、ぶつかるまで進める。押したぶんだけ止めてもいい。
    private struct SlideFigure: View {
        var body: some View {
            ZStack(alignment: .topLeading) {
                FloorStrip(columns: 5, rows: 2)
                RoundedRectangle(cornerRadius: Theme.cornerSmall / 3, style: .continuous)
                    .strokeBorder(Theme.teal, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: cell * 2, height: cell)
                    .offset(x: cell * 3)
                CatJamCatView(coat: .gray, axis: .horizontal, length: 2, cell: cell, showsCharm: false, sleepingTurns: 0)
                    .frame(width: cell * 2, height: cell)
                Arrow(systemName: "arrow.right")
                    .offset(x: cell * 2.2, y: cell * 0.2)
                Arrow(systemName: "arrow.down")
                    .offset(x: cell * 0.75, y: cell * 1.15)
            }
            .frame(width: cell * 5, height: cell * 2)
        }
    }

    /// 同じ毛色で、体の幅とのれんの幅がそろえば、のれんをくぐってお庭へ。
    private struct ExitFigure: View {
        var body: some View {
            HStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    FloorStrip(columns: 4, rows: 2)
                    CatJamCatView(coat: .kuro, axis: .horizontal, length: 2, cell: cell, showsCharm: false, sleepingTurns: 0)
                        .frame(width: cell * 2, height: cell)
                    Arrow(systemName: "arrow.right")
                        .offset(x: cell * 2.4, y: cell * 0.2)
                    CatJamCatView(coat: .cream, axis: .horizontal, length: 2, cell: cell, showsCharm: false, sleepingTurns: 0)
                        .frame(width: cell * 2, height: cell)
                        .offset(y: cell)
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .heavy)) // fixed-size: 図の中の印。文字ではないので拡大しない
                        .foregroundStyle(Color(hex: 0xD9822B))
                        .offset(x: cell * 2.5, y: cell * 1.25)
                }
                .frame(width: cell * 4, height: cell * 2)
                RightWall(rows: 2, door: CatJamDoor(.right, 0, width: 1, .kuro))
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 13, weight: .bold)) // fixed-size: 図の中の印。文字ではないので拡大しない
                    .foregroundStyle(Color(hex: 0x8FC46A))
                    .padding(.leading, 4)
            }
        }
    }

    /// 時計が 0 になる前に全部のねこを出す。
    private struct TimeFigure: View {
        var body: some View {
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 22, weight: .bold)) // fixed-size: 図の中の印。文字ではないので拡大しない
                    .foregroundStyle(Color(hex: 0x4A3424))
                Text(verbatim: "1:00")
                    .font(.system(size: 20, weight: .heavy, design: .rounded)) // fixed-size: 図の中の時計。文字の大きさは図に合わせる
                    .foregroundStyle(Color(hex: 0x4A3424))
                    .monospacedDigit()
            }
            .accessibilityHidden(true)
        }
    }

    /// 縁側のぐっすり猫（札の数だけ手が進むまで起きない）と、お座敷の 1 マスの子ねこ。
    private struct GimmickFigure: View {
        var body: some View {
            HStack(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    FloorStrip(columns: 2, room: .engawa)
                    CatJamCatView(coat: .choco, axis: .horizontal, length: 2, cell: cell, showsCharm: false, sleepingTurns: 2)
                        .frame(width: cell * 2, height: cell)
                }
                .frame(width: cell * 2, height: cell)
                ZStack(alignment: .topLeading) {
                    FloorStrip(columns: 1, room: .zashiki)
                    CatJamCatView(coat: .chatora, axis: .horizontal, length: 1, cell: cell, showsCharm: false, sleepingTurns: 0)
                        .frame(width: cell, height: cell)
                }
                .frame(width: cell, height: cell)
            }
        }
    }
}
