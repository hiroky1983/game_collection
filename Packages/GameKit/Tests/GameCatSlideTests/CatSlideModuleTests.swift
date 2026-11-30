import Testing
@testable import GameCatSlide

@Suite("CatSlideModule")
struct CatSlideModuleTests {
    @Test("登録口の ID")
    func moduleID() {
        #expect(!CatSlideModule().id.isEmpty)
    }
}
