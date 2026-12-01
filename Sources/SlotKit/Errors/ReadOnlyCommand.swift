/// The only commands a `next` hint may name: they read, and decide nothing for the person.
package enum ReadOnlyCommand: String, CaseIterable, Sendable {
    case status
    case slotsList = "slots list"
    case doctor
    case commands
}
