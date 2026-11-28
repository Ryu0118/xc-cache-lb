@testable import XcslotKit
import Testing

@Suite("Exit statuses: error codes stay clear of the wrapped command's range")
struct ErrorCodeTests {
    @Test("every code has its own exit status between 100 and 125")
    func exitCodesAreUniqueAndOutsideXcodebuildRange() {
        let codes = ErrorCode.allCases.map(\.exitCode)
        #expect(Set(codes).count == ErrorCode.allCases.count)
        #expect(codes.allSatisfy { (100 ..< 126).contains($0) })
    }

    @Test("only slots_busy and sync_failed are worth retrying", arguments: ErrorCode.allCases)
    func retryability(code: ErrorCode) {
        #expect(code.isRetryable == [ErrorCode.slotsBusy, .syncFailed].contains(code))
    }
}
