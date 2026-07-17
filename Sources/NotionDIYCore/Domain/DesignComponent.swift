import Foundation

public struct DesignComponent: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var name: String
    public var root: DesignNode

    public init(id: UUID = UUID(), name: String, root: DesignNode) {
        self.id = id
        self.name = name
        self.root = root
    }
}

public enum DesignComponentResolver {
    /// Expands `instance` nodes into cloned component trees (new UUIDs).
    /// Unknown components and cycles leave the instance unchanged.
    public static func resolvedDocument(_ document: DesignDocument) -> DesignDocument {
        var copy = document
        copy.root = resolveNode(document.root, components: document.components, stack: [])
        return copy
    }

    /// Presentation pipeline: expand components, then resolve color tokens.
    public static func presentationDocument(_ document: DesignDocument) -> DesignDocument {
        DesignTokenResolver.resolvedDocument(resolvedDocument(document))
    }

    private static func resolveNode(
        _ node: DesignNode,
        components: [DesignComponent],
        stack: Set<UUID>
    ) -> DesignNode {
        if node.type == .instance {
            guard let componentID = node.componentID,
                  let component = components.first(where: { $0.id == componentID }),
                  !stack.contains(componentID)
            else {
                return node
            }

            var expanded = remapIDs(component.root)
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

    private static func remapIDs(_ node: DesignNode) -> DesignNode {
        var copy = node
        copy.id = UUID()
        copy.children = node.children.map(remapIDs)
        return copy
    }
}
