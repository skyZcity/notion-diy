import Foundation

public enum RichTextEditing {
    public static func normalize(_ rich: RichText) -> RichText {
        let limit = rich.utf16Count
        var cleaned: [TextMark] = []

        for mark in rich.marks {
            let clampedStart = max(0, min(mark.start, limit))
            let clampedEnd = max(0, min(mark.end, limit))
            guard clampedStart < clampedEnd else { continue }

            if mark.type == .link {
                guard let href = mark.href, !href.isEmpty else { continue }
                cleaned.append(TextMark(type: .link, start: clampedStart, end: clampedEnd, href: href))
            } else {
                cleaned.append(TextMark(type: mark.type, start: clampedStart, end: clampedEnd, href: nil))
            }
        }

        var merged: [TextMark] = []
        for mark in cleaned.sorted(by: { lhs, rhs in
            if lhs.type != rhs.type { return lhs.type.rawValue < rhs.type.rawValue }
            if lhs.href != rhs.href { return (lhs.href ?? "") < (rhs.href ?? "") }
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }) {
            if let last = merged.last,
               last.type == mark.type,
               last.href == mark.href,
               mark.start <= last.end {
                merged[merged.count - 1].end = max(last.end, mark.end)
            } else {
                merged.append(mark)
            }
        }

        return RichText(plain: rich.plain, marks: merged)
    }

    public static func toggle(_ rich: RichText, type: TextMarkType, start: Int, end: Int) -> RichText {
        guard type != .link else { return normalize(rich) }
        guard start < end else { return normalize(rich) }

        let clampedStart = max(0, min(start, rich.utf16Count))
        let clampedEnd = max(0, min(end, rich.utf16Count))
        guard clampedStart < clampedEnd else { return normalize(rich) }

        let sameTypeMarks = rich.marks.filter { $0.type == type }
        let fullyCovered = isRangeFullyCovered(
            marks: sameTypeMarks,
            start: clampedStart,
            end: clampedEnd
        )

        var updatedMarks = rich.marks.filter { $0.type != type }
        let typeMarks: [TextMark]
        if fullyCovered {
            typeMarks = subtractRange(from: sameTypeMarks, start: clampedStart, end: clampedEnd)
        } else {
            var withAddition = sameTypeMarks
            withAddition.append(TextMark(type: type, start: clampedStart, end: clampedEnd, href: nil))
            typeMarks = mergeIntervals(withAddition)
        }
        updatedMarks.append(contentsOf: typeMarks)

        return normalize(RichText(plain: rich.plain, marks: updatedMarks))
    }

    public static func setLink(_ rich: RichText, start: Int, end: Int, href: String) -> RichText {
        guard start < end, isValidLinkHref(href) else { return normalize(rich) }

        let clampedStart = max(0, min(start, rich.utf16Count))
        let clampedEnd = max(0, min(end, rich.utf16Count))
        guard clampedStart < clampedEnd else { return normalize(rich) }

        var marks = rich.marks.filter { !($0.type == .link && rangesOverlap($0.start, $0.end, clampedStart, clampedEnd)) }
        marks.append(TextMark(type: .link, start: clampedStart, end: clampedEnd, href: href))
        return normalize(RichText(plain: rich.plain, marks: marks))
    }

    public static func removeLink(_ rich: RichText, start: Int, end: Int) -> RichText {
        guard start < end else { return normalize(rich) }

        let clampedStart = max(0, min(start, rich.utf16Count))
        let clampedEnd = max(0, min(end, rich.utf16Count))
        guard clampedStart < clampedEnd else { return normalize(rich) }

        var updated: [TextMark] = []
        for mark in rich.marks {
            if mark.type != .link {
                updated.append(mark)
                continue
            }
            if !rangesOverlap(mark.start, mark.end, clampedStart, clampedEnd) {
                updated.append(mark)
                continue
            }
            updated.append(contentsOf: subtractRange(from: [mark], start: clampedStart, end: clampedEnd))
        }

        return normalize(RichText(plain: rich.plain, marks: updated))
    }

    public static func concat(_ left: RichText, _ right: RichText) -> RichText {
        let offset = left.utf16Count
        let shiftedRight = right.marks.map { mark in
            TextMark(type: mark.type, start: mark.start + offset, end: mark.end + offset, href: mark.href)
        }
        return normalize(RichText(plain: left.plain + right.plain, marks: left.marks + shiftedRight))
    }

    public static func isValidLinkHref(_ href: String) -> Bool {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mailto:") {
            return true
        }

        let domainPattern = #"^[^\s]+\.[^\s]+(/[^\s]*)?$"#
        return trimmed.range(of: domainPattern, options: .regularExpression) != nil
    }

    private static func isRangeFullyCovered(marks: [TextMark], start: Int, end: Int) -> Bool {
        var position = start
        for mark in mergeIntervals(marks) {
            if mark.end <= position { continue }
            if mark.start > position { return false }
            position = max(position, mark.end)
            if position >= end { return true }
        }
        return position >= end
    }

    private static func mergeIntervals(_ marks: [TextMark]) -> [TextMark] {
        guard !marks.isEmpty else { return [] }
        let sorted = marks.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }
        var merged: [TextMark] = [sorted[0]]
        for mark in sorted.dropFirst() {
            var last = merged[merged.count - 1]
            if mark.start <= last.end {
                last.end = max(last.end, mark.end)
                merged[merged.count - 1] = last
            } else {
                merged.append(mark)
            }
        }
        return merged
    }

    private static func subtractRange(from marks: [TextMark], start: Int, end: Int) -> [TextMark] {
        var result: [TextMark] = []
        for mark in marks {
            if mark.end <= start || mark.start >= end {
                result.append(mark)
                continue
            }
            if mark.start < start {
                result.append(TextMark(type: mark.type, start: mark.start, end: start, href: mark.href))
            }
            if mark.end > end {
                result.append(TextMark(type: mark.type, start: end, end: mark.end, href: mark.href))
            }
        }
        return result
    }

    private static func rangesOverlap(_ startA: Int, _ endA: Int, _ startB: Int, _ endB: Int) -> Bool {
        startA < endB && startB < endA
    }
}
