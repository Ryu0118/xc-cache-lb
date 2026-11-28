/// Every expected failure xcslot reports. The raw value is the code agents read in the JSON error.
package enum ErrorCode: String, CaseIterable, Sendable, Codable {
    case internalError = "internal_error"
    case usageError = "usage_error"
    case notARepository = "not_a_repository"
    case toolMissing = "tool_missing"
    case slotsBusy = "slots_busy"
    case slotNotFound = "slot_not_found"
    case confirmationRequired = "confirmation_required"
    case prepareFailed = "prepare_failed"
    case syncFailed = "sync_failed"
    case stateInvalid = "state_invalid"

    /// xcslot's own failures sit above 99 so they never collide with the wrapped command's exit code, which is
    /// passed through unchanged (xcodebuild uses 64 to 78).
    package var exitCode: Int32 {
        switch self {
        case .internalError: 100
        case .usageError: 101
        case .notARepository: 102
        case .toolMissing: 103
        case .slotsBusy: 110
        case .slotNotFound: 111
        case .confirmationRequired: 112
        case .prepareFailed: 113
        case .syncFailed: 114
        case .stateInvalid: 115
        }
    }

    /// Whether running the same command again later can succeed.
    package var isRetryable: Bool {
        switch self {
        case .slotsBusy, .syncFailed: true
        case .internalError, .usageError, .notARepository, .toolMissing, .slotNotFound,
             .confirmationRequired, .prepareFailed, .stateInvalid: false
        }
    }
}
