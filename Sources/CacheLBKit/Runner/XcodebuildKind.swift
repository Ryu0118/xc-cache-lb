/// What xc-cache-lb needs to know about an xcodebuild command line beyond the build key.
enum XcodebuildKind {
    /// Invocations that touch no project: they run where they are, without a slot.
    private static let noProject: Set = [
        "-help", "-usage", "-version", "-showsdks", "-license", "-runFirstLaunch", "-checkFirstLaunchStatus",
        "-downloadPlatform", "-downloadAllPlatforms", "-importPlatform", "-downloadComponent", "-importComponent",
        "-create-xcframework", "-exportArchive", "-exportNotarizedApp",
    ]

    /// Whether the arguments need no project, so the command runs in place.
    static func needsNoProject(_ arguments: [String]) -> Bool {
        arguments.contains { noProject.contains($0) }
    }
}
