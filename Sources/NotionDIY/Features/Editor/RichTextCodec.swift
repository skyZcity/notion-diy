import AppKit
import Foundation
import NotionDIYCore

extension NSAttributedString.Key {
    static let notionDIYMentionPageID = NSAttributedString.Key("NotionDIYMentionPageID")
    static let notionDIYMentionSnapshotTitle = NSAttributedString.Key("NotionDIYMentionSnapshotTitle")
}

enum RichTextCodec {
    private static let codeBackgroundColor = NSColor.quaternaryLabelColor
    private static let mentionBackgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14)
    private static let mentionForegroundColor = NSColor.controlAccentColor
    private static let mentionBrokenBackgroundColor = NSColor.quaternaryLabelColor
    private static let mentionBrokenForegroundColor = NSColor.secondaryLabelColor

    static func displayTitle(for mark: TextMark, in plain: String, liveTitle: String?) -> String {
        guard mark.type == .mention else { return "" }
        let snapshot = substring(from: plain, mark: mark)
        return RichTextEditing.mentionDisplayTitle(
            snapshot: snapshot,
            liveTitle: liveTitle,
            brokenPlaceholder: L10n.tr("editor.mentionBroken")
        )
    }

    static func attributedString(
        from rich: RichText,
        baseFont: NSFont,
        liveTitles: [UUID: String] = [:]
    ) -> NSAttributedString {
        let normalized = RichTextEditing.normalize(rich)
        let snapshots = mentionSnapshots(from: normalized)
        let display = displayRichText(from: normalized, liveTitles: liveTitles)
        let result = NSMutableAttributedString(
            string: display.plain,
            attributes: [.font: baseFont]
        )
        let length = result.length
        var snapshotIndexByPageID: [UUID: Int] = [:]

        for mark in display.marks {
            let range = NSRange(location: mark.start, length: mark.end - mark.start)
            guard range.location >= 0, NSMaxRange(range) <= length else { continue }

            switch mark.type {
            case .bold:
                applyFontTrait(.boldFontMask, in: range, to: result)
            case .italic:
                applyFontTrait(.italicFontMask, in: range, to: result)
            case .code:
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

    static func richText(from attributed: NSAttributedString, preferSnapshots: Bool = false) -> RichText {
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
                return
            }

            if let font = attributes[.font] as? NSFont {
                let traits = font.fontDescriptor.symbolicTraits
                if traits.contains(.bold) {
                    marks.append(TextMark(type: .bold, start: range.location, end: NSMaxRange(range)))
                }
                if traits.contains(.italic) {
                    marks.append(TextMark(type: .italic, start: range.location, end: NSMaxRange(range)))
                }
                if isCodeFont(font, attributes: attributes) {
                    marks.append(TextMark(type: .code, start: range.location, end: NSMaxRange(range)))
                }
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

        let resolvedPlain = preferSnapshots ? plainWithSnapshotTitles(from: attributed) : plain
        return RichTextEditing.normalize(RichText(plain: resolvedPlain, marks: marks))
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

    private static func displayRichText(from rich: RichText, liveTitles: [UUID: String]) -> RichText {
        let mentionMarks = rich.marks
            .filter { $0.type == .mention && $0.pageID != nil }
            .sorted { $0.start > $1.start }

        guard !mentionMarks.isEmpty else { return rich }

        var plain = rich.plain
        var marks = rich.marks

        for mark in mentionMarks {
            guard let pageID = mark.pageID else { continue }
            let snapshot = substring(from: rich.plain, mark: mark)
            let visibleTitle = RichTextEditing.mentionDisplayTitle(
                snapshot: snapshot,
                liveTitle: liveTitles[pageID]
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

    private static func plainWithSnapshotTitles(from attributed: NSAttributedString) -> String {
        var plain = attributed.string
        var mentionRanges: [(range: NSRange, snapshot: String)] = []

        attributed.enumerateAttribute(.notionDIYMentionPageID, in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
            guard value != nil else { return }
            let snapshot = attributed.attribute(.notionDIYMentionSnapshotTitle, at: range.location, effectiveRange: nil) as? String
                ?? (plain as NSString).substring(with: range)
            mentionRanges.append((range, snapshot))
        }

        for entry in mentionRanges.sorted(by: { $0.range.location > $1.range.location }) {
            let nsPlain = plain as NSString
            guard NSMaxRange(entry.range) <= nsPlain.length else { continue }
            plain = nsPlain.replacingCharacters(in: entry.range, with: entry.snapshot)
        }

        return plain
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

    private static func isCodeFont(_ font: NSFont, attributes: [NSAttributedString.Key: Any]) -> Bool {
        if attributes[.backgroundColor] != nil,
           attributes[.notionDIYMentionPageID] == nil
        {
            return true
        }
        return font.fontDescriptor.symbolicTraits.contains(.monoSpace)
    }

    static func typingAttributes(for marks: Set<TextMarkType>, baseFont: NSFont) -> [NSAttributedString.Key: Any] {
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

        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if marks.contains(.code) {
            attributes[.backgroundColor] = codeBackgroundColor
        }
        return attributes
    }
}
