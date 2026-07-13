import Foundation
import NotionDIYCore

func runRichTextChecks() throws {
    checkToggleBoldAddsAndRemovesMark()
    checkToggleItalicOverlapsBold()
    checkSetAndRemoveLink()
    checkValidLinkHrefs()
    checkInvalidLinkHrefs()
    checkNormalizeDropsOutOfBoundsAndMergesAdjacent()
    checkConcatShiftsMarks()
    checkUTF16EmojiBoundary()
    try checkPackageMigratorAcceptsPageSchemaVersions()
    try checkLegacyStringParagraphDecodesAsRichText()
    try checkDecodedParagraphNormalizesOutOfBoundsMarks()
}

func checkToggleBoldAddsAndRemovesMark() {
    var rich = RichText(plain: "Hello", marks: [])
    rich = RichTextEditing.toggle(rich, type: .bold, start: 0, end: 5)
    precondition(rich.marks.count == 1)
    precondition(rich.marks[0].type == .bold && rich.marks[0].start == 0 && rich.marks[0].end == 5)
    rich = RichTextEditing.toggle(rich, type: .bold, start: 0, end: 5)
    precondition(rich.marks.isEmpty)
}

func checkToggleItalicOverlapsBold() {
    var rich = RichText(plain: "Hello", marks: [
        TextMark(type: .bold, start: 0, end: 5, href: nil)
    ])
    rich = RichTextEditing.toggle(rich, type: .italic, start: 1, end: 4)
    precondition(rich.marks.contains { $0.type == .bold && $0.start == 0 && $0.end == 5 })
    precondition(rich.marks.contains { $0.type == .italic && $0.start == 1 && $0.end == 4 })
}

func checkSetAndRemoveLink() {
    var rich = RichText(plain: "Go here", marks: [])
    rich = RichTextEditing.setLink(rich, start: 3, end: 7, href: "https://example.com")
    precondition(rich.marks.contains { $0.type == .link && $0.href == "https://example.com" })
    rich = RichTextEditing.removeLink(rich, start: 3, end: 7)
    precondition(!rich.marks.contains { $0.type == .link })
    precondition(rich.plain == "Go here")
}

func checkValidLinkHrefs() {
    let valid = [
        "https://example.com",
        "http://example.com/path",
        "mailto:user@example.com",
        "example.com",
        "docs.example.com/guide",
        "  https://example.com  "
    ]
    for href in valid {
        precondition(RichTextEditing.isValidLinkHref(href), "Expected valid href: \(href)")
    }
}

func checkInvalidLinkHrefs() {
    let invalid = [
        "",
        "   ",
        "hello",
        "not a url!!!",
        "no-dot-domain"
    ]
    for href in invalid {
        precondition(!RichTextEditing.isValidLinkHref(href), "Expected invalid href: \(href)")
    }

    var rich = RichText(plain: "link me", marks: [])
    rich = RichTextEditing.setLink(rich, start: 0, end: 7, href: "hello")
    precondition(!rich.marks.contains { $0.type == .link }, "setLink must reject invalid href")
}

func checkNormalizeDropsOutOfBoundsAndMergesAdjacent() {
    let raw = RichText(plain: "abcd", marks: [
        TextMark(type: .bold, start: -1, end: 2, href: nil),
        TextMark(type: .bold, start: 2, end: 4, href: nil),
        TextMark(type: .italic, start: 0, end: 0, href: nil),
        TextMark(type: .link, start: 0, end: 2, href: nil)
    ])
    let normalized = RichTextEditing.normalize(raw)
    precondition(!normalized.marks.contains { $0.type == .link && ($0.href == nil || $0.href?.isEmpty == true) })
    precondition(!normalized.marks.contains { $0.start >= $0.end })
    let bolds = normalized.marks.filter { $0.type == .bold }
    precondition(bolds.count == 1)
    precondition(bolds[0].start == 0 && bolds[0].end == 4)
}

func checkConcatShiftsMarks() {
    let left = RichText(plain: "Hi", marks: [TextMark(type: .bold, start: 0, end: 2, href: nil)])
    let right = RichText(plain: "Yo", marks: [TextMark(type: .italic, start: 0, end: 2, href: nil)])
    let joined = RichTextEditing.concat(left, right)
    precondition(joined.plain == "HiYo")
    precondition(joined.marks.contains { $0.type == .bold && $0.start == 0 && $0.end == 2 })
    precondition(joined.marks.contains { $0.type == .italic && $0.start == 2 && $0.end == 4 })
}

func checkUTF16EmojiBoundary() {
    let plain = "🙂a"
    let ns = plain as NSString
    precondition(ns.length == 3)
    var rich = RichText(plain: plain, marks: [])
    rich = RichTextEditing.toggle(rich, type: .bold, start: 2, end: 3)
    precondition(rich.marks[0].start == 2 && rich.marks[0].end == 3)
}

func checkPackageMigratorAcceptsPageSchemaVersions() throws {
    try ProjectPackageMigrator.prepareManifestForOpen(schemaVersion: 1)
    try ProjectPackageMigrator.prepareManifestForOpen(schemaVersion: 2)
    try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 1)
    try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 2)
    try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 3)

    do {
        try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 4)
        throw CheckFailure(description: "Page schema v4 must be rejected")
    } catch ProjectPackageError.schemaUnsupported(let found, let supported) {
        try check(found == 4, "Unsupported page schema found version must be 4")
        try check(supported == PageDocument.currentSchemaVersion, "Supported page schema must be current")
    }

    do {
        try ProjectPackageMigrator.prepareManifestForOpen(schemaVersion: 3)
        throw CheckFailure(description: "Manifest schema v3 must be rejected")
    } catch ProjectPackageError.schemaUnsupported(let found, let supported) {
        try check(found == 3, "Unsupported manifest schema found version must be 3")
        try check(supported == ProjectManifest.currentSchemaVersion, "Supported manifest schema must be current")
    }
}

func checkLegacyStringParagraphDecodesAsRichText() throws {
    let pageID = fixedUUID("00000000-0000-0000-0000-000000000701")
    let blockID = fixedUUID("00000000-0000-0000-0000-000000000702")
    let legacyJSON = """
    {
      "schemaVersion": 1,
      "pageID": "\(pageID.uuidString)",
      "contentVersion": 1,
      "blocks": [
        {
          "id": "\(blockID.uuidString)",
          "content": {
            "paragraph": {
              "text": "Legacy plain text"
            }
          },
          "children": [],
          "createdAt": "2024-11-14T22:13:20Z",
          "updatedAt": "2024-11-14T22:13:20Z"
        }
      ],
      "undoStack": []
    }
    """

    let document = try JSONDecoder.projectDecoder.decode(
        PageDocument.self,
        from: Data(legacyJSON.utf8)
    )
    try check(document.schemaVersion == 1, "Legacy JSON should decode with schema v1")
    try check(document.blocks.count == 1, "Legacy page should decode one block")
    try check(
        document.blocks[0].content == .paragraph(text: .plain("Legacy plain text")),
        "Legacy string paragraph text should decode as RichText.plain"
    )
    try check(document.blocks[0].content.plainString == "Legacy plain text", "plainString should expose legacy text")

    let blockJSON = """
    {
      "id": "\(blockID.uuidString)",
      "content": {
        "quote": {
          "text": "Still a string"
        }
      },
      "children": [],
      "createdAt": "2024-11-14T22:13:20Z",
      "updatedAt": "2024-11-14T22:13:20Z"
    }
    """
    let block = try JSONDecoder.projectDecoder.decode(Block.self, from: Data(blockJSON.utf8))
    try check(block.content == .quote(text: .plain("Still a string")), "Legacy quote text should decode as RichText")
    try check(block.content.supportsInlineRichText, "Quote blocks should support inline rich text")
}

func checkDecodedParagraphNormalizesOutOfBoundsMarks() throws {
    let blockID = fixedUUID("00000000-0000-0000-0000-000000000703")
    let blockJSON = """
    {
      "id": "\(blockID.uuidString)",
      "content": {
        "paragraph": {
          "text": {
            "plain": "abcd",
            "marks": [
              {"type": "bold", "start": -1, "end": 2},
              {"type": "italic", "start": 0, "end": 0},
              {"type": "bold", "start": 2, "end": 100},
              {"type": "link", "start": 0, "end": 2}
            ]
          }
        }
      },
      "children": [],
      "createdAt": "2024-11-14T22:13:20Z",
      "updatedAt": "2024-11-14T22:13:20Z"
    }
    """

    let block = try JSONDecoder.projectDecoder.decode(Block.self, from: Data(blockJSON.utf8))
    guard case .paragraph(let text) = block.content else {
        throw CheckFailure(description: "Expected paragraph block content")
    }

    let expected = RichTextEditing.normalize(
        RichText(plain: "abcd", marks: [
            TextMark(type: .bold, start: -1, end: 2, href: nil),
            TextMark(type: .italic, start: 0, end: 0, href: nil),
            TextMark(type: .bold, start: 2, end: 100, href: nil),
            TextMark(type: .link, start: 0, end: 2, href: nil)
        ])
    )
    try check(text == expected, "Decoded paragraph marks should be normalized")
    try check(!text.marks.contains { $0.start >= $0.end }, "Normalized marks must not include empty ranges")
    try check(!text.marks.contains { $0.type == .link }, "Link marks without href should be dropped on decode")
    let bolds = text.marks.filter { $0.type == .bold }
    try check(bolds.count == 1, "Adjacent bold marks should merge after normalization")
    try check(bolds[0].start == 0 && bolds[0].end == 4, "Cropped bold marks should span full plain text")
}