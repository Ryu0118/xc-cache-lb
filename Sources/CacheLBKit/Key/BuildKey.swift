/// What a build produces, as far as reusing another build's products is concerned. A candidate that has not built
/// this key cannot serve the build, however few files differ: Xcode would plan different tasks for it.
package struct BuildKey: Codable, Hashable, Sendable, CustomStringConvertible {
    /// The folder xcodebuild runs in, relative to the worktree (it picks the project from there when none is named).
    package var directory: String
    /// `-project` or `-workspace`, relative to the worktree, with its kind.
    package var container: String?
    /// `-scheme` (or `-target`).
    package var scheme: String?
    /// `-configuration`; omitted is its own value, because the project's default is not necessarily `Debug`.
    package var configuration: String?
    /// `-sdk`.
    package var sdk: String?
    /// `-destination`, its `key=value` pairs sorted.
    package var destination: String?
    /// `-arch`.
    package var arch: String?
    /// `KEY=VALUE` build setting overrides, sorted.
    package var settings: [String]
    /// Other options that change what is built (`-xcconfig`, `-toolchain`, `-enableCodeCoverage YES`, …), sorted.
    package var options: [String]
    /// The Xcode build number and the environment that picks the toolchain.
    package var toolchain: String

    package init(
        directory: String = "",
        container: String? = nil,
        scheme: String? = nil,
        configuration: String? = nil,
        sdk: String? = nil,
        destination: String? = nil,
        arch: String? = nil,
        settings: [String] = [],
        options: [String] = [],
        toolchain: String = "",
    ) {
        self.directory = directory
        self.container = container
        self.scheme = scheme
        self.configuration = configuration
        self.sdk = sdk
        self.destination = destination
        self.arch = arch
        self.settings = settings
        self.options = options
        self.toolchain = toolchain
    }

    /// A one-line summary for reports.
    package var description: String {
        let parts = [container, scheme.map { "scheme \($0)" }, configuration, sdk, destination, arch]
        return parts.compactMap(\.self).joined(separator: " · ") + (toolchain.isEmpty ? "" : " · \(toolchain)")
    }
}
