import Foundation

public struct RichText: Codable, Equatable, Sendable {
    public var plain: String
    public var marks: [TextMark]

    public init(plain: String, marks: [TextMark] = []) {
        self.plain = plain
        self.marks = marks
    }

    public var utf16Count: Int { (plain as NSString).length }

    public static func plain(_ string: String) -> RichText {
        RichText(plain: string, marks: [])
    }
}

public enum TextMarkType: String, Codable, Equatable, Sendable, CaseIterable {
    case bold, italic, code, link, mention
}

public struct TextMark: Codable, Equatable, Sendable {
    public var type: TextMarkType
    public var start: Int
    public var end: Int
    public var href: String?
    public var pageID: UUID?

    public init(type: TextMarkType, start: Int, end: Int, href: String? = nil, pageID: UUID? = nil) {
        self.type = type
        self.start = start
        self.end = end
        self.href = href
        self.pageID = pageID
    }
}
