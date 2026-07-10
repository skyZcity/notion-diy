import Foundation

public enum ProjectPackageValidator {
    /// Lightweight structural check used by open panels before a full load.
    public static func isValidPackage(at packageURL: URL) -> Bool {
        (try? validatePackageStructure(at: packageURL)) != nil
    }

    public static func validatePackageStructure(at packageURL: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: packageURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            throw ProjectPackageError.invalidPackage("Package path is not a directory")
        }

        let requiredDirectories = [
            ProjectPackagePaths.pagesDirectoryName,
            ProjectPackagePaths.trashDirectoryName,
            ProjectPackagePaths.assetsDirectoryName
        ]
        for name in requiredDirectories {
            let url = packageURL.appendingPathComponent(name, isDirectory: true)
            var dirFlag: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &dirFlag),
                  dirFlag.boolValue
            else {
                throw ProjectPackageError.invalidPackage("Missing required directory: \(name)")
            }
        }

        let manifestURL = ProjectPackagePaths.manifestURL(in: packageURL)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw ProjectPackageError.manifestMissing
        }
    }

    public static func validateManifestConsistency(_ manifest: ProjectManifest) throws {
        try ProjectPackageMigrator.prepareManifestForOpen(schemaVersion: manifest.schemaVersion)

        let activeIDs = manifest.pages.map(\.id)
        let trashIDs = manifest.trash.map(\.id)
        let allIDs = activeIDs + trashIDs
        if Set(allIDs).count != allIDs.count {
            throw ProjectPackageError.validationFailed("Duplicate page IDs in manifest index")
        }

        let domainErrors = ProjectValidation.validatePageTree(manifest)
        if !domainErrors.isEmpty {
            throw ProjectPackageError.validationFailed(
                "Manifest page tree invalid: \(domainErrors.map(String.init(describing:)).joined(separator: ", "))"
            )
        }
    }

    public static func validatePageDocument(
        _ document: PageDocument,
        expectedPageID: UUID,
        fileURL: URL
    ) throws {
        let fileName = fileURL.deletingPathExtension().lastPathComponent.lowercased()
        let expectedName = expectedPageID.uuidString.lowercased()
        guard fileName == expectedName else {
            throw ProjectPackageError.pageIDMismatch(expected: expectedPageID, found: document.pageID)
        }
        guard document.pageID == expectedPageID else {
            throw ProjectPackageError.pageIDMismatch(expected: expectedPageID, found: document.pageID)
        }
        try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: document.schemaVersion)

        let blockErrors = ProjectValidation.validateBlockTree(document.blocks)
        if !blockErrors.isEmpty {
            throw ProjectPackageError.validationFailed(
                "Page \(expectedPageID) blocks invalid: \(blockErrors.map(String.init(describing:)).joined(separator: ", "))"
            )
        }
    }

    public static func isTemporaryFileName(_ name: String) -> Bool {
        name.hasSuffix(".tmp")
    }
}
