import AppKit
import Foundation
import NotionDIYCore

public extension NSAttributedString.Key {
    static let notionDIYMentionPageID = NSAttributedString.Key("NotionDIYMentionPageID")
    static let notionDIYMentionSnapshotTitle = NSAttributedString.Key("NotionDIYMentionSnapshotTitle")
    static let notionDIYBold = NSAttributedString.Key("NotionDIYBold")
    static let notionDIYItalic = NSAttributedString.Key("NotionDIYItalic")
    static let notionDIYCode = NSAttributedString.Key("NotionDIYCode")
}

public enum RichTextCodec {
    private static let codeBackgroundColor = NSColor.quaternaryLabelColor
    private static let mentionBackgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14)
    private static let mentionForegroundColor = NSColor.controlAccentColor
    private static let mentionBrokenBackgroundColor = NSColor.quaternaryLabelColor
    private static let mentionBrokenForegroundColor = NSColor.secondaryLabelColor

    public static func displayTitle(
        for mark: TextMark,
        in plain: String,
        liveTitle: String?,
        brokenMentionPlaceholder: String
    ) -> String {
        guard mark.type == .mention else { return "" }
        let snapshot = substring(from: plain, mark: mark)
        return RichTextEditing.mentionDisplayTitle(
            snapshot: snapshot,
            liveTitle: liveTitle,
            brokenPlaceholder: brokenMentionPlaceholder
        )
    }

    public static func attributedString(
        from rich: RichText,
        baseFont: NSFont,
        liveTitles: [UUID: String] = [:],
        brokenMentionPlaceholder: String
    ) -> NSAttributedString {
        let normalized = RichTextEditing.normalize(rich)
        let snapshots = mentionSnapshots(from: normalized)
        let display = displayRichText(
            from: normalized,
            liveTitles: liveTitles,
            brokenMentionPlaceholder: brokenMentionPlaceholder
        )
        let result = NSMutableAttributedString(
            string: display.plain,
            attributes: [
                .font: baseFont,
                .foregroundColor: NSColor.labelColor
            ]
        )
        let length = result.length
        var snapshotIndexByPageID: [UUID: Int] = [:]

        for mark in display.marks {
            let range = NSRange(location: mark.start, length: mark.end - mark.start)
            guard range.location >= 0, NSMaxRange(range) <= length else { continue }

            switch mark.type {
            case .bold:
                result.addAttribute(.notionDIYBold, value: true, range: range)
                applyFontTrait(.boldFontMask, in: range, to: result)
            case .italic:
                result.addAttribute(.notionDIYItalic, value: true, range: range)
                applyFontTrait(.italicFontMask, in: range, to: result)
            case .code:
                result.addAttribute(.notionDIYCode, value: true, range: range)
                let codeFont = NSFont.monospacedSystemFont(ofSize: baseFont.pointSize, weight: .regular)
                result.addAttribute(.font, value: codeFont, range: range)
                result.addAttribute(.backgroundColor, value: codeBackgroundColor, range: range)
            case .link:
                guard let href = mark.href, let url = URL(string: href) ?? URL(string: "https://\(href)") else {
                    continue
                }
                result.addAttribute(.link, value: url, range: range)
            case .mention:
                guard let pageID = mark.pageID else { continue }
                let snapshot = nextSnapshot(for: pageID, in: snapshots, index: &snapshotIndexByPageID)
                    ?? substring(from: display.plain, mark: mark)
                let isBroken = liveTitles[pageID] == nil
                result.addAttribute(.notionDIYMentionPageID, value: pageID.uuidString, range: range)
                result.addAttribute(.notionDIYMentionSnapshotTitle, value: snapshot, range: range)
                result.addAttribute(
                    .backgroundColor,
                    value: isBroken ? mentionBrokenBackgroundColor : mentionBackgroundColor,
                    range: range
                )
                result.addAttribute(
                    .foregroundColor,
                    value: isBroken ? mentionBrokenForegroundColor : mentionForegroundColor,
                    range: range
                )
            }
        }

        return result
    }

    public static func richText(from attributed: NSAttributedString, preferSnapshots: Bool = false) -> RichText {
        let plain = attributed.string
        let length = (plain as NSString).length
        guard length > 0 else {
            return RichText.plain(plain)
        }

        var marks: [TextMark] = []
        let fullRange = NSRange(location: 0, length: length)

        attributed.enumerateAttributes(in: fullRange) { attributes, range, _ in
            if let pageIDString = attributes[.notionDIYMentionPageID] as? String,
               let pageID = UUID(uuidString: pageIDString)
            {
                marks.append(
                    TextMark(type: .mention, start: range.location, end: NSMaxRange(range), href: nil, pageID: pageID)
                )
            }

            if attributes[.notionDIYBold] as? Bool == true {
                marks.append(TextMark(type: .bold, start: range.location, end: NSMaxRange(range)))
            }
            if attributes[.notionDIYItalic] as? Bool == true {
                marks.append(TextMark(type: .italic, start: range.location, end: NSMaxRange(range)))
            }
            if attributes[.notionDIYCode] as? Bool == true {
                marks.append(TextMark(type: .code, start: range.location, end: NSMaxRange(range)))
            }

            if let link = attributes[.link] {
                let href: String
                if let url = link as? URL {
                    href = url.absoluteString
                } else if let string = link as? String {
                    href = string
                } else {
                    return
                }
                marks.append(
                    TextMark(type: .link, start: range.location, end: NSMaxRange(range), href: href)
                )
            }
        }

        let resolvedPlain: String
        let resolvedMarks: [TextMark]
        if preferSnapshots {
            (resolvedPlain, resolvedMarks) = plainAndMarksWithSnapshotTitles(from: attributed, marks: marks)
        } else {
            resolvedPlain = plain
            resolvedMarks = marks
        }
        return RichTextEditing.normalize(RichText(plain: resolvedPlain, marks: resolvedMarks))
    }

    public static func semanticallyMatches(
        _ attributed: NSAttributedString,
        target: RichText
    ) -> Bool {
        richText(from: attributed, preferSnapshots: true)
            == RichTextEditing.normalize(target)
    }

    private static func mentionSnapshots(from rich: RichText) -> [UUID: [String]] {
        var snapshots: [UUID: [String]] = [:]
        for mark in rich.marks where mark.type == .mention {
            guard let pageID = mark.pageID else { continue }
            snapshots[pageID, default: []].append(substring(from: rich.plain, mark: mark))
        }
        return snapshots
    }

    private static func nextSnapshot(
        for pageID: UUID,
        in snapshots: [UUID: [String]],
        index: inout [UUID: Int]
    ) -> String? {
        let nextIndex = index[pageID, default: 0]
        guard let titles = snapshots[pageID], nextIndex < titles.count else { return nil }
        index[pageID] = nextIndex + 1
        return titles[nextIndex]
    }

    private static func displayRichText(
        from rich: RichText,
        liveTitles: [UUID: String],
        brokenMentionPlaceholder: String
    ) -> RichText {
        let mentionMarks = rich.marks
            .filter { $0.type == .mention && $0.pageID != nil }
            .sorted { $0.start > $1.start }

        guard !mentionMarks.isEmpty else { return rich }

        var plain = rich.plain
        var marks = rich.marks

        for mark in mentionMarks {
            guard let pageID = mark.pageID else { continue }
            let snapshot = substring(from: rich.plain, mark: mark)
            let visibleTitle = displayTitle(
                for: mark,
                in: rich.plain,
                liveTitle: liveTitles[pageID],
                brokenMentionPlaceholder: brokenMentionPlaceholder
            )
            guard visibleTitle != snapshot else { continue }

            let range = NSRange(location: mark.start, length: mark.end - mark.start)
            let nsPlain = plain as NSString
            guard NSMaxRange(range) <= nsPlain.length else { continue }

            plain = nsPlain.replacingCharacters(in: range, with: visibleTitle)
            marks = marks.map {
                shiftMark($0, at: mark.start, oldLength: range.length, newLength: (visibleTitle as NSString).length)
            }
        }

        return RichTextEditing.normalize(RichText(plain: plain, marks: marks))
    }

    private static func plainAndMarksWithSnapshotTitles(
        from attributed: NSAttributedString,
        marks: [TextMark]
    ) -> (plain: String, marks: [TextMark]) {
        var plain = attributed.string
        struct Replacement {
            let location: Int
            let displayLength: Int
            let snapshot: String
        }

        var replacements: [Replacement] = []
        attributed.enumerateAttribute(
            .notionDIYMentionPageID,
            in: NSRange(location: 0, length: attributed.length)
        ) { value, range, _ in
            guard value != nil else { return }
            let visible = (plain as NSString).substring(with: range)
            let snapshot = attributed.attribute(
                .notionDIYMentionSnapshotTitle,
                at: range.location,
                effectiveRange: nil
            ) as? String ?? visible
            guard snapshot != visible else { return }
            replacements.append(
                Replacement(location: range.location, displayLength: range.length, snapshot: snapshot)
            )
        }

        guard !replacements.isEmpty else { return (plain, marks) }

        var updatedMarks = marks
        for replacement in replacements.sorted(by: { $0.location > $1.location }) {
            let range = NSRange(location: replacement.location, length: replacement.displayLength)
            let nsPlain = plain as NSString
            guard NSMaxRange(range) <= nsPlain.length else { continue }
            plain = nsPlain.replacingCharacters(in: range, with: replacement.snapshot)
            let newLength = (replacement.snapshot as NSString).length
            updatedMarks = updatedMarks.map {
                shiftMark($0, at: replacement.location, oldLength: replacement.displayLength, newLength: newLength)
            }
        }

        return (plain, updatedMarks)
    }

    private static func shiftMark(
        _ mark: TextMark,
        at location: Int,
        oldLength: Int,
        newLength: Int
    ) -> TextMark {
        let delta = newLength - oldLength
        guard delta != 0 else { return mark }

        var updated = mark
        if mark.start >= location + oldLength {
            updated.start += delta
            updated.end += delta
        } else if mark.type == .mention && mark.start == location && mark.end == location + oldLength {
            updated.end = mark.start + newLength
        } else if mark.end <= location {
            return mark
        } else if mark.start <= location && mark.end >= location + oldLength {
            updated.end += delta
        }
        return updated
    }

    private static func substring(from plain: String, mark: TextMark) -> String {
        let nsPlain = plain as NSString
        let range = NSRange(location: mark.start, length: mark.end - mark.start)
        guard range.location >= 0, NSMaxRange(range) <= nsPlain.length else { return "" }
        return nsPlain.substring(with: range)
    }

    private static func applyFontTrait(
        _ trait: NSFontTraitMask,
        in range: NSRange,
        to result: NSMutableAttributedString
    ) {
        result.enumerateAttribute(.font, in: range) { value, subrange, _ in
            let current = (value as? NSFont) ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
            let updated = NSFontManager.shared.convert(current, toHaveTrait: trait)
            result.addAttribute(.font, value: updated, range: subrange)
        }
    }

    public static func typingAttributes(for marks: Set<TextMarkType>, baseFont: NSFont) -> [NSAttributedString.Key: Any] {
        var font = baseFont
        if marks.contains(.bold) {
            font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        }
        if marks.contains(.italic) {
            font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        }
        if marks.contains(.code) {
            font = NSFont.monospacedSystemFont(ofSize: baseFont.pointSize, weight: .regular)
        }

        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]
        if marks.contains(.bold) {
            attributes[.notionDIYBold] = true
        }
        if marks.contains(.italic) {
            attributes[.notionDIYItalic] = true
        }
        if marks.contains(.code) {
            attributes[.notionDIYCode] = true
            attributes[.backgroundColor] = codeBackgroundColor
        }
        return attributes
    }
}
