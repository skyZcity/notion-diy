import Foundation

public struct DesignToken: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var name: String
    /// Color value as `#RRGGBB` or `#RGB`.
    public var color: String

    public init(id: UUID = UUID(), name: String, color: String) {
        self.id = id
        self.name = name
        self.color = color
    }
}

public enum DesignTokenResolver {
    public static let referencePrefix = "$"

    public static func isTokenReference(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix(referencePrefix) && trimmed.count > 1
    }

    public static func tokenName(fromReference value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isTokenReference(trimmed) else { return nil }
        return String(trimmed.dropFirst())
    }

    public static func resolveColor(
        _ value: String?,
        tokens: [DesignToken]
    ) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = tokenName(fromReference: trimmed) else {
            return trimmed.isEmpty ? nil : trimmed
        }
        return tokens.first { $0.name == name }?.color ?? trimmed
    }

    /// Returns a document copy whose node fills are concrete colors (token refs expanded).
    public static func resolvedDocument(_ document: DesignDocument) -> DesignDocument {
        var copy = document
        copy.root = resolveNode(document.root, tokens: document.tokens)
        return copy
    }

    private static func resolveNode(_ node: DesignNode, tokens: [DesignToken]) -> DesignNode {
        var next = node
        next.fill = resolveColor(node.fill, tokens: tokens)
        next.children = node.children.map { resolveNode($0, tokens: tokens) }
        return next
    }
}
