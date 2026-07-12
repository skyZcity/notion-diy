import Foundation

public struct SearchHit: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case pageTitle
        case blockBody
    }

    public var kind: Kind
    public var pageID: UUID
    public var blockID: UUID?
    public var pageTitle: String
    public var snippet: String
    public var matchUTF16Start: Int?
    public var matchUTF16Length: Int?

    public init(
        kind: Kind,
        pageID: UUID,
        blockID: UUID? = nil,
        pageTitle: String,
        snippet: String,
        matchUTF16Start: Int? = nil,
        matchUTF16Length: Int? = nil
    ) {
        self.kind = kind
        self.pageID = pageID
        self.blockID = blockID
        self.pageTitle = pageTitle
        self.snippet = snippet
        self.matchUTF16Start = matchUTF16Start
        self.matchUTF16Length = matchUTF16Length
    }
}

public struct SearchIndex: Equatable, Sendable {
    private struct BlockEntry: Equatable, Sendable {
        var id: UUID
        var plain: String
    }

    private struct PageEntry: Equatable, Sendable {
        var title: String
        var blocks: [BlockEntry]
    }

    private struct PageRecord: Equatable, Sendable {
        var id: UUID
        var entry: PageEntry
    }

    private var pages: [PageRecord]

    private init(pages: [PageRecord]) {
        self.pages = pages
    }

    public static func build(
        pages input: [(id: UUID, title: String, blocks: [Block])]
    ) -> SearchIndex {
        var pages: [PageRecord] = []
        pages.reserveCapacity(input.count)
        for page in input {
            let blocks = page.blocks.flatMap(\.depthFirstBlocks).map { block in
                BlockEntry(id: block.id, plain: block.content.plainString)
            }
            pages.append(PageRecord(id: page.id, entry: PageEntry(title: page.title, blocks: blocks)))
        }
        return SearchIndex(pages: pages)
    }

    public func reindex(pageID: UUID, title: String, blocks: [Block]) -> SearchIndex {
        var copy = self
        let entry = PageEntry(
            title: title,
            blocks: blocks.flatMap(\.depthFirstBlocks).map {
                BlockEntry(id: $0.id, plain: $0.content.plainString)
            }
        )
        if let idx = copy.pages.firstIndex(where: { $0.id == pageID }) {
            copy.pages[idx].entry = entry
        } else {
            copy.pages.append(PageRecord(id: pageID, entry: entry))
        }
        return copy
    }

    public func removePage(_ pageID: UUID) -> SearchIndex {
        var copy = self
        copy.pages.removeAll { $0.id == pageID }
        return copy
    }

    public func search(query: String, limit: Int = 50) -> [SearchHit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, limit > 0 else { return [] }

        var titleHits: [SearchHit] = []
        var bodyHits: [SearchHit] = []

        for page in pages {
            let pageID = page.id
            let entry = page.entry
            if Self.contains(entry.title, needle: needle) {
                let titleRange = Self.utf16Range(in: entry.title, needle: needle)
                titleHits.append(
                    SearchHit(
                        kind: .pageTitle,
                        pageID: pageID,
                        blockID: nil,
                        pageTitle: entry.title,
                        snippet: entry.title,
                        matchUTF16Start: titleRange?.location,
                        matchUTF16Length: titleRange?.length
                    )
                )
            }
            for block in entry.blocks {
                guard Self.contains(block.plain, needle: needle) else { continue }
                let built = Self.makeSnippet(plain: block.plain, needle: needle)
                bodyHits.append(
                    SearchHit(
                        kind: .blockBody,
                        pageID: pageID,
                        blockID: block.id,
                        pageTitle: entry.title,
                        snippet: built.snippet,
                        matchUTF16Start: built.matchStart,
                        matchUTF16Length: built.matchLength
                    )
                )
            }
        }

        var combined = titleHits + bodyHits
        if combined.count > limit {
            combined = Array(combined.prefix(limit))
        }
        return combined
    }

    private static func contains(_ haystack: String, needle: String) -> Bool {
        haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private static func utf16Range(in haystack: String, needle: String) -> NSRange? {
        let range = (haystack as NSString).range(of: needle, options: [.caseInsensitive, .diacriticInsensitive])
        return range.location == NSNotFound ? nil : range
    }

    private static func makeSnippet(
        plain: String,
        needle: String,
        radius: Int = 24
    ) -> (snippet: String, matchStart: Int?, matchLength: Int?) {
        let ns = plain as NSString
        let range = ns.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive])
        guard range.location != NSNotFound else {
            return (String(plain.prefix(radius * 2)), nil, nil)
        }
        let start = max(0, range.location - radius)
        let end = min(ns.length, range.location + range.length + radius)
        let snippet = ns.substring(with: NSRange(location: start, length: end - start))
        return (snippet, range.location - start, range.length)
    }
}
