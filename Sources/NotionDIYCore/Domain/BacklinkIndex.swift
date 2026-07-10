import Foundation

public struct BacklinkRef: Equatable, Sendable {
    public var sourcePageID: UUID
    public var blockID: UUID
    public var snippet: String

    public init(sourcePageID: UUID, blockID: UUID, snippet: String) {
        self.sourcePageID = sourcePageID
        self.blockID = blockID
        self.snippet = snippet
    }
}

public enum BacklinkIndex {
    private static let maxSnippetLength = 120

    public static func build(
        pages: [(id: UUID, title: String, blocks: [Block])],
        activePageIDs: Set<UUID>
    ) -> [UUID: [BacklinkRef]] {
        var index: [UUID: [BacklinkRef]] = [:]

        for page in pages {
            for block in page.blocks.flatMap(\.depthFirstBlocks) {
                guard let rich = block.content.richText else { continue }
                let snippet = truncateSnippet(block.content.plainString)

                for mark in rich.marks where mark.type == .mention {
                    guard let targetID = mark.pageID else { continue }
                    guard activePageIDs.contains(targetID) else { continue }
                    guard page.id != targetID else { continue }

                    let ref = BacklinkRef(
                        sourcePageID: page.id,
                        blockID: block.id,
                        snippet: snippet
                    )
                    index[targetID, default: []].append(ref)
                }
            }
        }

        return index
    }

    private static func truncateSnippet(_ text: String) -> String {
        guard text.count > maxSnippetLength else { return text }
        let endIndex = text.index(text.startIndex, offsetBy: maxSnippetLength)
        return String(text[..<endIndex])
    }
}
