/// What xcslot takes from the process it runs in. Read once at the composition root, then passed down.
package struct HostEnvironment: Sendable {
    /// The process's environment variables.
    package let variables: [String: String]
    /// The directory the command was started in.
    package let currentDirectory: String
    /// The user's home directory.
    package let home: String
    /// The process id, recorded as the owner of every lock this run takes.
    package let pid: Int32

    package init(variables: [String: String], currentDirectory: String, home: String, pid: Int32) {
        self.variables = variables
        self.currentDirectory = currentDirectory
        self.home = home
        self.pid = pid
    }

    /// The user config file: `XCSLOT_CONFIG`, else `$XDG_CONFIG_HOME/xcslot/config.json`.
    package var configPath: String {
        if let explicit = variables["XCSLOT_CONFIG"] {
            return explicit
        }
        let base = variables["XDG_CONFIG_HOME"] ?? home.appending(".config")
        return base.appending("xcslot", "config.json")
    }

    /// Where slots live, next to Xcode's own DerivedData: disk tools look there, and the system never purges it.
    package func slotsRoot(configured: String?) -> String {
        variables["XCSLOT_HOME"] ?? configured ?? home.appending("Library", "Developer", "xcslot")
    }
}
