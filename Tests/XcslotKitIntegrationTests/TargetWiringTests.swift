import Testing
import XcslotTestSupport

@Suite("Target wiring: the test target links and runs")
struct TargetWiringTests {
    @Test("the test target is built and executed by swift test")
    func linksTarget() {
        #expect(Bool(true))
    }
}
