import Foundation

public enum DesignNodeType: String, Equatable, Sendable, Codable {
    case frame
    case text
    case rect
    case instance

    /// Maps model-invented types onto the supported canvas vocabulary.
    public static func normalized(from raw: String) -> DesignNodeType {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case Self.frame.rawValue, "group", "stack", "container", "screen", "layer", "autoLayout":
            return .frame
        case Self.text.rawValue, "label", "title", "paragraph", "caption":
            return .text
        case Self.instance.rawValue:
            return .instance
        case Self.rect.rawValue, "rectangle", "box", "button", "shape", "component",
             "arc", "circle", "ellipse", "oval", "line", "path", "image", "icon", "pill":
            return .rect
        default:
            return .rect
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = Self.normalized(from: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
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
    /// CSS-compatible weight: `"700"`, `"bold"`, `"normal"`, etc.
    public var fontWeight: String?
    /// `left` | `center` | `right` | `justify`.
    public var textAlign: String?
    /// Optional font family stack, e.g. `"SF Pro Display"` or `"system-ui"`.
    public var fontFamily: String?
    /// Literal `#hex` or token reference like `$accent`.
    public var fill: String?
    /// Hover fill (same form as `fill`); applied by the design renderer.
    public var hoverFill: String?
    /// Pressed fill (same form as `fill`); applied by the design renderer.
    public var pressFill: String?
    /// Interactive fill transition duration in milliseconds; renderer defaults to 150 when nil.
    public var transitionMs: Double?
    /// 0...1 opacity; renderer defaults to 1 when nil.
    public var opacity: Double?
    /// Stroke color as `#hex` or `$token`.
    public var stroke: String?
    public var strokeWidth: Double?
    public var cornerRadius: Double?
    public var linkURL: String?
    public var linkPageID: UUID?
    /// Required when `type == .instance`.
    public var componentID: UUID?
    /// Optional variant within the referenced component; nil uses the component default `root`.
    public var variantID: UUID?
    /// Optional `$name` number-token refs; when set, override the corresponding Double during presentation resolve.
    public var xToken: String?
    public var yToken: String?
    public var widthToken: String?
    public var heightToken: String?
    public var fontSizeToken: String?
    public var cornerRadiusToken: String?
    /// Per-device layout overrides applied during presentation for the active preview/export device.
    public var responsive: DesignResponsiveOverrides?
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
        fontWeight: String? = nil,
        textAlign: String? = nil,
        fontFamily: String? = nil,
        fill: String? = nil,
        hoverFill: String? = nil,
        pressFill: String? = nil,
        transitionMs: Double? = nil,
        opacity: Double? = nil,
        stroke: String? = nil,
        strokeWidth: Double? = nil,
        cornerRadius: Double? = nil,
        linkURL: String? = nil,
        linkPageID: UUID? = nil,
        componentID: UUID? = nil,
        variantID: UUID? = nil,
        xToken: String? = nil,
        yToken: String? = nil,
        widthToken: String? = nil,
        heightToken: String? = nil,
        fontSizeToken: String? = nil,
        cornerRadiusToken: String? = nil,
        responsive: DesignResponsiveOverrides? = nil,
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
        self.fontWeight = fontWeight
        self.textAlign = textAlign
        self.fontFamily = fontFamily
        self.fill = fill
        self.hoverFill = hoverFill
        self.pressFill = pressFill
        self.transitionMs = transitionMs
        self.opacity = opacity
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.cornerRadius = cornerRadius
        self.linkURL = linkURL
        self.linkPageID = linkPageID
        self.componentID = componentID
        self.variantID = variantID
        self.xToken = xToken
        self.yToken = yToken
        self.widthToken = widthToken
        self.heightToken = heightToken
        self.fontSizeToken = fontSizeToken
        self.cornerRadiusToken = cornerRadiusToken
        self.responsive = responsive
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
    case duplicateNumberTokenName(String)
    case emptyNumberTokenName
}

public struct DesignDocument: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 12

    public var schemaVersion: Int
    public var id: UUID
    public var pageID: UUID
    public var name: String
    public var tokens: [DesignToken]
    public var numberTokens: [DesignNumberToken]
    public var components: [DesignComponent]
    public var root: DesignNode

    public init(
        schemaVersion: Int = DesignDocument.currentSchemaVersion,
        id: UUID,
        pageID: UUID,
        name: String,
        tokens: [DesignToken] = [],
        numberTokens: [DesignNumberToken] = [],
        components: [DesignComponent] = [],
        root: DesignNode
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.pageID = pageID
        self.name = name
        self.tokens = tokens
        self.numberTokens = numberTokens
        self.components = components
        self.root = root
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, pageID, name, tokens, numberTokens, components, root
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(UUID.self, forKey: .id)
        pageID = try container.decode(UUID.self, forKey: .pageID)
        name = try container.decode(String.self, forKey: .name)
        tokens = try container.decodeIfPresent([DesignToken].self, forKey: .tokens) ?? []
        numberTokens = try container.decodeIfPresent([DesignNumberToken].self, forKey: .numberTokens) ?? []
        components = try container.decodeIfPresent([DesignComponent].self, forKey: .components) ?? []
        root = try container.decode(DesignNode.self, forKey: .root)
    }

    public func validate(library: [DesignComponent] = []) -> Result<Void, DesignValidationError> {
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

        var seenNumberTokenNames = Set<String>()
        for token in numberTokens {
            let name = token.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return .failure(.emptyNumberTokenName)
            }
            if !seenNumberTokenNames.insert(name).inserted {
                return .failure(.duplicateNumberTokenName(name))
            }
        }

        var seenComponentNames = Set<String>()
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

            var seenVariantNames = Set<String>()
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
            }
        }

        let effectiveComponents = DesignComponentResolver.mergedComponents(
            documentComponents: components,
            library: library
        )
        var componentIDs = Set<UUID>()
        var variantIDsByComponent: [UUID: Set<UUID>] = [:]
        for component in effectiveComponents {
            componentIDs.insert(component.id)
            variantIDsByComponent[component.id] = Set(component.variants.map(\.id))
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
            if let error = detectComponentCycles(
                in: component.root,
                stack: [component.id],
                components: effectiveComponents
            ) {
                return .failure(error)
            }
            for variant in component.variants {
                if let error = walkIDs(variant.root) {
                    return .failure(error)
                }
                if let error = detectComponentCycles(
                    in: variant.root,
                    stack: [component.id],
                    components: effectiveComponents
                ) {
                    return .failure(error)
                }
            }
        }

        if let error = walkIDs(root) {
            return .failure(error)
        }
        if let error = detectComponentCycles(in: root, stack: [], components: effectiveComponents) {
            return .failure(error)
        }
        return .success(())
    }

    /// Finds a node by ID in the page root tree (does not search component libraries).
    public static func findNode(id: UUID, in node: DesignNode) -> DesignNode? {
        if node.id == id {
            return node
        }
        for child in node.children {
            if let found = findNode(id: id, in: child) {
                return found
            }
        }
        return nil
    }

    /// Mutates the first node matching `id` in `node` and its descendants.
    @discardableResult
    public static func replaceNode(
        id: UUID,
        in node: inout DesignNode,
        mutate: (inout DesignNode) -> Void
    ) -> Bool {
        if node.id == id {
            mutate(&node)
            return true
        }
        for index in node.children.indices {
            if replaceNode(id: id, in: &node.children[index], mutate: mutate) {
                return true
            }
        }
        return false
    }

    public func node(id: UUID) -> DesignNode? {
        Self.findNode(id: id, in: root)
    }

    private func detectComponentCycles(
        in node: DesignNode,
        stack: Set<UUID>,
        components: [DesignComponent]
    ) -> DesignValidationError? {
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
            return detectComponentCycles(in: nextRoot, stack: next, components: components)
        }
        for child in node.children {
            if let error = detectComponentCycles(in: child, stack: stack, components: components) {
                return error
            }
        }
        return nil
    }

    public static func sample(pageID: UUID, name: String) -> DesignDocument {
        let titleText = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Sample" : name
        let surface = DesignToken(name: "surface", color: "#F5F5F5")
        let accent = DesignToken(name: "accent", color: "#2563EB")
        let accentHover = DesignToken(name: "accentHover", color: "#1D4ED8")
        let accentPress = DesignToken(name: "accentPress", color: "#1E40AF")
        let danger = DesignToken(name: "danger", color: "#DC2626")
        let dangerHover = DesignToken(name: "dangerHover", color: "#B91C1C")
        let dangerPress = DesignToken(name: "dangerPress", color: "#991B1B")
        let buttonComponentID = UUID()
        let destructiveVariantID = UUID()

        func buttonTree(label: String, fill: String, hoverFill: String, pressFill: String) -> DesignNode {
            DesignNode(
                id: UUID(),
                type: .frame,
                name: "PrimaryButton",
                x: 0,
                y: 0,
                width: 342,
                height: 48,
                widthToken: "$button.width",
                heightToken: "$button.height",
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
                        hoverFill: hoverFill,
                        pressFill: pressFill,
                        transitionMs: 200,
                        opacity: 1,
                        stroke: "#FFFFFF",
                        strokeWidth: 1,
                        cornerRadius: 8,
                        widthToken: "$button.width",
                        heightToken: "$button.height",
                        cornerRadiusToken: "$radius.md"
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
                        fill: "#FFFFFF",
                        xToken: "$space.md",
                        yToken: "$space.sm",
                        fontSizeToken: "$font.md"
                    )
                ]
            )
        }

        let buttonComponent = DesignComponent(
            id: buttonComponentID,
            name: "PrimaryButton",
            root: buttonTree(
                label: "Continue",
                fill: "$accent",
                hoverFill: "$accentHover",
                pressFill: "$accentPress"
            ),
            variants: [
                DesignComponentVariant(
                    id: destructiveVariantID,
                    name: "Destructive",
                    root: buttonTree(
                        label: "Delete",
                        fill: "$danger",
                        hoverFill: "$dangerHover",
                        pressFill: "$dangerPress"
                    )
                )
            ]
        )
        return DesignDocument(
            id: UUID(),
            pageID: pageID,
            name: name,
            tokens: [surface, accent, accentHover, accentPress, danger, dangerHover, dangerPress],
            numberTokens: [
                DesignNumberToken(name: "space.sm", value: 8),
                DesignNumberToken(name: "space.md", value: 16),
                DesignNumberToken(name: "radius.md", value: 8),
                DesignNumberToken(name: "font.md", value: 16),
                DesignNumberToken(name: "font.lg", value: 28),
                DesignNumberToken(name: "button.width", value: 342),
                DesignNumberToken(name: "button.height", value: 48)
            ],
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
                        fontSize: 28,
                        xToken: "$space.md",
                        widthToken: "$button.width",
                        fontSizeToken: "$font.lg",
                        responsive: DesignResponsiveOverrides(
                            tablet: DesignLayoutOverride(y: 120, fontSize: 36),
                            desktop: DesignLayoutOverride(y: 160, width: 480, fontSize: 40)
                        )
                    ),
                    DesignNode(
                        id: UUID(),
                        type: .text,
                        name: "PhoneOnlyHint",
                        x: 24,
                        y: 140,
                        width: 342,
                        height: 24,
                        text: "Phone layout",
                        fontSize: 14,
                        fill: "#6B7280",
                        opacity: 0.85,
                        responsive: DesignResponsiveOverrides(
                            tablet: DesignLayoutOverride(hidden: true),
                            desktop: DesignLayoutOverride(hidden: true)
                        )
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
                        componentID: buttonComponentID,
                        xToken: "$space.md",
                        widthToken: "$button.width",
                        heightToken: "$button.height"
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
                        variantID: destructiveVariantID,
                        xToken: "$space.md",
                        widthToken: "$button.width",
                        heightToken: "$button.height"
                    )
                ]
            )
        )
    }
}
