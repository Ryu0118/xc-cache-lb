/// Reads one JSON object field by field and collects every problem, the way a strict schema reports them.
struct ConfigFields {
    private var fields: [String: JSONValue]
    private let prefix: String
    private(set) var problems: [String] = []

    init(_ value: JSONValue, prefix: String = "") {
        self.prefix = prefix
        if case let .object(object) = value {
            fields = object
        } else {
            fields = [:]
            problems.append("\(prefix.isEmpty ? "the file" : prefix) must be a JSON object")
        }
    }

    mutating func integer(_ key: String, in range: ClosedRange<Int>, default fallback: Int) -> Int {
        guard let value = fields.removeValue(forKey: key) else {
            return fallback
        }
        guard case let .int(number) = value, range.contains(number) else {
            problems.append("\(prefix)\(key) must be a whole number from \(range.lowerBound) to \(range.upperBound)")
            return fallback
        }
        return number
    }

    mutating func optionalInteger(_ key: String, in range: ClosedRange<Int>) -> Int? {
        guard let value = fields.removeValue(forKey: key) else {
            return nil
        }
        guard case let .int(number) = value, range.contains(number) else {
            problems.append("\(prefix)\(key) must be a whole number from \(range.lowerBound) to \(range.upperBound)")
            return nil
        }
        return number
    }

    mutating func minimumInteger(_ key: String, minimum: Int, default fallback: Int) -> Int {
        integer(key, in: minimum ... Int.max, default: fallback)
    }

    mutating func optionalString(_ key: String) -> String? {
        guard let value = fields.removeValue(forKey: key) else {
            return nil
        }
        guard case let .string(text) = value, !text.isEmpty else {
            problems.append("\(prefix)\(key) must be a non-empty string")
            return nil
        }
        return text
    }

    mutating func requiredString(_ key: String) -> String {
        guard let text = optionalString(key) else {
            if !problems.contains(where: { $0.hasPrefix("\(prefix)\(key) ") }) {
                problems.append("\(prefix)\(key) is required")
            }
            return ""
        }
        return text
    }

    mutating func strings(_ key: String, atLeast minimum: Int, default fallback: [String]?) -> [String] {
        guard let value = fields.removeValue(forKey: key) else {
            if let fallback {
                return fallback
            }
            problems.append("\(prefix)\(key) is required")
            return []
        }
        guard case let .array(items) = value else {
            problems.append("\(prefix)\(key) must be an array of non-empty strings")
            return fallback ?? []
        }
        let texts = items.compactMap { item -> String? in
            if case let .string(text) = item, !text.isEmpty {
                return text
            }
            return nil
        }
        if texts.count != items.count || texts.count < minimum {
            problems.append("\(prefix)\(key) must hold at least \(minimum) non-empty string(s), each non-empty")
        }
        return texts
    }

    mutating func objects(_ key: String) -> [JSONValue] {
        guard let value = fields.removeValue(forKey: key) else {
            return []
        }
        guard case let .array(items) = value else {
            problems.append("\(prefix)\(key) must be an array")
            return []
        }
        return items
    }

    mutating func object(_ key: String) -> JSONValue? {
        fields.removeValue(forKey: key)
    }

    mutating func addProblems(_ more: [String]) {
        problems += more
    }

    /// Every field not read above is unknown, and an unknown key is a mistake worth reporting.
    mutating func finish() -> [String] {
        problems + fields.keys.sorted().map { "\(prefix)\($0) is not a known key" }
    }
}
