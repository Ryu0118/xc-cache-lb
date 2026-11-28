import XcslotKit

/// Names the toolchain a build would use: Xcode's build number and the variables that choose another one. Two builds
/// under different toolchains share nothing, so this is part of the build key.
package struct ToolchainProbe: Sendable {
    private let tools: any ToolRunning
    private let variables: [String: String]

    package init(tools: some ToolRunning, variables: [String: String]) {
        self.tools = tools
        self.variables = variables
    }

    /// `Xcode 27.2 27B52` plus `DEVELOPER_DIR` and `TOOLCHAINS` when set.
    package func fingerprint(in directory: String) async throws -> String {
        let result = try await tools.run(["xcodebuild", "-version"], in: directory)
        guard result.code == 0 else {
            throw XcslotError(.toolMissing, "xcodebuild -version failed: \(result.standardError)", hint: "Install Xcode and run xcode-select")
        }
        let version = result.standardOutput.split(separator: "\n").map { $0.replacingOccurrences(of: "Build version ", with: "") }.joined(separator: " ")
        let selected = ["DEVELOPER_DIR", "TOOLCHAINS"].compactMap { name in variables[name].map { "\(name)=\($0)" } }
        return ([version] + selected).joined(separator: " ")
    }
}
