import Foundation
import NotionDIYCore

struct DesignSemanticVariantReference: Equatable, Sendable, Codable {
    let path: String
    let id: UUID
    let name: String
    let rootPath: String
}

struct DesignSemanticComponentReference: Equatable, Sendable, Codable {
    let path: String
    let id: UUID
    let name: String
    let rootPath: String
    let variants: [DesignSemanticVariantReference]
}

struct DesignSemanticNodeSnapshot: Equatable, Sendable, Codable {
    let path: String
    let id: UUID
    let type: DesignNodeType
    let name: String?
    let text: String?
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let fill: String?
    let stroke: String?
    let opacity: Double?
    let cornerRadius: Double?
    let componentID: UUID?
    let variantID: UUID?
}

struct DesignSemanticSnapshot: Equatable, Sendable, Codable {
    let documentName: String
    let pageID: UUID
    let nodes: [DesignSemanticNodeSnapshot]
    let componentReferences: [DesignSemanticComponentReference]

    static func make(from document: DesignDocument) -> DesignSemanticSnapshot {
        var nodes: [DesignSemanticNodeSnapshot] = []
        var componentReferences: [DesignSemanticComponentReference] = []

        traverseNode(document.root, path: "root", into: &nodes)

        for (componentIndex, component) in document.components.enumerated() {
            let componentPath = "components/\(componentIndex)"

            traverseNode(
                component.root,
                path: "\(componentPath)/root",
                into: &nodes
            )

            var variantRefs: [DesignSemanticVariantReference] = []
            for (variantIndex, variant) in component.variants.enumerated() {
                let variantPath = "\(componentPath)/variants/\(variantIndex)/root"
                traverseNode(variant.root, path: variantPath, into: &nodes)
                variantRefs.append(
                    DesignSemanticVariantReference(
                        path: "\(componentPath)/variants/\(variantIndex)",
                        id: variant.id,
                        name: variant.name,
                        rootPath: variantPath
                    )
                )
            }

            componentReferences.append(
                DesignSemanticComponentReference(
                    path: componentPath,
                    id: component.id,
                    name: component.name,
                    rootPath: "\(componentPath)/root",
                    variants: variantRefs
                )
            )
        }

        return DesignSemanticSnapshot(
            documentName: document.name,
            pageID: document.pageID,
            nodes: nodes,
            componentReferences: componentReferences
        )
    }

    private static func traverseNode(
        _ node: DesignNode,
        path: String,
        into nodes: inout [DesignSemanticNodeSnapshot]
    ) {
        nodes.append(
            DesignSemanticNodeSnapshot(
                path: path,
                id: node.id,
                type: node.type,
                name: node.name,
                text: node.text,
                x: node.x,
                y: node.y,
                width: node.width,
                height: node.height,
                fill: node.fill,
                stroke: node.stroke,
                opacity: node.opacity,
                cornerRadius: node.cornerRadius,
                componentID: node.componentID,
                variantID: node.variantID
            )
        )
        for (index, child) in node.children.enumerated() {
            traverseNode(child, path: "\(path)/\(index)", into: &nodes)
        }
    }
}
