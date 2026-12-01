import FileManagerProtocol

/// Everything the Runners take from the outside world, supplied once by the composition root.
package struct SlotDependencies: Sendable {
    /// The file system.
    package let fileManager: any FileManagerProtocol
    /// git.
    package let git: any GitRunning
    /// Short helper commands.
    package let tools: any ToolRunning
    /// The wrapped command.
    package let children: any ChildProcessRunning
    /// Which processes are alive.
    package let processes: any ProcessTable
    /// Time and waiting.
    package let clock: any Clocking
    /// Where progress lines go.
    package let reporter: any StatusReporting
    /// Where the wrapped command's output goes.
    package let output: any OutputWriting
    /// What xcslot takes from its own process.
    package let environment: HostEnvironment

    package init(
        fileManager: some FileManagerProtocol,
        git: some GitRunning,
        tools: some ToolRunning,
        children: some ChildProcessRunning,
        processes: some ProcessTable,
        clock: some Clocking,
        reporter: some StatusReporting,
        output: some OutputWriting,
        environment: HostEnvironment,
    ) {
        self.fileManager = fileManager
        self.git = git
        self.tools = tools
        self.children = children
        self.processes = processes
        self.clock = clock
        self.reporter = reporter
        self.output = output
        self.environment = environment
    }

    /// This process's lock operations.
    package var lock: DirectoryLock {
        DirectoryLock(fileManager: fileManager, processes: processes, clock: clock, pid: environment.pid)
    }

    /// The user config and the slots root it decides.
    package func settings() throws -> RunnerSettings {
        let config = try ConfigLoader(fileManager: fileManager).loadUser(at: environment.configPath)
        return RunnerSettings(config: config, root: environment.slotsRoot(configured: config.root))
    }
}

/// The user config with the slots root resolved from it and the environment.
package struct RunnerSettings: Equatable, Sendable {
    /// The user config.
    package let config: UserConfig
    /// Where slots live.
    package let root: String

    package init(config: UserConfig, root: String) {
        self.config = config
        self.root = root
    }
}
