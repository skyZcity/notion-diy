import AppKit
import Foundation
import NotionDIYCore

private let brokenMentionPlaceholder = "未知页面"

public func runRichTextCodecChecks() {
    checkMentionCodecRoundTripPreservesMarkAndSnapshotPlain()
    checkMentionCodecInactiveMentionKeepsSnapshotPlain()
    checkMentionCodecBrokenPlaceholderWhenSnapshotMissing()
}

private func checkMentionCodecRoundTripPreservesMarkAndSnapshotPlain() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000901")!
    let rich = RichTextEditing.insertMention(
        RichText.plain("See "),
        at: 4,
        pageID: pageID,
        title: "Old Title"
    )
    let liveTitles = [pageID: "Renamed Page"]
    let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    let encoded = RichTextCodec.attributedString(
        from: rich,
        baseFont: font,
        liveTitles: liveTitles,
        brokenMentionPlaceholder: brokenMentionPlaceholder
    )

    precondition(encoded.string == "See Renamed Page")

    let decoded = RichTextCodec.richText(from: encoded)
    precondition(decoded.marks.contains { $0.type == .mention && $0.pageID == pageID })
    precondition(decoded.plain == "See Renamed Page")

    let snapshotDecoded = RichTextCodec.richText(from: encoded, preferSnapshots: true)
    precondition(snapshotDecoded.plain == rich.plain)
    precondition(snapshotDecoded == rich)
}

private func checkMentionCodecInactiveMentionKeepsSnapshotPlain() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000902")!
    let rich = RichTextEditing.insertMention(
        RichText.plain("See "),
        at: 4,
        pageID: pageID,
        title: "Trashed Page"
    )
    let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    let encoded = RichTextCodec.attributedString(
        from: rich,
        baseFont: font,
        liveTitles: [:],
        brokenMentionPlaceholder: brokenMentionPlaceholder
    )

    precondition(encoded.string == "See Trashed Page")

    let attrs = encoded.attributes(at: 4, effectiveRange: nil)
    precondition(attrs[.notionDIYMentionPageID] as? String == pageID.uuidString)
    precondition(attrs[.notionDIYMentionSnapshotTitle] as? String == "Trashed Page")
    precondition(attrs[.foregroundColor] != nil)
    precondition(attrs[.backgroundColor] != nil)

    let snapshotDecoded = RichTextCodec.richText(from: encoded, preferSnapshots: true)
    precondition(snapshotDecoded == rich)
}

private func checkMentionCodecBrokenPlaceholderWhenSnapshotMissing() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000903")!
    let rich = RichText(
        plain: "See \(brokenMentionPlaceholder)",
        marks: [
            TextMark(
                type: .mention,
                start: 4,
                end: 4 + (brokenMentionPlaceholder as NSString).length,
                href: nil,
                pageID: pageID
            )
        ]
    )
    let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    let encoded = RichTextCodec.attributedString(
        from: rich,
        baseFont: font,
        liveTitles: [:],
        brokenMentionPlaceholder: brokenMentionPlaceholder
    )
    precondition(encoded.string == "See \(brokenMentionPlaceholder)")
}
