import Foundation
import NotionDIYCore

func runRichTextChecks() throws {
    checkToggleBoldAddsAndRemovesMark()
    checkToggleItalicOverlapsBold()
    checkSetAndRemoveLink()
    checkNormalizeDropsOutOfBoundsAndMergesAdjacent()
    checkConcatShiftsMarks()
    checkUTF16EmojiBoundary()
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
