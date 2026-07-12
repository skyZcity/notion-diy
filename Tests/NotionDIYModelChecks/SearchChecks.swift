import Foundation
import NotionDIYCore

func runSearchChecks() throws {
    checkSearchTitleHitRanksBeforeBody()
    checkSearchBodyHitIncludesSnippet()
    checkSearchSameKindOrderingIsDeterministic()
    checkSearchExcludesTrashOnlyActivePagesPassedIn()
    checkSearchEmptyQueryReturnsNoHits()
    checkSearchRespectsLimit()
    checkSearchReindexAndRemovePage()
}

private func assertSnippetMatchOffsets(hit: SearchHit, needle: String) {
    guard let start = hit.matchUTF16Start, let length = hit.matchUTF16Length else {
        preconditionFailure("Expected match UTF16 offsets in snippet")
    }
    let snippetNS = hit.snippet as NSString
    let matched = snippetNS.substring(with: NSRange(location: start, length: length))
    precondition(matched.caseInsensitiveCompare(needle) == .orderedSame)
}

func checkSearchTitleHitRanksBeforeBody() {
    let pageA = UUID(uuidString: "00000000-0000-0000-0000-000000000901")!
    let pageB = UUID(uuidString: "00000000-0000-0000-0000-000000000902")!
    let blockB = UUID(uuidString: "00000000-0000-0000-0000-000000000903")!
    let now = Date.distantPast
    let index = SearchIndex.build(pages: [
        (pageA, "Design Spec", [
            Block(id: UUID(), content: .paragraph(text: .plain("hello")), createdAt: now, updatedAt: now)
        ]),
        (pageB, "Notes", [
            Block(id: blockB, content: .paragraph(text: .plain("mentions design here")), createdAt: now, updatedAt: now)
        ])
    ])
    let hits = index.search(query: "design", limit: 50)
    precondition(hits.count == 2)
    precondition(hits[0].kind == .pageTitle && hits[0].pageID == pageA)
    precondition(hits[1].kind == .blockBody && hits[1].blockID == blockB)
}

func checkSearchBodyHitIncludesSnippet() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000904")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000905")!
    let now = Date.distantPast
    let plain = String(repeating: "x", count: 30) + "TARGET" + String(repeating: "y", count: 30)
    let index = SearchIndex.build(pages: [
        (pageID, "P", [
            Block(id: blockID, content: .paragraph(text: .plain(plain)), createdAt: now, updatedAt: now)
        ])
    ])
    let hits = index.search(query: "TARGET")
    precondition(hits.count == 1)
    precondition(hits[0].snippet.contains("TARGET"))
    precondition(hits[0].snippet.count < plain.count)
    assertSnippetMatchOffsets(hit: hits[0], needle: "TARGET")
}

func checkSearchSameKindOrderingIsDeterministic() {
    checkSearchTitleHitOrderFollowsPageInputOrder()
    checkSearchBodyHitOrderFollowsDepthFirstTraversal()
}

func checkSearchTitleHitOrderFollowsPageInputOrder() {
    let pageA = UUID(uuidString: "00000000-0000-0000-0000-000000000940")!
    let pageB = UUID(uuidString: "00000000-0000-0000-0000-000000000941")!
    let now = Date.distantPast
    let index = SearchIndex.build(pages: [
        (pageA, "Hit Alpha", [
            Block(id: UUID(), content: .paragraph(text: .plain("x")), createdAt: now, updatedAt: now)
        ]),
        (pageB, "Hit Beta", [
            Block(id: UUID(), content: .paragraph(text: .plain("y")), createdAt: now, updatedAt: now)
        ])
    ])
    let hits = index.search(query: "Hit")
    precondition(hits.count == 2)
    precondition(hits.allSatisfy { $0.kind == .pageTitle })
    precondition(hits[0].pageID == pageA)
    precondition(hits[1].pageID == pageB)
}

func checkSearchBodyHitOrderFollowsDepthFirstTraversal() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000942")!
    let parentID = UUID(uuidString: "00000000-0000-0000-0000-000000000943")!
    let childID = UUID(uuidString: "00000000-0000-0000-0000-000000000944")!
    let now = Date.distantPast
    let index = SearchIndex.build(pages: [
        (pageID, "Page", [
            Block(
                id: parentID,
                content: .paragraph(text: .plain("needle parent")),
                children: [
                    Block(
                        id: childID,
                        content: .paragraph(text: .plain("needle child")),
                        createdAt: now,
                        updatedAt: now
                    )
                ],
                createdAt: now,
                updatedAt: now
            )
        ])
    ])
    let hits = index.search(query: "needle")
    precondition(hits.count == 2)
    precondition(hits.allSatisfy { $0.kind == .blockBody })
    precondition(hits[0].blockID == parentID)
    precondition(hits[1].blockID == childID)
}

func checkSearchExcludesTrashOnlyActivePagesPassedIn() {
    let active = UUID(uuidString: "00000000-0000-0000-0000-000000000906")!
    let trashed = UUID(uuidString: "00000000-0000-0000-0000-000000000907")!
    let now = Date.distantPast
    let index = SearchIndex.build(pages: [
        (active, "Active Needle", [
            Block(id: UUID(), content: .paragraph(text: .plain("ok")), createdAt: now, updatedAt: now)
        ])
    ])
    let hits = index.search(query: "Needle")
    precondition(hits.allSatisfy { $0.pageID == active })
    _ = trashed
}

func checkSearchEmptyQueryReturnsNoHits() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000908")!
    let now = Date.distantPast
    let index = SearchIndex.build(pages: [
        (pageID, "Anything", [
            Block(id: UUID(), content: .paragraph(text: .plain("body")), createdAt: now, updatedAt: now)
        ])
    ])
    precondition(index.search(query: "").isEmpty)
    precondition(index.search(query: "   ").isEmpty)
}

func checkSearchRespectsLimit() {
    let now = Date.distantPast
    var pages: [(id: UUID, title: String, blocks: [Block])] = []
    for i in 0..<10 {
        let id = UUID(uuidString: String(format: "00000000-0000-0000-0000-0000000009%02d", i + 10))!
        pages.append((id, "Hit \(i)", [
            Block(id: UUID(), content: .paragraph(text: .plain("x")), createdAt: now, updatedAt: now)
        ]))
    }
    let hits = SearchIndex.build(pages: pages).search(query: "Hit", limit: 3)
    precondition(hits.count == 3)
}

func checkSearchReindexAndRemovePage() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000930")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000931")!
    let now = Date.distantPast
    var index = SearchIndex.build(pages: [
        (pageID, "Old", [
            Block(id: blockID, content: .paragraph(text: .plain("alpha")), createdAt: now, updatedAt: now)
        ])
    ])
    precondition(index.search(query: "alpha").count == 1)
    index = index.reindex(
        pageID: pageID,
        title: "New",
        blocks: [
            Block(id: blockID, content: .paragraph(text: .plain("beta")), createdAt: now, updatedAt: now)
        ]
    )
    precondition(index.search(query: "alpha").isEmpty)
    precondition(index.search(query: "beta").count == 1)
    precondition(index.search(query: "New").first?.kind == .pageTitle)
    index = index.removePage(pageID)
    precondition(index.search(query: "beta").isEmpty)
}
