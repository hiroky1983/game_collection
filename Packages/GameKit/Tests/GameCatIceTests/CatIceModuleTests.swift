import Testing
@testable import GameCatIce

@Suite("CatIceModule")
struct CatIceModuleTests {
    @Test("登録口の ID")
    func moduleID() {
        #expect(!CatIceModule().id.isEmpty)
    }
}
