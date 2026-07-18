import Foundation

public enum DesignComponentDocumentValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyName
    case rootMustBeFrame
    case emptyVariantName
    case duplicateVariantName(String)
    case variantRootMustBeFrame(UUID)
}

/// Project-level shared design component (`components/<id>.json`).
public struct DesignComponentDocument: Identifiable, Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: UUID
    public var name: String
    public var root: DesignNode
    public var variants: [DesignComponentVariant]
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        schemaVersion: Int = DesignComponentDocument.currentSchemaVersion,
        id: UUID = UUID(),
        name: String,
        root: DesignNode,
        variants: [DesignComponentVariant] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.root = root
        self.variants = variants
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(
        from component: DesignComponent,
        schemaVersion: Int = DesignComponentDocument.currentSchemaVersion,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.init(
            schemaVersion: schemaVersion,
            id: component.id,
            name: component.name,
            root: component.root,
            variants: component.variants,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    public var asComponent: DesignComponent {
        DesignComponent(id: id, name: name, root: root, variants: variants)
    }

    public func validate() -> Result<Void, DesignComponentDocumentValidationError> {
        guard (1...Self.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyName)
        }
        guard root.type == .frame else {
            return .failure(.rootMustBeFrame)
        }
        var seenVariantNames = Set<String>()
        for variant in variants {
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
        return .success(())
    }
}
