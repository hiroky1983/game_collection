import Testing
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
