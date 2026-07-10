import Foundation

public enum ProjectPackageMigrator {
    public static let supportedSchemaVersion = ProjectManifest.currentSchemaVersion

    /// Ensures the package schema is supported. M1A only accepts schema v1.
    public static func prepareForOpen(schemaVersion: Int) throws {
        guard schemaVersion == supportedSchemaVersion else {
            throw ProjectPackageError.schemaUnsupported(
                found: schemaVersion,
                supported: supportedSchemaVersion
            )
        }
    }

    /// Ensures the in-memory state can be persisted. Higher/lower schemas are rejected.
    public static func prepareForSave(schemaVersion: Int) throws {
        try prepareForOpen(schemaVersion: schemaVersion)
    }
}
