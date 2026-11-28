import ArgumentParser
import CacheLBKit
import XcslotCLI

/// Shows how a build would pick its cache.
struct PlanCommand: CacheLBCommand {
    static let configuration = CommandConfiguration(
        commandName: "plan",
        abstract: "Show how this xcodebuild command would pick its cache, without taking a slot or changing anything",
        discussion: "Give the same arguments as for `xc-cache-lb xcodebuild`.",
    )

    @OptionGroup var options: BuildOptions

    @Argument(help: "xcodebuild's arguments, unchanged")
    var arguments: [String] = []

    /// Prints every way the build could start, best first.
    func run(context: CacheLBContext, presenter: OutputPresenter) async throws -> Int32 {
        let report = try await CachePlanRunner(
            dependencies: context.dependencies, settings: context.settings(), cloner: context.cloner,
        ).run(options.request(arguments: arguments))
        try presenter.success(CommandOutput(data: report)) { PlanRendering.render($0.data) }
        return 0
    }
}
