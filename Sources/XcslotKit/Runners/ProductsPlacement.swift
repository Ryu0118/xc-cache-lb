import Foundation

/// Puts a successful build's products where the caller asked for them: cloned out of the slot, with debug symbols,
/// so they outlive the slot's next build.
struct ProductsPlacement {
    let dependencies: SlotDependencies
    let repository: Repository
    let slot: SlotPaths
    let dsym: Bool
    let tools: ProductsHandOut

    private var builtProducts: String {
        slot.derivedData.appending("Build", "Products")
    }

    /// Hands everything out and returns the description the final line names as `products:`.
    func place(
        asked: String?,
        productsToGiven: Bool,
        rewritten: RewrittenArguments?,
        conflicts: [String]
    ) async throws -> String {
        var products = "\(builtProducts) (valid until the next build in slot \(slot.number))"
        if let asked {
            let kept = Set(conflicts.map { repository.worktree.appending($0) })
            let embedded = try await handOut(from: builtProducts, to: asked, merge: !productsToGiven, keep: kept)
            products = "\(asked)\(embedded > 0 ? " (\(embedded) dSYMs)" : "")"
        }
        for placement in rewritten?.handOut ?? [] {
            try await handOutBuildSetting(placement, kept: Set(conflicts.map { repository.worktree.appending($0) }))
        }
        return products
    }

    private func handOutBuildSetting(_ placement: ProductHandOut, kept: Set<String>) async throws {
        // Products go back only into a folder of outputs; one that holds tracked files is the caller's source.
        let relative = PathMath.relative(placement.destination, to: repository.worktree) ?? placement.destination
        let tracked = try? await dependencies.git.list(["ls-files", "--", relative], in: repository.worktree)
        guard let tracked, tracked.isEmpty else {
            dependencies.reporter.note("left the products in \(placement.built): \(placement.destination) holds tracked files")
            return
        }
        _ = try await handOut(from: placement.built, to: placement.destination, merge: true, keep: kept)
    }

    /// Returns how many dSYMs were made.
    private func handOut(from built: String, to destination: String, merge: Bool, keep: Set<String>) async throws -> Int {
        let cloned: Bool
        if merge {
            cloned = try await tools.merge(from: built, to: destination) { keep.contains($0) } > 0
        } else {
            cloned = try await tools.cloneAll(derivedData: slot.derivedData, to: destination)
        }
        guard cloned, dsym else {
            return 0
        }
        let embedder = DebugSymbolEmbedder(fileManager: dependencies.fileManager, tools: dependencies.tools)
        return try await embedder.embed(products: destination, slotSource: slot.source, worktree: repository.worktree)
    }
}
