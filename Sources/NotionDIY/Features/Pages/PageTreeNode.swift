import Foundation
import NotionDIYCore

/// Outline projection of flat page records for the workspace sidebar.
struct PageTreeNode: Identifiable, Hashable {
    let id: UUID
    let title: String
    /// `nil` marks a leaf so `OutlineGroup` does not show a disclosure chevron.
    let children: [PageTreeNode]?
    let isTrashed: Bool
    let hasIssue: Bool

    static func activeRoots(from state: ProjectState) -> [PageTreeNode] {
        buildForest(
            pages: state.manifest.pages,
            isTrashed: false,
            pageIssues: state.pageIssues
        )
    }

    static func trashRoots(from state: ProjectState) -> [PageTreeNode] {
        buildForest(
            pages: state.manifest.trash.map(\.page),
            isTrashed: true,
            pageIssues: state.pageIssues
        )
    }

    private static func buildForest(
        pages: [PageRecord],
        isTrashed: Bool,
        pageIssues: [UUID: ProjectIssue]
    ) -> [PageTreeNode] {
        let knownIDs = Set(pages.map(\.id))
        return buildChildren(
            parentID: nil,
            pages: pages,
            knownIDs: knownIDs,
            isTrashed: isTrashed,
            pageIssues: pageIssues,
            includeOrphansAtRoot: true
        )
    }

    private static func buildChildren(
        parentID: UUID?,
        pages: [PageRecord],
        knownIDs: Set<UUID>,
        isTrashed: Bool,
        pageIssues: [UUID: ProjectIssue],
        includeOrphansAtRoot: Bool
    ) -> [PageTreeNode] {
        let matching = pages.filter { page in
            if let parentID {
                return page.parentID == parentID
            }
            if page.parentID == nil {
                return true
            }
            if includeOrphansAtRoot, let missingParent = page.parentID, !knownIDs.contains(missingParent) {
                return true
            }
            return false
        }
        .sorted(by: Self.pageSort)

        return matching.map { page in
            let childNodes = buildChildren(
                parentID: page.id,
                pages: pages,
                knownIDs: knownIDs,
                isTrashed: isTrashed,
                pageIssues: pageIssues,
                includeOrphansAtRoot: false
            )
            let isOrphan = page.parentID.map { !knownIDs.contains($0) } ?? false
            return PageTreeNode(
                id: page.id,
                title: page.title,
                children: childNodes.isEmpty ? nil : childNodes,
                isTrashed: isTrashed,
                hasIssue: pageIssues[page.id] != nil || isOrphan
            )
        }
    }

    private static func pageSort(_ lhs: PageRecord, _ rhs: PageRecord) -> Bool {
        if lhs.position != rhs.position {
            return lhs.position < rhs.position
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
