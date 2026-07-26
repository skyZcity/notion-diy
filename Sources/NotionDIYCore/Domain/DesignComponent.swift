import Foundation

public struct DesignComponentVariant: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var name: String
    public var root: DesignNode

    public init(id: UUID = UUID(), name: String, root: DesignNode) {
        self.id = id
        self.name = name
        self.root = root
    }
}

public struct DesignComponent: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var name: String
    /// Default (primary) tree when an instance has no `variantID`.
    public var root: DesignNode
    public var variants: [DesignComponentVariant]

    public init(
        id: UUID = UUID(),
        name: String,
        root: DesignNode,
        variants: [DesignComponentVariant] = []
    ) {
        self.id = id
        self.name = name
        self.root = root
        self.variants = variants
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        root = try container.decode(DesignNode.self, forKey: .root)
        variants = try container.decodeIfPresent([DesignComponentVariant].self, forKey: .variants) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, root, variants
    }

    /// Returns the tree for `variantID`, or the default `root` when `variantID` is nil.
    public func root(forVariantID variantID: UUID?) -> DesignNode? {
        guard let variantID else { return root }
        return variants.first(where: { $0.id == variantID })?.root
    }
}

public enum DesignComponentResolver {
    /// Merges project library with document-local components. Same ID: document wins.
    public static func mergedComponents(
        documentComponents: [DesignComponent],
        library: [DesignComponent]
    ) -> [DesignComponent] {
        var byID: [UUID: DesignComponent] = [:]
        for component in library {
            byID[component.id] = component
        }
        for component in documentComponents {
            byID[component.id] = component
        }
        return Array(byID.values)
    }

    /// Expands `instance` nodes into cloned component trees (new UUIDs).
    /// Unknown components/variants and cycles leave the instance unchanged.
    public static func resolvedDocument(
        _ document: DesignDocument,
        library: [DesignComponent] = []
    ) -> DesignDocument {
        var copy = document
        let components = mergedComponents(documentComponents: document.components, library: library)
        copy.root = resolveNode(document.root, components: components, stack: [])
        return copy
    }

    /// Presentation pipeline: expand components, apply device overrides, then resolve tokens.
    public static func presentationDocument(
        _ document: DesignDocument,
        device: DesignPreviewDevice = .phone,
        library: [DesignComponent] = []
    ) -> DesignDocument {
        let expanded = resolvedDocument(document, library: library)
        let responsive = DesignResponsiveResolver.resolvedDocument(expanded, device: device)
        return DesignTokenResolver.resolvedDocument(responsive)
    }

    /// Path of node IDs from `root` down to `targetID`, inclusive.
    public static func nodePathIDs(to targetID: UUID, in root: DesignNode) -> [UUID]? {
        if root.id == targetID {
            return [root.id]
        }
        for child in root.children {
            if let childPath = nodePathIDs(to: targetID, in: child) {
                return [root.id] + childPath
            }
        }
        return nil
    }

    /// Maps a presentation-tree node ID (after component expansion) back to an editable source ID.
    public static func editableSourceNodeID(
        forPresentationNodeID presentationNodeID: UUID,
        in document: DesignDocument,
        device: DesignPreviewDevice = .phone,
        library: [DesignComponent] = []
    ) -> UUID? {
        if document.node(id: presentationNodeID) != nil {
            return presentationNodeID
        }
        let presented = presentationDocument(document, device: device, library: library)
        guard let path = nodePathIDs(to: presentationNodeID, in: presented.root) else {
            return nil
        }
        for candidate in path.reversed() {
            if document.node(id: candidate) != nil {
                return candidate
            }
        }
        return nil
    }

    private static func resolveNode(
        _ node: DesignNode,
        components: [DesignComponent],
        stack: Set<UUID>
    ) -> DesignNode {
        if node.type == .instance {
            guard let componentID = node.componentID,
                  let component = components.first(where: { $0.id == componentID }),
                  !stack.contains(componentID),
                  let sourceRoot = component.root(forVariantID: node.variantID)
            else {
                return node
            }

            let remapNamespace = "\(componentID.uuidString):\(node.id.uuidString)"
            var expanded = remapIDs(sourceRoot, namespace: remapNamespace)
            expanded.id = node.id
            expanded.x = node.x
            expanded.y = node.y
            expanded.width = node.width
            expanded.height = node.height
            if let linkURL = node.linkURL {
                expanded.linkURL = linkURL
            }
            if let linkPageID = node.linkPageID {
                expanded.linkPageID = linkPageID
            }
            if let name = node.name {
                expanded.name = name
            }
            if let xToken = node.xToken { expanded.xToken = xToken }
            if let yToken = node.yToken { expanded.yToken = yToken }
            if let widthToken = node.widthToken { expanded.widthToken = widthToken }
            if let heightToken = node.heightToken { expanded.heightToken = heightToken }
            if let fontSizeToken = node.fontSizeToken { expanded.fontSizeToken = fontSizeToken }
            if let cornerRadiusToken = node.cornerRadiusToken {
                expanded.cornerRadiusToken = cornerRadiusToken
            }

            var nextStack = stack
            nextStack.insert(componentID)
            return resolveNode(expanded, components: components, stack: nextStack)
        }

        var next = node
        next.children = node.children.map {
            resolveNode($0, components: components, stack: stack)
        }
        return next
    }

    private static func remapIDs(_ node: DesignNode, namespace: String) -> DesignNode {
        var copy = node
        copy.id = AIJSONUUIDRepair.stableUUID(from: "\(namespace):\(node.id.uuidString)")
        copy.children = node.children.enumerated().map { index, child in
            remapIDs(child, namespace: "\(namespace)/\(index)")
        }
        return copy
    }
}
