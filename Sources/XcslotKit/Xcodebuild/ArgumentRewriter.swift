/// Points an xcodebuild command line at a slot without changing what it means: source-tree paths resolve in the slot,
/// everything else lands where the caller expects, and DerivedData is the slot's.
package struct ArgumentRewriter: Sendable {
    private let places: ArgumentPlaces

    /// Creates a rewriter for one caller and one slot.
    package init(_ places: ArgumentPlaces) {
        self.places = places
    }

    /// Rewrites `arguments`, which are xcodebuild's own, unchanged by xcslot's options.
    package func rewrite(_ arguments: [String]) -> RewrittenArguments {
        var output: [String] = []
        var found = Found()
        var index = 0
        while index < arguments.count {
            let consumed = rewriteArgument(at: index, of: arguments, into: &output, found: &found)
            index += consumed
        }
        output += ["-derivedDataPath", places.slotDerivedData]
        return RewrittenArguments(
            arguments: output,
            directory: slotPath(forWorktreePath: places.currentDirectory),
            derivedDataAsked: found.derivedDataAsked,
            handOut: found.handOut,
        )
    }

    private struct Found {
        var derivedDataAsked: String?
        var handOut: [ProductHandOut] = []
    }

    /// Rewrites the argument at `index` and returns how many arguments it consumed.
    private func rewriteArgument(
        at index: Int,
        of arguments: [String],
        into output: inout [String],
        found: inout Found,
    ) -> Int {
        let argument = arguments[index]
        if index + 1 < arguments.count,
           let rewritten = rewriteOption(argument, value: arguments[index + 1], derivedDataAsked: &found.derivedDataAsked)
        {
            output += rewritten
            return 2
        }
        output.append(rewriteFlag(argument) ?? rewriteSetting(argument, handOut: &found.handOut) ?? argument)
        return 1
    }

    private func rewriteOption(_ option: String, value: String, derivedDataAsked: inout String?) -> [String]? {
        if option == "-derivedDataPath" {
            derivedDataAsked = resolved(value)
            return []
        }
        if XcodebuildOptions.treeInputs.contains(option) {
            return [option, intoSlot(value)]
        }
        if XcodebuildOptions.outsidePaths.contains(option) {
            return [option, resolved(value)]
        }
        if option == "-test-enumeration-output-path" {
            return [option, value == "-" ? value : resolved(value)]
        }
        return nil
    }

    private func rewriteFlag(_ argument: String) -> String? {
        for prefix in ["-only-testing:@", "-skip-testing:@"] where argument.hasPrefix(prefix) {
            return prefix + intoSlot(String(argument.dropFirst(prefix.count)))
        }
        return nil
    }

    private func rewriteSetting(_ argument: String, handOut: inout [ProductHandOut]) -> String? {
        guard let equals = argument.firstIndex(of: "="), Self.isSettingName(argument[..<equals]) else {
            return nil
        }
        let name = String(argument[..<equals])
        let setting = String(argument[argument.index(after: equals)...])
        // A value built from other settings, `$(SRCROOT)/build`, is xcodebuild's to expand; it passes through.
        guard XcodebuildOptions.productSettings.contains(name), !setting.contains("$("), !setting.contains("${") else {
            return "\(name)=\(intoSlot(setting))"
        }
        let asked = resolved(setting)
        let built = intoSlot(asked)
        if built != asked, asked != places.worktree {
            handOut.append(ProductHandOut(built: built, destination: asked))
        }
        return "\(name)=\(built)"
    }

    private static func isSettingName(_ text: Substring) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else {
            return false
        }
        return text.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" }
    }

    private func resolved(_ path: String) -> String {
        PathMath.resolve(path, against: places.currentDirectory)
    }

    private func intoSlot(_ path: String) -> String {
        path.hasPrefix("/") && PathMath.isUnder(path, root: places.worktree) ? slotPath(forWorktreePath: path) : path
    }

    private func slotPath(forWorktreePath path: String) -> String {
        guard let relative = PathMath.relative(path, to: places.worktree), !relative.isEmpty else {
            return places.slotSource
        }
        return places.slotSource.appending(relative)
    }
}
