import Foundation

public enum DesignNodeType: String, Codable, Equatable, Sendable {
    case frame
    case text
    case rect
    case instance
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
    /// Required when `type == .instance`.
    public var componentID: UUID?
    /// Optional variant within the referenced component; nil uses the component default `root`.
    public var variantID: UUID?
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
        componentID: UUID? = nil,
        variantID: UUID? = nil,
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
        self.componentID = componentID
        self.variantID = variantID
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
    case duplicateComponentName(String)
    case emptyComponentName
    case componentRootMustBeFrame(UUID)
    case instanceMissingComponentID(UUID)
    case unknownComponent(UUID)
    case componentCycle(UUID)
    case emptyVariantName
    case duplicateVariantName(String)
    case variantRootMustBeFrame(UUID)
    case unknownVariant(UUID)
}

public struct DesignDocument: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 6

    public var schemaVersion: Int
    public var id: UUID
    public var pageID: UUID
    public var name: String
    public var tokens: [DesignToken]
    public var components: [DesignComponent]
    public var root: DesignNode

    public init(
        schemaVersion: Int = DesignDocument.currentSchemaVersion,
        id: UUID,
        pageID: UUID,
        name: String,
        tokens: [DesignToken] = [],
        components: [DesignComponent] = [],
        root: DesignNode
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.pageID = pageID
        self.name = name
        self.tokens = tokens
        self.components = components
        self.root = root
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, pageID, name, tokens, components, root
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(UUID.self, forKey: .id)
        pageID = try container.decode(UUID.self, forKey: .pageID)
        name = try container.decode(String.self, forKey: .name)
        tokens = try container.decodeIfPresent([DesignToken].self, forKey: .tokens) ?? []
        components = try container.decodeIfPresent([DesignComponent].self, forKey: .components) ?? []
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

        var seenComponentNames = Set<String>()
        var componentIDs = Set<UUID>()
        var variantIDsByComponent: [UUID: Set<UUID>] = [:]
        for component in components {
            let name = component.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return .failure(.emptyComponentName)
            }
            if !seenComponentNames.insert(name).inserted {
                return .failure(.duplicateComponentName(name))
            }
            guard component.root.type == .frame else {
                return .failure(.componentRootMustBeFrame(component.id))
            }
            componentIDs.insert(component.id)

            var seenVariantNames = Set<String>()
            var variantIDs = Set<UUID>()
            for variant in component.variants {
                let variantName = variant.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !variantName.isEmpty else {
                    return .failure(.emptyVariantName)
                }
                if !seenVariantNames.insert(variantName).inserted {
                    return .failure(.duplicateVariantName(variantName))
                }
                guard variant.root.type == .frame else {
                    return .failure(.variantRootMustBeFrame(variant.id))
                }
                variantIDs.insert(variant.id)
            }
            variantIDsByComponent[component.id] = variantIDs
        }

        var seen = Set<UUID>()

        func walkIDs(_ node: DesignNode) -> DesignValidationError? {
            guard seen.insert(node.id).inserted else {
                return .duplicateID(node.id)
            }
            if node.type == .instance {
                guard let componentID = node.componentID else {
                    return .instanceMissingComponentID(node.id)
                }
                guard componentIDs.contains(componentID) else {
                    return .unknownComponent(componentID)
                }
                if let variantID = node.variantID {
                    guard variantIDsByComponent[componentID]?.contains(variantID) == true else {
                        return .unknownVariant(variantID)
                    }
                }
            }
            for child in node.children {
                if let error = walkIDs(child) {
                    return error
                }
            }
            return nil
        }

        for component in components {
            if let error = walkIDs(component.root) {
                return .failure(error)
            }
            if let error = detectComponentCycles(in: component.root, stack: [component.id]) {
                return .failure(error)
            }
            for variant in component.variants {
                if let error = walkIDs(variant.root) {
                    return .failure(error)
                }
                if let error = detectComponentCycles(in: variant.root, stack: [component.id]) {
                    return .failure(error)
                }
            }
        }

        if let error = walkIDs(root) {
            return .failure(error)
        }
        if let error = detectComponentCycles(in: root, stack: []) {
            return .failure(error)
        }
        return .success(())
    }

    private func detectComponentCycles(in node: DesignNode, stack: Set<UUID>) -> DesignValidationError? {
        if node.type == .instance, let componentID = node.componentID {
            if stack.contains(componentID) {
                return .componentCycle(componentID)
            }
            guard let component = components.first(where: { $0.id == componentID }),
                  let nextRoot = component.root(forVariantID: node.variantID)
            else {
                return nil
            }
            var next = stack
            next.insert(componentID)
            return detectComponentCycles(in: nextRoot, stack: next)
        }
        for child in node.children {
            if let error = detectComponentCycles(in: child, stack: stack) {
                return error
            }
        }
        return nil
    }

    public static func sample(pageID: UUID, name: String) -> DesignDocument {
        let titleText = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Sample" : name
        let surface = DesignToken(name: "surface", color: "#F5F5F5")
        let accent = DesignToken(name: "accent", color: "#2563EB")
        let danger = DesignToken(name: "danger", color: "#DC2626")
        let buttonComponentID = UUID()
        let destructiveVariantID = UUID()

        func buttonTree(label: String, fill: String) -> DesignNode {
            DesignNode(
                id: UUID(),
                type: .frame,
                name: "PrimaryButton",
                x: 0,
                y: 0,
                width: 342,
                height: 48,
                children: [
                    DesignNode(
                        id: UUID(),
                        type: .rect,
                        name: "Background",
                        x: 0,
                        y: 0,
                        width: 342,
                        height: 48,
                        fill: fill,
                        cornerRadius: 8
                    ),
                    DesignNode(
                        id: UUID(),
                        type: .text,
                        name: "Label",
                        x: 16,
                        y: 12,
                        width: 310,
                        height: 24,
                        text: label,
                        fontSize: 16,
                        fill: "#FFFFFF"
                    )
                ]
            )
        }

        let buttonComponent = DesignComponent(
            id: buttonComponentID,
            name: "PrimaryButton",
            root: buttonTree(label: "Continue", fill: "$accent"),
            variants: [
                DesignComponentVariant(
                    id: destructiveVariantID,
                    name: "Destructive",
                    root: buttonTree(label: "Delete", fill: "$danger")
                )
            ]
        )
        return DesignDocument(
            id: UUID(),
            pageID: pageID,
            name: name,
            tokens: [surface, accent, danger],
            components: [buttonComponent],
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
                        type: .instance,
                        name: "Button",
                        x: 24,
                        y: 200,
                        width: 342,
                        height: 48,
                        linkURL: "https://example.com",
                        componentID: buttonComponentID
                    ),
                    DesignNode(
                        id: UUID(),
                        type: .instance,
                        name: "DestructiveButton",
                        x: 24,
                        y: 264,
                        width: 342,
                        height: 48,
                        componentID: buttonComponentID,
                        variantID: destructiveVariantID
                    )
                ]
            )
        )
    }
}
