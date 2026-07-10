import AppKit
import Foundation
import NotionDIYCore

enum RichTextCodec {
    private static let codeBackgroundColor = NSColor.quaternaryLabelColor

    static func attributedString(from rich: RichText, baseFont: NSFont) -> NSAttributedString {
        let normalized = RichTextEditing.normalize(rich)
        let result = NSMutableAttributedString(
            string: normalized.plain,
            attributes: [.font: baseFont]
        )
        let length = result.length

        for mark in normalized.marks {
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
                continue
            }
        }

        return result
    }

    static func richText(from attributed: NSAttributedString) -> RichText {
        let plain = attributed.string
        let length = (plain as NSString).length
        guard length > 0 else {
            return RichText.plain(plain)
        }

        var marks: [TextMark] = []
        let fullRange = NSRange(location: 0, length: length)

        attributed.enumerateAttributes(in: fullRange) { attributes, range, _ in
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

        return RichTextEditing.normalize(RichText(plain: plain, marks: marks))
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
        if attributes[.backgroundColor] != nil {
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
