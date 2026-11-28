extension String {
    /// This path with `components` appended, joined by single slashes.
    package func appending(_ components: String...) -> String {
        var path = self
        for component in components {
            let trimmed = component.hasPrefix("/") ? String(component.dropFirst()) : component
            path = (path.hasSuffix("/") ? path : path + "/") + trimmed
        }
        return path
    }

    /// The path without its last component, like `dirname`.
    package var parentPath: String {
        guard let slash = lastIndex(of: "/") else {
            return "."
        }
        return slash == startIndex ? "/" : String(self[..<slash])
    }

    /// The last path component, like `basename`.
    package var lastComponent: String {
        split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? self
    }
}
