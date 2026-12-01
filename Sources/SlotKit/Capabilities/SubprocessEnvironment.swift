import Subprocess

/// Conversions between plain dictionaries and swift-subprocess's environment types.
enum SubprocessEnvironment {
    /// The dictionary with swift-subprocess's key type.
    static func keyed(_ environment: [String: String]) -> [Environment.Key: String] {
        var keyed: [Environment.Key: String] = [:]
        for (name, value) in environment {
            if let key = Environment.Key(rawValue: name) {
                keyed[key] = value
            }
        }
        return keyed
    }
}
