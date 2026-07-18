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

public struct DesignNumberToken: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var name: String
    public var value: Double

    public init(id: UUID = UUID(), name: String, value: Double) {
        self.id = id
        self.name = name
        self.value = value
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

    public static func resolveNumber(
        _ reference: String?,
        tokens: [DesignNumberToken]
    ) -> Double? {
        guard let reference else { return nil }
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = tokenName(fromReference: trimmed) else { return nil }
        return tokens.first { $0.name == name }?.value
    }

    /// Returns a document copy whose node fills and numeric token refs are concrete values.
    public static func resolvedDocument(_ document: DesignDocument) -> DesignDocument {
        var copy = document
        copy.root = resolveNode(
            document.root,
            colorTokens: document.tokens,
            numberTokens: document.numberTokens
        )
        return copy
    }

    private static func resolveNode(
        _ node: DesignNode,
        colorTokens: [DesignToken],
        numberTokens: [DesignNumberToken]
    ) -> DesignNode {
        var next = node
        next.fill = resolveColor(node.fill, tokens: colorTokens)
        next.hoverFill = resolveColor(node.hoverFill, tokens: colorTokens)
        next.pressFill = resolveColor(node.pressFill, tokens: colorTokens)
        next.stroke = resolveColor(node.stroke, tokens: colorTokens)
        if let value = resolveNumber(node.xToken, tokens: numberTokens) {
            next.x = value
        }
        if let value = resolveNumber(node.yToken, tokens: numberTokens) {
            next.y = value
        }
        if let value = resolveNumber(node.widthToken, tokens: numberTokens) {
            next.width = value
        }
        if let value = resolveNumber(node.heightToken, tokens: numberTokens) {
            next.height = value
        }
        if let value = resolveNumber(node.fontSizeToken, tokens: numberTokens) {
            next.fontSize = value
        }
        if let value = resolveNumber(node.cornerRadiusToken, tokens: numberTokens) {
            next.cornerRadius = value
        }
        // Clear refs after applying so export JSON stays renderer-friendly.
        next.xToken = nil
        next.yToken = nil
        next.widthToken = nil
        next.heightToken = nil
        next.fontSizeToken = nil
        next.cornerRadiusToken = nil
        next.children = node.children.map {
            resolveNode($0, colorTokens: colorTokens, numberTokens: numberTokens)
        }
        return next
    }
}
