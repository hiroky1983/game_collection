import SwiftUI
import Core

/// 部屋（20 面ごとに替わる）。部屋ごとに床と壁の色・窓の外の景色と、その部屋から増える仕掛けが決まる。
enum CatSlideRoom: Int, CaseIterable, Sendable {
    /// 1〜20 面。家具だけ。
    case livingRoom
    /// 21〜40 面。植木鉢（動かない 1 マス）が増える。
    case study
    /// 41〜60 面。おそうじロボ（右か下にしか進まない）が増える。
    case veranda

    /// 1 部屋の面数。
    static let stagesPerRoom = 20

    init(stage: Int) {
        let index = max(0, (stage - 1) / Self.stagesPerRoom)
        self = Self(rawValue: min(index, Self.allCases.count - 1)) ?? .livingRoom
    }

    /// 部屋の最初の面（仕掛けの紹介を出す面）。
    var firstStage: Int { rawValue * Self.stagesPerRoom + 1 }

    var name: String {
        switch self {
        case .livingRoom: tr("居間")
        case .study: tr("書斎")
        case .veranda: tr("縁側")
        }
    }

    /// 部屋に入ったときの仕掛けの紹介。いまは家具の動かし方。
    var intro: (title: String, line: String) {
        switch self {
        case .livingRoom:
            (tr("家具は向きに沿ってだけ動く"), tr("家具をドラッグして、ねこの前をあけよう。何マス動かしても 1 手"))
        case .study:
            (tr("新しい仕掛け: 植木鉢"), tr("植木鉢は重くて動かせない。よけて道を作ろう"))
        case .veranda:
            (tr("新しい仕掛け: おそうじロボ"), tr("おそうじロボは矢印の向きにしか進まない。戻せないので、動かす前によく見よう"))
        }
    }

    /// 床（上・下）と、板の目の線の色。
    var floor: (top: Color, bottom: Color, line: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xF3DDB8), Color(hex: 0xE6C796), Color(hex: 0xC9A26A))
        case .study: (Color(hex: 0xD9C4A8), Color(hex: 0xC4A985), Color(hex: 0x9E8160))
        case .veranda: (Color(hex: 0xE8D2A6), Color(hex: 0xD6B97F), Color(hex: 0xB08D52))
        }
    }

    /// 盤のまわり（壁）の色。
    var wall: (top: Color, bottom: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xFFF6E6), Color(hex: 0xF5E2C4))
        case .study: (Color(hex: 0xEDE7F2), Color(hex: 0xD9CFE3))
        case .veranda: (Color(hex: 0xEAF4E4), Color(hex: 0xD3E6C8))
        }
    }

    /// 窓の外（空・地面）の色。猫が歩き去る外の景色もこの色で描く。
    var outside: (sky: Color, horizon: Color, ground: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xA8DBFF), Color(hex: 0xFFF3C2), Color(hex: 0x9CCB7A))
        case .study: (Color(hex: 0xFFC9A0), Color(hex: 0xFFE7B8), Color(hex: 0x8FB873))
        case .veranda: (Color(hex: 0x8FD0F5), Color(hex: 0xE3F6FF), Color(hex: 0x7DBB64))
        }
    }
}
