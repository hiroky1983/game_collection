import Testing
import CoreGraphics
@testable import GameCatSort

@Suite("器の中の猫の絵（会長の猫の色違い）と注ぐ演出")
struct CatSortArtTests {
    @Test("全部の毛色・ポーズの絵が同梱されていて読める")
    func everyCoatAndPoseLoads() {
        for coat in CatCoat.allCases {
            for pose in CatSortCatArt.Pose.allCases {
                #expect(CatSortCatArt.cgImage(coat, pose) != nil, "\(CatSortCatArt.fileName(coat, pose))")
            }
        }
    }

    @Test("毛色ごとに首輪のチャームの形が違う（色以外でも見分けられる）")
    func charmsAreDistinct() {
        let shapes = CatCoat.allCases.map { "\($0.charm)" }
        #expect(Set(shapes).count == CatCoat.allCases.count)
        let names = CatCoat.allCases.map(\.name)
        #expect(Set(names).count == CatCoat.allCases.count)
    }

    @Test("まとめて注ぐ猫は一番上から順に、少しずつ遅れて流れ込み、全部収まる")
    func pourPhasesAreStaggered() {
        #expect(CatSortMotion.phase(index: 0, elapsed: 0) == .rise(0))
        // 1 匹目が器の外を伸びている間、2 匹目はまだ待っているか上がり始めたところ。
        let midFirst = CatSortMotion.catTravel * 0.45
        if case .arc = CatSortMotion.phase(index: 0, elapsed: midFirst) {} else { Issue.record("1 匹目が弧の上にいない") }
        #expect(CatSortMotion.phase(index: 3, elapsed: midFirst) == .waiting)
        // 全部の時間がたてば、何匹でも収まっている。
        let total = CatSortMotion.totalDuration(count: 4)
        for index in 0..<4 {
            #expect(CatSortMotion.phase(index: index, elapsed: total + 0.01) == .settled)
        }
        #expect(CatSortMotion.totalDuration(count: 3) > CatSortMotion.totalDuration(count: 1))
    }
}

@Suite("実機サイズで猫が入るか（並べ方）")
struct CatSortLayoutFitTests {
    /// シミュレータで測った盤の大きさ（pt）。iPhone SE（第 3 世代）と iPhone 17 Pro。
    static let seBoard = CGSize(width: 343, height: 281.5)
    static let proBoard = CGSize(width: 370, height: 381.7)

    @Test("全 20 面で、iPhone SE でも猫 1 匹の幅が 40pt 以上、17 Pro では 40pt 以上", arguments: [seBoard, proBoard])
    func everyStageFits(board size: CGSize) {
        for stage in 1...CatSortGenerator.stageCount {
            let board = CatSortGenerator.puzzle(rule: .liquid, stage: stage).board
            let layout = CatSortLayout(size: size, capacities: board.capacities)
            #expect(layout.catWidth >= 40, "\(stage): 猫の幅 \(layout.catWidth)pt")
            #expect(layout.rows <= 2 && layout.perRow <= CatSortLayout.maxPerRow, "\(stage)")
        }
    }

    @Test("小さい器ほど猫を縦につぶし（下限 0.6）、器の背の高さは大きさの順に並ぶ")
    func squashOrdersHeights() {
        let depths = (2...6).map { CatSortLayout.depth(capacity: $0) }
        #expect(depths == depths.sorted())
        #expect(Set(depths).count == depths.count)
        for capacity in 1...8 { #expect(CatSortLayout.squash(capacity: capacity) >= 0.6) }
    }

    @Test("首輪の目印は 5 色以上の盤だけに出し、直径は 11pt 以上")
    func charmsFromFifthCoat() {
        let four = CatSortFrame(board: CatSortBoard(coats: [[.gray, .kuro], [.cream, .choco]], capacity: 4))
        let five = CatSortFrame(board: CatSortBoard(coats: [[.gray, .kuro], [.cream, .choco], [.chatora]], capacity: 4))
        #expect(!four.showsCharms)
        #expect(five.showsCharms)
        #expect(CatSortCatArt.charmDiameter(unit: 10) >= 11)
    }
}
