import SlotKit

/// A build as its arguments describe it.
package struct ParsedBuild: Equatable, Sendable {
    /// The reuse key; its toolchain is filled in by the caller.
    package var key: BuildKey
    /// The action words, `build` when none is given.
    package var actions: Set<String>
}

/// Reads the build-relevant parts of xcodebuild's arguments. It never models the build; it only notices which options
/// change what is built, so two builds that differ in one are never mistaken for each other.
package struct BuildRequestParser: Sendable {
    /// Options whose value names the build.
    private static let named: Set = [
        "project", "workspace", "scheme", "target", "configuration", "sdk", "destination", "arch", "xcconfig", "toolchain", "testPlan",
    ]
    /// Options that take a value and change nothing that is built.
    private static let valuedButIrrelevant: Set = [
        "derivedDataPath", "resultBundlePath", "resultStreamPath", "archivePath", "exportPath", "exportOptionsPlist",
        "clonedSourcePackagesDirPath", "packageCachePath", "jobs", "destination-timeout", "only-testing", "skip-testing",
        "only-test-configuration", "skip-test-configuration", "test-iterations", "parallel-testing-worker-count",
        "maximum-parallel-testing-workers", "maximum-concurrent-test-device-destinations",
        "maximum-concurrent-test-simulator-destinations", "default-test-execution-time-allowance",
        "maximum-test-execution-time-allowance", "collect-test-diagnostics", "testLanguage", "testRegion", "xctestrun",
        "testProductsPath", "test-enumeration-style", "test-enumeration-format", "test-enumeration-output-path",
    ]
    /// Options that change nothing that is built.
    private static let irrelevant: Set = [
        "quiet", "verbose", "json", "parallelizeTargets", "allowProvisioningUpdates", "showBuildTimingSummary", "skipPackageUpdates",
        "retry-tests-on-failure", "run-tests-until-failure", "skipUnavailableActions", "test-timeouts-enabled",
        "parallel-testing-enabled", "test-repetition-relaunch-enabled", "onlyUsePackageVersionsFromResolvedFile",
    ]

    private let currentDirectory: String
    private let worktree: String

    /// Creates a parser for a command run in `currentDirectory` inside `worktree`.
    package init(currentDirectory: String, worktree: String) {
        self.currentDirectory = currentDirectory
        self.worktree = worktree
    }

    /// The key and actions of `arguments`.
    package func parse(_ arguments: [String]) -> ParsedBuild {
        var found = Found()
        var index = 0
        while index < arguments.count {
            index += read(arguments, at: index, into: &found)
        }
        return ParsedBuild(key: key(found.values, settings: found.settings, options: found.options), actions: found.actions.isEmpty ? ["build"] : found.actions)
    }

    /// Reads the word at `index` and returns how many words it used.
    private func read(_ arguments: [String], at index: Int, into found: inout Found) -> Int {
        let word = arguments[index]
        if word.hasPrefix("-"), word.count > 1 {
            let name = String(word.dropFirst())
            let value = Self.valueOf(name, after: arguments, at: index + 1)
            record(name, value: value.text, into: &found)
            return 1 + value.consumed
        }
        if word.contains("=") {
            found.settings.append(word)
        } else if BuildAction.words.contains(word) {
            found.actions.insert(word)
        }
        return 1
    }

    private struct Found {
        var values: [String: String] = [:]
        var settings: [String] = []
        var options: Set<String> = []
        var actions: Set<String> = []
    }

    private func record(_ name: String, value: String?, into found: inout Found) {
        if Self.named.contains(name), let value {
            found.values[name] = value
        } else if !Self.irrelevant.contains(name), !Self.valuedButIrrelevant.contains(name), !name.contains(":") {
            found.options.insert(name + (value.map { " " + $0 } ?? ""))
        }
    }

    private func key(_ values: [String: String], settings: [String], options: Set<String>) -> BuildKey {
        let container = values["workspace"].map { "workspace:" + relative($0) } ?? values["project"].map { "project:" + relative($0) }
        return BuildKey(
            directory: PathMath.relative(currentDirectory, to: worktree) ?? "",
            container: container,
            scheme: values["scheme"] ?? values["target"].map { "target:" + $0 },
            configuration: values["configuration"],
            sdk: values["sdk"],
            destination: values["destination"].map(Self.normalizedDestination),
            arch: values["arch"],
            settings: settings.sorted(),
            options: (options.union(values.filter { ["xcconfig", "toolchain", "testPlan"].contains($0.key) }.map { "\($0.key) \($0.value)" })).sorted(),
        )
    }

    private func relative(_ path: String) -> String {
        PathMath.relative(PathMath.resolve(path, against: currentDirectory), to: worktree) ?? path
    }

    /// `-destination 'platform=iOS Simulator,name=iPhone'` and the same pairs in another order are one destination.
    /// Which simulator or device (`id=`, `name=`) is left out: the build is the same for every device of a platform and
    /// OS, and keeping it made a build go cold whenever the simulator was recreated or another one was picked.
    private static func normalizedDestination(_ text: String) -> String {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { pair in !deviceKeys.contains { pair.hasPrefix($0 + "=") } }
            .sorted()
            .joined(separator: ",")
    }

    /// Destination keys that only pick one device.
    private static let deviceKeys = ["id", "name"]

    /// A flag's value: the next word, unless the flag is one of the known boolean ones or the next word is an option.
    private static func valueOf(_ name: String, after arguments: [String], at index: Int) -> (text: String?, consumed: Int) {
        guard index < arguments.count else {
            return (nil, 0)
        }
        let next = arguments[index]
        let valued = named.contains(name) || valuedButIrrelevant.contains(name)
        let booleanValue = ["YES", "NO"].contains(next)
        return valued || booleanValue ? (next, 1) : (nil, 0)
    }
}
