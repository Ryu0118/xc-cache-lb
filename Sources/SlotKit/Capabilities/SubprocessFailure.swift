import Subprocess

/// Maps swift-subprocess's failures to xcslot's.
enum SubprocessFailure {
    /// A program that cannot be started is `tool_missing`; its reason says why. Any other failure is a bug.
    static func make(_ program: String, _ error: SubprocessError) -> XcslotError {
        let startFailures: [SubprocessError.Code] = [.executableNotFound, .spawnFailed, .failedToChangeWorkingDirectory]
        guard startFailures.contains(error.code) else {
            return XcslotError(.internalError, "\(program): \(error.description)")
        }
        return XcslotError(
            .toolMissing,
            "Could not run \(program): \(error.description)",
            hint: "Check that \(program) is installed and on PATH",
        )
    }
}
