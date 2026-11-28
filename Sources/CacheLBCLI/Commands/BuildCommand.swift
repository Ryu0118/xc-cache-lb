import ArgumentParser
import CacheLBKit
import XcslotCLI

/// Runs xcodebuild with the cache that suits the build.
struct BuildCommand: CacheLBCommand {
    static let configuration = CommandConfiguration(
        commandName: "xcodebuild",
        abstract: "Run xcodebuild in a slot started from the saved cache that suits this build best",
        discussion: "Put `xc-cache-lb` in front of the xcodebuild command you already have.",
    )

    @OptionGroup var options: BuildOptions

    @Argument(help: "xcodebuild's arguments, unchanged")
    var arguments: [String] = []

    /// Runs xcodebuild and returns its exit status.
    func run(context: CacheLBContext, presenter _: OutputPresenter) async throws -> Int32 {
        try await CacheLBRunner(
            dependencies: context.dependencies, settings: context.settings(), space: context.space, cloner: context.cloner,
        ).run(options.request(arguments: arguments))
    }
}
