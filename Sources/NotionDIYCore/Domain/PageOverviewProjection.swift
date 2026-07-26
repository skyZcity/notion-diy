import Foundation

public struct PageOverviewItem: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var breadcrumb: String
    public var designKind: PageDesignKind
    public var hasIssue: Bool

    public init(
        id: UUID,
        title: String,
        breadcrumb: String,
        designKind: PageDesignKind,
        hasIssue: Bool
    ) {
        self.id = id
        self.title = title
        self.breadcrumb = breadcrumb
        self.designKind = designKind
        self.hasIssue = hasIssue
    }
}

public enum PageOverviewProjection {
    public static func items(from state: ProjectState) -> [PageOverviewItem] {
        let pagesByID = Dictionary(uniqueKeysWithValues: state.manifest.pages.map { ($0.id, $0) })
        return state.manifest.pages
            .sorted { lhs, rhs in
                let left = breadcrumb(for: lhs, pagesByID: pagesByID)
                let right = breadcrumb(for: rhs, pagesByID: pagesByID)
                let cmp = left.localizedStandardCompare(right)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
            .map { page in
                let hasPageIssue = state.pageIssues[page.id] != nil
                let hasDesignIssue: Bool = {
                    guard let designID = page.designID else { return false }
                    return state.designIssues[designID] != nil
                }()
                return PageOverviewItem(
                    id: page.id,
                    title: page.title,
                    breadcrumb: breadcrumb(for: page, pagesByID: pagesByID),
                    designKind: page.designKind,
                    hasIssue: hasPageIssue || hasDesignIssue
                )
            }
    }

    public static func breadcrumb(
        for page: PageRecord,
        pagesByID: [UUID: PageRecord]
    ) -> String {
        var titles: [String] = []
        var current: PageRecord? = page
        var guardCount = 0
        while let node = current, guardCount < 64 {
            titles.append(node.title)
            guardCount += 1
            if let parentID = node.parentID {
                current = pagesByID[parentID]
            } else {
                current = nil
            }
        }
        return titles.reversed().joined(separator: " / ")
    }
}
