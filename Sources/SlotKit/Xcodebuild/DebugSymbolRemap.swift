import Foundation

/// The property list inside a dSYM that points source paths of the slot at the worktree, so a debugger shows the
/// lines of the files the agent edits.
enum DebugSymbolRemap {
    /// The plist text mapping every spelling of `slotSource` to `worktree`.
    static func plist(slotSource: String, worktree: String) -> String {
        let entries = PathSpellings.of(slotSource)
            .map { "<key>\(escape($0))</key><string>\(escape(worktree))</string>" }
            .joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>DBGVersion</key><string>3</string>
        <key>DBGSourcePathRemapping</key><dict>
        \(entries)
        </dict>
        </dict></plist>

        """
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
