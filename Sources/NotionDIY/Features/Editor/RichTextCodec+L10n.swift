import AppKit
import NotionDIYCore
import NotionDIYEditor

extension RichTextCodec {
    static func attributedString(
        from rich: RichText,
        baseFont: NSFont,
        liveTitles: [UUID: String] = [:]
    ) -> NSAttributedString {
        attributedString(
            from: rich,
            baseFont: baseFont,
            liveTitles: liveTitles,
            brokenMentionPlaceholder: L10n.tr("editor.mentionBroken")
        )
    }

    static func displayTitle(for mark: TextMark, in plain: String, liveTitle: String?) -> String {
        displayTitle(
            for: mark,
            in: plain,
            liveTitle: liveTitle,
            brokenMentionPlaceholder: L10n.tr("editor.mentionBroken")
        )
    }
}
