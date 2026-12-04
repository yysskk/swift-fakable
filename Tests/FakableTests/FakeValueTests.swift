import Fakable
import Testing

@Suite("FakeValue Tests")
struct FakeValueTests {
    @Test("@FakeValue sets the default fake() uses")
    func testFakeValueDefaults() {
        let account = TestAccount.fake()

        #expect(account.email == "user@example.com")
        #expect(account.status == .inactive)
        #expect(account.page == 3)
    }

    @Test("An explicit argument still overrides @FakeValue")
    func testExplicitArgument() {
        let account = TestAccount.fake(email: "a@b.c", status: .active, page: 1)

        #expect(account.email == "a@b.c")
        #expect(account.status == .active)
        #expect(account.page == 1)
    }

    @Test("@FakeValue(of:) defaults a protocol-typed property to that type's fake()")
    func testFakeValueOfType() {
        let canvas = TestCanvas.fake()

        #expect(canvas.shape as? TestDisc == TestDisc.fake())
        #expect(canvas.shape as? TestDisc == TestDisc(radius: 1.0))
        #expect(canvas.background as? TestTile == TestTile.fake())
        #expect(canvas.origin == TestCoordinate.fake())
    }

    @Test("An explicit argument still overrides @FakeValue(of:)")
    func testExplicitArgumentOverridesFakeValueOfType() {
        let canvas = TestCanvas.fake(shape: TestTile(side: 2))

        #expect(canvas.shape as? TestTile == TestTile(side: 2))
    }
}
