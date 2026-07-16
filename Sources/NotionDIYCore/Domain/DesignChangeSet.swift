import Foundation

public struct DesignChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var document: DesignDocument

    public init(pageID: UUID, document: DesignDocument) {
        self.pageID = pageID
        self.document = document
    }
}
