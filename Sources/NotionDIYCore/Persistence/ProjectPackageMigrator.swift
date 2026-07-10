import Foundation

public enum ProjectPackageMigrator {
    public static let supportedManifestSchemaVersion = ProjectManifest.currentSchemaVersion
    public static let supportedPageDocumentSchemaVersions: Set<Int> = [1, 2, 3]

    /// Ensures the package manifest schema is supported. Manifest stays at v1.
    public static func prepareManifestForOpen(schemaVersion: Int) throws {
        guard schemaVersion == supportedManifestSchemaVersion else {
            throw ProjectPackageError.schemaUnsupported(
                found: schemaVersion,
                supported: supportedManifestSchemaVersion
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

    /// Ensures the in-memory manifest can be persisted.
    public static func prepareManifestForSave(schemaVersion: Int) throws {
        try prepareManifestForOpen(schemaVersion: schemaVersion)
    }
}
