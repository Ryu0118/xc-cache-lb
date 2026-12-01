import Subprocess

/// How a finished child maps to the exit status xcslot hands back.
enum ExitStatus {
    /// The exit code, or 128 + n when signal n ended the process, like a shell reports it.
    static func code(of status: TerminationStatus) -> Int32 {
        switch status {
        case let .exited(code): code
        case let .signaled(signal): 128 + signal
        }
    }
}
