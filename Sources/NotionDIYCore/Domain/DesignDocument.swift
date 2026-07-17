import Foundation

public enum DesignNodeType: String, Codable, Equatable, Sendable {
    case frame
    case text
    case rect
}

public struct DesignNode: Equatable, Sendable, Codable {
    public var id: UUID
    public var type: DesignNodeType
    public var name: String?
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var text: String?
    public var fontSize: Double?
    /// Literal `#hex` or token reference like `$accent`.
    public var fill: String?
    public var cornerRadius: Double?
    public var linkURL: String?
    public var linkPageID: UUID?
    public var children: [DesignNode]

    public init(
        id: UUID,
        type: DesignNodeType,
        name: String? = nil,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        text: String? = nil,
        fontSize: Double? = nil,
        fill: String? = nil,
        cornerRadius: Double? = nil,
        linkURL: String? = nil,
        linkPageID: UUID? = nil,
        children: [DesignNode] = []
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.text = text
        self.fontSize = fontSize
        self.fill = fill
        self.cornerRadius = cornerRadius
        self.linkURL = linkURL
        self.linkPageID = linkPageID
        self.children = children
    }

    /// Trimmed link URL when safe to open (http/https or `#` anchor only).
    public var effectiveLinkURL: String? {
        guard let raw = linkURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else {
            return nil
        }
        let lower = raw.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return raw
        }
        if raw.hasPrefix("#") {
            return raw
        }
        return nil
    }
}

public enum DesignValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case rootMustBeFrame
    case duplicateID(UUID)
    case duplicateTokenName(String)
    case emptyTokenName
    case emptyTokenColor
}

public struct DesignDocument: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 4

    public var schemaVersion: Int
    public var id: UUID
    public var pageID: UUID
    public var name: String
    public var tokens: [DesignToken]
    public var root: DesignNode

    public init(
        schemaVersion: Int = DesignDocument.currentSchemaVersion,
        id: UUID,
        pageID: UUID,
        name: String,
        tokens: [DesignToken] = [],
        root: DesignNode
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.pageID = pageID
        self.name = name
        self.tokens = tokens
        self.root = root
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, pageID, name, tokens, root
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(UUID.self, forKey: .id)
        pageID = try container.decode(UUID.self, forKey: .pageID)
        name = try container.decode(String.self, forKey: .name)
        tokens = try container.decodeIfPresent([DesignToken].self, forKey: .tokens) ?? []
        root = try container.decode(DesignNode.self, forKey: .root)
    }

    public func validate() -> Result<Void, DesignValidationError> {
        guard (1...Self.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        guard root.type == .frame else {
            return .failure(.rootMustBeFrame)
        }

        var seenTokenNames = Set<String>()
        for token in tokens {
            let name = token.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return .failure(.emptyTokenName)
            }
            let color = token.color.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !color.isEmpty else {
                return .failure(.emptyTokenColor)
            }
            if !seenTokenNames.insert(name).inserted {
                return .failure(.duplicateTokenName(name))
            }
        }

        var seen = Set<UUID>()

        func walk(_ node: DesignNode) -> DesignValidationError? {
            guard seen.insert(node.id).inserted else {
                return .duplicateID(node.id)
            }
            for child in node.children {
                if let error = walk(child) {
                    return error
                }
            }
            return nil
        }

        if let error = walk(root) {
            return .failure(error)
        }
        return .success(())
    }

    public static func sample(pageID: UUID, name: String) -> DesignDocument {
        let titleText = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Sample" : name
        let surface = DesignToken(name: "surface", color: "#F5F5F5")
        let accent = DesignToken(name: "accent", color: "#2563EB")
        return DesignDocument(
            id: UUID(),
            pageID: pageID,
            name: name,
            tokens: [surface, accent],
            root: DesignNode(
                id: UUID(),
                type: .frame,
                name: "Screen",
                x: 0,
                y: 0,
                width: 390,
                height: 844,
                fill: "$surface",
                children: [
                    DesignNode(
                        id: UUID(),
                        type: .text,
                        name: "Title",
                        x: 24,
                        y: 80,
                        width: 342,
                        height: 40,
                        text: titleText,
                        fontSize: 28
                    ),
                    DesignNode(
                        id: UUID(),
                        type: .rect,
                        name: "Button",
                        x: 24,
                        y: 200,
                        width: 342,
                        height: 48,
                        fill: "$accent",
                        cornerRadius: 8,
                        linkURL: "https://example.com"
                    )
                ]
            )
        )
    }
}
