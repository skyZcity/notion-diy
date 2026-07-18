import Foundation

public enum DesignExportGraph {
    /// BFS from `startPageID` over `linkPageID` edges on design trees.
    /// Only pages in `pageIDs` with a valid design in `designDocuments` are included.
    public static func collect(
        startPageID: UUID,
        designDocuments: [UUID: DesignDocument],
        pageIDs: Set<UUID>,
        library: [DesignComponent] = []
    ) -> [UUID] {
        var designByPageID: [UUID: DesignDocument] = [:]
        for document in designDocuments.values {
            guard pageIDs.contains(document.pageID),
                  case .success = document.validate(library: library)
            else {
                continue
            }
            designByPageID[document.pageID] = document
        }

        guard designByPageID[startPageID] != nil else {
            return []
        }

        var result: [UUID] = []
        var visited = Set<UUID>()
        var queue: [UUID] = [startPageID]

        while let pageID = queue.first {
            queue.removeFirst()
            guard !visited.contains(pageID),
                  let document = designByPageID[pageID]
            else {
                continue
            }

            visited.insert(pageID)
            result.append(pageID)

            for linkedPageID in linkPageIDs(in: document.root) {
                guard pageIDs.contains(linkedPageID),
                      designByPageID[linkedPageID] != nil,
                      !visited.contains(linkedPageID)
                else {
                    continue
                }
                queue.append(linkedPageID)
            }
        }

        return result
    }

    public static func linkPageIDs(in node: DesignNode) -> [UUID] {
        var ids: [UUID] = []
        if let linkPageID = node.linkPageID {
            ids.append(linkPageID)
        }
        for child in node.children {
            ids.append(contentsOf: linkPageIDs(in: child))
        }
        return ids
    }
}
