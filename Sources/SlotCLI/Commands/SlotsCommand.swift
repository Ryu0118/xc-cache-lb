import ArgumentParser

/// The slots of the repository you are in.
struct SlotsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "slots",
        abstract: "The warm build slots of the repository you are in",
        subcommands: [SlotsListCommand.self, SlotsRemoveCommand.self, SlotsPruneCommand.self],
    )
}
