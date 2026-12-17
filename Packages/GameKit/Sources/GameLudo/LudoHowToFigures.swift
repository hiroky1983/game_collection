import Core
import SwiftUI

/// 図入りの遊び方のルドーの図。文言は `HowToPlayGuide.ludo.items`（Core）と同じ順。
/// 盤全体ではなく、説明に要るマスだけを抜き出した小さな帯で描く。色は本番の盤（`LudoBoardStyle`）に揃える。
@MainActor
enum LudoHowToFigures {
    static let items: [@MainActor @Sendable () -> AnyView] = [
        { AnyView(EnterFigure()) },
        { AnyView(MoveFigure()) },
        { AnyView(CaptureFigure()) },
        { AnyView(SafeFigure()) },
        { AnyView(GoalFigure()) },
    ]

    private static let cellSize: CGFloat = 24

    /// 帯の中の 1 マス。
    private struct Slot {
        var fill: UInt32 = 0xFFFFFF
        var pieces: [LudoSeat] = []
        var isStar = false
        var movable = false
        var isTarget = false
    }

    private struct CellView: View {
        let slot: Slot

        var body: some View {
            ZStack {
                Rectangle().fill(Color(hex: slot.fill))
                Rectangle().stroke(Color(hex: LudoBoardStyle.line), lineWidth: 1)
                if slot.isStar {
                    LudoStarShape()
                        .fill(Color(hex: slot.fill == 0xFFFFFF ? LudoBoardStyle.star : 0xFFFFFF))
                        .padding(4)
                }
                if slot.isTarget {
                    Rectangle().fill(Theme.teal.opacity(0.35))
                }
                ForEach(Array(slot.pieces.enumerated()), id: \.offset) { i, seat in
                    LudoPieceView(seat: seat, diameter: slot.pieces.count > 1 ? 13 : 19,
                                  isMovable: slot.movable, isLastMoved: false)
                        .offset(x: slot.pieces.count > 1 ? (i == 0 ? -5 : 5) : 0,
                                y: slot.pieces.count > 1 ? (i == 0 ? -4 : 4) : 0)
                }
            }
            .frame(width: LudoHowToFigures.cellSize, height: LudoHowToFigures.cellSize)
        }
    }

    private struct Strip: View {
        let slots: [Slot]

        var body: some View {
            HStack(spacing: 0) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in CellView(slot: slot) }
            }
        }
    }

    /// 陣地（色の区画に白い庭）。
    private struct MiniYard: View {
        let pieces: Int

        var body: some View {
            ZStack {
                Rectangle().fill(Color(hex: LudoBoardStyle.red))
                RoundedRectangle(cornerRadius: Theme.cornerSmall / 2, style: .continuous)
                    .fill(Color.white)
                    .padding(5)
                VStack(spacing: 4) {
                    HStack(spacing: 4) { spot(0); spot(1) }
                    HStack(spacing: 4) { spot(2); spot(3) }
                }
            }
            .frame(width: 52, height: 52)
        }

        @ViewBuilder private func spot(_ i: Int) -> some View {
            if i < pieces {
                LudoPieceView(seat: .red, diameter: 15, isMovable: i == 0, isLastMoved: false)
            } else {
                Circle().fill(Color(hex: LudoBoardStyle.red).opacity(0.22)).frame(width: 15, height: 15)
            }
        }
    }

    private static var red: UInt32 { LudoBoardStyle.red }

    /// 6 で陣地からスタートマスへ。
    private struct EnterFigure: View {
        var body: some View {
            RuleFrames(count: 2, spacing: 10) { index in
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        MiniYard(pieces: index == 0 ? 4 : 3)
                        Strip(slots: [
                            Slot(fill: LudoHowToFigures.red, pieces: index == 0 ? [] : [.red], isStar: index == 0),
                            Slot(), Slot(),
                        ])
                    }
                    if index == 0 {
                        HStack(spacing: 4) {
                            LudoDieFace(value: 6).frame(width: 18, height: 18)
                            RuleFigureLabel(tr("6 が出た"), color: Theme.coralText)
                        }
                    } else {
                        RuleFigureLabel(tr("スタートマスへ"))
                    }
                }
            }
        }
    }

    /// 出た目のぶん進む（3）。
    private struct MoveFigure: View {
        var body: some View {
            RuleFrames(count: 2, spacing: 10) { index in
                VStack(spacing: 4) {
                    Strip(slots: [
                        Slot(pieces: index == 0 ? [.red] : [], movable: index == 0),
                        Slot(), Slot(),
                        Slot(pieces: index == 1 ? [.red] : [], isTarget: index == 0),
                    ])
                    if index == 0 {
                        HStack(spacing: 4) {
                            LudoDieFace(value: 3).frame(width: 18, height: 18)
                            RuleFigureLabel(tr("光った駒をタップ"), color: Theme.coralText)
                        }
                    } else {
                        RuleFigureLabel(tr("3 マス進む"))
                    }
                }
            }
        }
    }

    /// 相手の駒にちょうど止まると陣地へ戻す。
    private struct CaptureFigure: View {
        var body: some View {
            RuleFrames(count: 2, spacing: 10) { index in
                VStack(spacing: 4) {
                    Strip(slots: [
                        Slot(pieces: index == 0 ? [.red] : [], movable: index == 0),
                        Slot(),
                        Slot(pieces: index == 0 ? [.blue] : [.red]),
                    ])
                    RuleFigureLabel(index == 0 ? tr("2 が出たら…") : tr("青は陣地へ戻る"),
                                    color: index == 0 ? Theme.inkSubText : Theme.coralText)
                }
            }
        }
    }

    /// スタートマスと★は取られない。
    private struct SafeFigure: View {
        var body: some View {
            HStack(spacing: 18) {
                VStack(spacing: 4) {
                    Strip(slots: [Slot(pieces: [.red, .green], isStar: true)])
                    RuleFigureLabel(tr("★のマス"))
                }
                VStack(spacing: 4) {
                    Strip(slots: [Slot(fill: LudoBoardStyle.blue, pieces: [.blue, .red], isStar: true)])
                    RuleFigureLabel(tr("スタートマス"))
                }
                RuleVerdictMark(true)
            }
        }
    }

    /// 自分の色の直線からゴールへ。ちょうどの目で入る。
    private struct GoalFigure: View {
        var body: some View {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Strip(slots: [
                        Slot(fill: LudoHowToFigures.red), Slot(fill: LudoHowToFigures.red),
                        Slot(fill: LudoHowToFigures.red, pieces: [.red], movable: true),
                        Slot(fill: LudoHowToFigures.red), Slot(fill: LudoHowToFigures.red),
                    ])
                    LudoGoalTriangle()
                        .fill(Color(hex: LudoBoardStyle.red))
                        .frame(width: 22, height: LudoHowToFigures.cellSize + 8)
                        .overlay(Theme.teal.opacity(0.35).clipShape(LudoGoalTriangle()))
                }
                HStack(spacing: 4) {
                    LudoDieFace(value: 3).frame(width: 18, height: 18)
                    RuleFigureLabel(tr("ちょうど 3 でゴール"), color: Theme.coralText)
                }
            }
        }
    }
}

/// 図の★。
struct LudoStarShape: Shape {
    func path(in rect: CGRect) -> Path { LudoBoardCanvas.starPath(in: rect) }
}

/// 図のゴール（右向きの三角）。
struct LudoGoalTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
