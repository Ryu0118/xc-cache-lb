/// What xcslot knows about xcodebuild's command line: which options name which kind of path. This is the only place
/// that models the wrapped command, and it rewrites path arguments and nothing else.
enum XcodebuildOptions {
    /// Options whose value names a file in the source tree; it is read from the slot's copy.
    static let treeInputs: Set = ["-project", "-workspace", "-xcconfig", "-exportOptionsPlist"]

    /// Options whose value names a place outside the source tree; it stays where the caller meant it.
    static let outsidePaths: Set = [
        "-resultBundlePath", "-resultStreamPath", "-archivePath", "-exportPath", "-xctestrun",
        "-testProductsPath", "-localizationPath", "-codesizeProfileOutputDir", "-importPath",
        "-authenticationKeyPath",
    ]

    /// Build settings that name where products go: built in the slot to stay warm, then cloned to where asked.
    static let productSettings: Set = ["SYMROOT", "DSTROOT", "BUILD_DIR", "BUILD_ROOT", "CONFIGURATION_BUILD_DIR"]

    /// Invocations that touch no project: they run where they are, without a slot.
    static let noProject: Set = [
        "-help", "-usage", "-version", "-showsdks", "-license", "-runFirstLaunch", "-checkFirstLaunchStatus",
        "-downloadPlatform", "-downloadAllPlatforms", "-importPlatform", "-downloadComponent", "-importComponent",
        "-create-xcframework", "-exportArchive", "-exportNotarizedApp",
    ]

    /// Whether the arguments need no project, so the command runs in place.
    static func needsNoProject(_ arguments: [String]) -> Bool {
        arguments.contains { noProject.contains($0) }
    }
}
