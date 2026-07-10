import Foundation

public enum ProjectValidation {
    public static func validate(_ state: ProjectState) -> [ProjectDomainError] {
        var errors: [ProjectDomainError] = []
        errors.append(contentsOf: validatePageTree(state.manifest))
        for document in state.pageDocuments.values {
            errors.append(contentsOf: validateBlockTree(document.blocks))
        }
        return errors
    }

    public static func validatePageTree(_ manifest: ProjectManifest) -> [ProjectDomainError] {
        var errors: [ProjectDomainError] = []
        let activeIDs = manifest.pages.map(\.id)
        let trashIDs = manifest.trash.map(\.id)
        let allIDs = activeIDs + trashIDs

        if Set(allIDs).count != allIDs.count {
            // Duplicate keys make parent-chain walks unsafe; report and stop.
            return [.duplicateID]
        }

        let activeIDSet = Set(activeIDs)
        for page in manifest.pages {
            if let parentID = page.parentID {
                if !activeIDSet.contains(parentID) {
                    errors.append(.targetNotFound)
                } else if wouldCreateCycle(pageID: page.id, parentID: parentID, pages: manifest.pages) {
                    errors.append(.cycleDetected)
                }
            }
        }

        if hasPageCycle(in: manifest.pages) {
            errors.append(.cycleDetected)
        }

        let grouped = Dictionary(grouping: manifest.pages, by: \.parentID)
        for siblings in grouped.values {
            let positions = siblings.map(\.position).sorted()
            if positions != Array(0..<siblings.count) {
                errors.append(.invalidPosition)
            }
        }

        for page in manifest.pages where page.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyTitle)
        }

        return Array(Set(errors))
    }

    public static func validateBlockTree(_ blocks: [Block]) -> [ProjectDomainError] {
        var errors: [ProjectDomainError] = []
        var seen = Set<UUID>()

        func walk(_ block: Block, ancestors: Set<UUID>) {
            if ancestors.contains(block.id) {
                errors.append(.cycleDetected)
                return
            }
            if !seen.insert(block.id).inserted {
                errors.append(.duplicateID)
                return
            }
            let nextAncestors = ancestors.union([block.id])
            for child in block.children {
                walk(child, ancestors: nextAncestors)
            }
        }

        for block in blocks {
            walk(block, ancestors: [])
        }

        return Array(Set(errors))
    }

    public static func isDescendant(
        _ candidateID: UUID,
        of ancestorID: UUID,
        in pages: [PageRecord]
    ) -> Bool {
        let byID = pageLookup(pages)
        var current: UUID? = candidateID
        var visited = Set<UUID>()
        while let id = current {
            if id == ancestorID {
                return true
            }
            guard visited.insert(id).inserted else {
                return true
            }
            current = byID[id]?.parentID
        }
        return false
    }

    public static func descendantIDs(of rootID: UUID, in pages: [PageRecord]) -> Set<UUID> {
        var result: Set<UUID> = [rootID]
        var changed = true
        while changed {
            changed = false
            for page in pages where !result.contains(page.id) {
                if let parentID = page.parentID, result.contains(parentID) {
                    result.insert(page.id)
                    changed = true
                }
            }
        }
        return result
    }

    public static func trashSubtreeIDs(of rootID: UUID, in trash: [TrashedPageRecord]) -> Set<UUID> {
        descendantIDs(of: rootID, in: trash.map(\.page))
    }

    private static func wouldCreateCycle(
        pageID: UUID,
        parentID: UUID,
        pages: [PageRecord]
    ) -> Bool {
        parentID == pageID || isDescendant(parentID, of: pageID, in: pages)
    }

    private static func hasPageCycle(in pages: [PageRecord]) -> Bool {
        let byID = pageLookup(pages)
        for page in pages {
            var current: UUID? = page.id
            var visited = Set<UUID>()
            while let id = current {
                if !visited.insert(id).inserted {
                    return true
                }
                current = byID[id]?.parentID
            }
        }
        return false
    }

    /// Safe lookup that tolerates duplicate IDs instead of trapping.
    private static func pageLookup(_ pages: [PageRecord]) -> [UUID: PageRecord] {
        Dictionary(pages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
