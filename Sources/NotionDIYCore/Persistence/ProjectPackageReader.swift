import Foundation

public enum ProjectPackageReader {
    public static func load(from packageURL: URL) throws -> ProjectState {
        try ProjectPackageValidator.validatePackageStructure(at: packageURL)

        let manifest = try loadManifest(from: packageURL)
        try ProjectPackageValidator.validateManifestConsistency(manifest)

        var pageDocuments: [UUID: PageDocument] = [:]
        var pageIssues: [UUID: ProjectIssue] = [:]
        var schemaMigratedPageIDs: Set<UUID> = []

        for record in manifest.pages {
            switch loadPageDocument(pageID: record.id, packageURL: packageURL, isTrashed: false) {
            case .success(let document, let migrated):
                pageDocuments[record.id] = document
                if migrated {
                    schemaMigratedPageIDs.insert(record.id)
                }
            case .failure(let issue):
                pageIssues[record.id] = issue
            }
        }

        for record in manifest.trash {
            switch loadPageDocument(pageID: record.id, packageURL: packageURL, isTrashed: true) {
            case .success(let document, let migrated):
                pageDocuments[record.id] = document
                if migrated {
                    schemaMigratedPageIDs.insert(record.id)
                }
            case .failure(let issue):
                pageIssues[record.id] = issue
            }
        }

        return ProjectState(
            manifest: manifest,
            pageDocuments: pageDocuments,
            pageIssues: pageIssues,
            schemaMigratedPageIDs: schemaMigratedPageIDs
        )
    }

    public static func loadManifest(from packageURL: URL) throws -> ProjectManifest {
        let manifestURL = ProjectPackagePaths.manifestURL(in: packageURL)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw ProjectPackageError.manifestMissing
        }

        do {
            let data = try Data(contentsOf: manifestURL)
            let manifest = try JSONDecoder.projectDecoder.decode(ProjectManifest.self, from: data)
            try ProjectPackageMigrator.prepareManifestForOpen(schemaVersion: manifest.schemaVersion)
            return manifest
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.decodingFailed(String(describing: error))
        }
    }

    private enum PageLoadResult {
        case success(PageDocument, migrated: Bool)
        case failure(ProjectIssue)
    }

    private static func loadPageDocument(
        pageID: UUID,
        packageURL: URL,
        isTrashed: Bool
    ) -> PageLoadResult {
        let fileURL = ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: isTrashed)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .failure(.missingDocument)
        }

        // Defensive: never treat temporary siblings as page bodies.
        if ProjectPackageValidator.isTemporaryFileName(fileURL.lastPathComponent) {
            return .failure(.missingDocument)
        }

        do {
            let data = try Data(contentsOf: fileURL)
            var document = try JSONDecoder.projectDecoder.decode(PageDocument.self, from: data)
            let needsSchemaMigration = document.schemaVersion < PageDocument.currentSchemaVersion
            try ProjectPackageValidator.validatePageDocument(
                document,
                expectedPageID: pageID,
                fileURL: fileURL
            )
            if needsSchemaMigration {
                document.schemaVersion = PageDocument.currentSchemaVersion
            }
            return .success(document, migrated: needsSchemaMigration)
        } catch let error as ProjectPackageError {
            switch error {
            case .pageIDMismatch(let expected, let found):
                // No ProjectDomainError for file/document identity mismatch; keep as content failure.
                return .failure(.decodeFailed(
                    "pageIDMismatch(expected: \(expected.uuidString), found: \(found.uuidString))"
                ))
            case .validationFailed(let message):
                return .failure(.decodeFailed(message))
            case .schemaUnsupported(let found, let supported):
                return .failure(.decodeFailed("schemaUnsupported(found: \(found), supported: \(supported))"))
            default:
                return .failure(.decodeFailed(String(describing: error)))
            }
        } catch {
            return .failure(.decodeFailed(String(describing: error)))
        }
    }
}
