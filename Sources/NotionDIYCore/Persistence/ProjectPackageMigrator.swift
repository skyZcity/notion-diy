import Foundation

public enum ProjectPackageMigrator {
    public static let supportedManifestSchemaVersions: Set<Int> = [1, 2]
    public static let supportedPageDocumentSchemaVersions: Set<Int> = [1, 2, 3]

    /// Ensures the package manifest schema is supported for open (legacy v1 and current v2).
    public static func prepareManifestForOpen(schemaVersion: Int) throws {
        guard supportedManifestSchemaVersions.contains(schemaVersion) else {
            throw ProjectPackageError.schemaUnsupported(
                found: schemaVersion,
                supported: ProjectManifest.currentSchemaVersion
            )
        }
    }

    /// Ensures a page document schema is supported. Pages accept v1 (legacy) and v2.
    public static func preparePageDocumentForOpen(schemaVersion: Int) throws {
        guard supportedPageDocumentSchemaVersions.contains(schemaVersion) else {
            throw ProjectPackageError.schemaUnsupported(
                found: schemaVersion,
                supported: PageDocument.currentSchemaVersion
            )
        }
    }

    /// Ensures the in-memory manifest can be persisted (must be at current schema).
    public static func prepareManifestForSave(schemaVersion: Int) throws {
        guard schemaVersion == ProjectManifest.currentSchemaVersion else {
            throw ProjectPackageError.schemaUnsupported(
                found: schemaVersion,
                supported: ProjectManifest.currentSchemaVersion
            )
        }
    }
}
