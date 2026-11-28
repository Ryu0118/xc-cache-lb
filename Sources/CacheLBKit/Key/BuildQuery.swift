/// Invocations that only ask xcodebuild a question. They run in a slot like any build, but what they leave behind is
/// not a build, so it is never saved as a candidate.
enum BuildQuery {
    private static let flags: Set = ["-list", "-showBuildSettings", "-showdestinations", "-showTestPlans", "-showBuildSettingsForIndex"]

    /// Whether `arguments` ask a question instead of building.
    static func asks(_ arguments: [String]) -> Bool {
        arguments.contains { flags.contains($0) }
    }
}
