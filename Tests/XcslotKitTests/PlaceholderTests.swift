import Testing

@Suite("placeholder")
struct PlaceholderTests {
    @Test("builds")
    func builds() {
        #expect(Bool(true))
    }
}
