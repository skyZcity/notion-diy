import Foundation

public enum PageDesignKind: String, Codable, Equatable, Sendable {
    case none
    case structured
    case html
}

public struct DesignHTMLDocument: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: UUID
    public var pageID: UUID
    public var name: String
    public var html: String

    public init(
        schemaVersion: Int = DesignHTMLDocument.currentSchemaVersion,
        id: UUID,
        pageID: UUID,
        name: String,
        html: String
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.pageID = pageID
        self.name = name
        self.html = html
    }
}
