import Foundation

public enum ProjectPackageReader {
    public static func load(from packageURL: URL) throws -> ProjectState {
        try ProjectPackageValidator.validatePackageStructure(at: packageURL)

        var manifest = try loadManifest(from: packageURL)
        var schemaMigratedManifest = false
        if manifest.schemaVersion < ProjectManifest.currentSchemaVersion {
            manifest.schemaVersion = ProjectManifest.currentSchemaVersion
            schemaMigratedManifest = true
        }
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

        let (designDocuments, designIssues, schemaMigratedDesignIDs) = try loadDesignDocuments(
            packageURL: packageURL,
            manifest: manifest
        )
        let htmlDesignDocuments = try loadHTMLDesignDocuments(packageURL: packageURL, manifest: manifest)
        let (databaseDocuments, databaseIssues, schemaMigratedDatabaseIDs) = try loadDatabaseDocuments(
            packageURL: packageURL,
            manifest: manifest
        )
        let (templateDocuments, templateIssues, schemaMigratedTemplateIDs) = try loadTemplateDocuments(
            packageURL: packageURL
        )
        let (pluginManifests, pluginIssues, schemaMigratedPluginIDs) = try loadPluginManifests(
            packageURL: packageURL
        )
        let (componentLibraryDocuments, componentLibraryIssues, schemaMigratedComponentLibraryIDs) =
            try loadComponentLibraryDocuments(packageURL: packageURL)

        return ProjectState(
            manifest: manifest,
            pageDocuments: pageDocuments,
            designDocuments: designDocuments,
            htmlDesignDocuments: htmlDesignDocuments,
            databaseDocuments: databaseDocuments,
            templateDocuments: templateDocuments,
            pluginManifests: pluginManifests,
            componentLibraryDocuments: componentLibraryDocuments,
            pageIssues: pageIssues,
            designIssues: designIssues,
            databaseIssues: databaseIssues,
            templateIssues: templateIssues,
            pluginIssues: pluginIssues,
            componentLibraryIssues: componentLibraryIssues,
            schemaMigratedPageIDs: schemaMigratedPageIDs,
            schemaMigratedManifest: schemaMigratedManifest,
            schemaMigratedDesignIDs: schemaMigratedDesignIDs,
            schemaMigratedDatabaseIDs: schemaMigratedDatabaseIDs,
            schemaMigratedTemplateIDs: schemaMigratedTemplateIDs,
            schemaMigratedPluginIDs: schemaMigratedPluginIDs,
            schemaMigratedComponentLibraryIDs: schemaMigratedComponentLibraryIDs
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

    private static func loadDesignDocuments(
        packageURL: URL,
        manifest: ProjectManifest
    ) throws -> ([UUID: DesignDocument], [UUID: ProjectIssue], Set<UUID>) {
        let designsDirectory = packageURL.appendingPathComponent(
            ProjectPackagePaths.designsDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: designsDirectory.path) else {
            let (documents, issues) = validateDesignLinks(
                designDocuments: [:],
                designIssues: [:],
                manifest: manifest
            )
            return (documents, issues, [])
        }

        var designDocuments: [UUID: DesignDocument] = [:]
        var designIssues: [UUID: ProjectIssue] = [:]
        var schemaMigratedDesignIDs: Set<UUID> = []

        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: designsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for fileURL in fileURLs {
            let designIDFromFileName = UUID(uuidString: fileURL.deletingPathExtension().lastPathComponent)
            do {
                let data = try Data(contentsOf: fileURL)
                var document = try JSONDecoder.projectDecoder.decode(DesignDocument.self, from: data)
                let needsSchemaMigration = document.schemaVersion < DesignDocument.currentSchemaVersion
                if needsSchemaMigration {
                    document.schemaVersion = DesignDocument.currentSchemaVersion
                }
                switch document.validate() {
                case .success:
                    if let expectedID = designIDFromFileName, document.id != expectedID {
                        designIssues[document.id] = .decodeFailed(
                            "designIDMismatch(file: \(expectedID.uuidString), document: \(document.id.uuidString))"
                        )
                    } else {
                        designDocuments[document.id] = document
                        if needsSchemaMigration {
                            schemaMigratedDesignIDs.insert(document.id)
                        }
                    }
                case .failure(let error):
                    designIssues[document.id] = .decodeFailed(String(describing: error))
                }
            } catch {
                if let designID = designIDFromFileName {
                    designIssues[designID] = .decodeFailed(String(describing: error))
                }
            }
        }

        let (documents, issues) = validateDesignLinks(
            designDocuments: designDocuments,
            designIssues: designIssues,
            manifest: manifest
        )
        return (documents, issues, schemaMigratedDesignIDs)
    }

    private static func validateDesignLinks(
        designDocuments: [UUID: DesignDocument],
        designIssues: [UUID: ProjectIssue],
        manifest: ProjectManifest
    ) -> ([UUID: DesignDocument], [UUID: ProjectIssue]) {
        var documents = designDocuments
        var issues = designIssues

        let allRecords = manifest.pages + manifest.trash.map(\.page)
        for record in allRecords {
            guard let designID = record.designID else { continue }
            if record.designKind == .html {
                continue
            }
            if let issue = issues[designID] {
                issues[record.id] = issue
                continue
            }
            guard let design = documents[designID] else {
                issues[designID] = .missingDocument
                issues[record.id] = .missingDocument
                continue
            }
            guard design.pageID == record.id else {
                let message = "designPageMismatch(design: \(design.pageID.uuidString), page: \(record.id.uuidString))"
                issues[designID] = .decodeFailed(message)
                issues[record.id] = .decodeFailed(message)
                documents.removeValue(forKey: designID)
                continue
            }
        }

        return (documents, issues)
    }

    private static func loadHTMLDesignDocuments(
        packageURL: URL,
        manifest: ProjectManifest
    ) throws -> [UUID: DesignHTMLDocument] {
        let directory = packageURL.appendingPathComponent(
            ProjectPackagePaths.htmlDesignsDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return [:]
        }
        var documents: [UUID: DesignHTMLDocument] = [:]
        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }

        for fileURL in fileURLs {
            do {
                let data = try Data(contentsOf: fileURL)
                let document = try JSONDecoder.projectDecoder.decode(DesignHTMLDocument.self, from: data)
                documents[document.id] = document
            } catch {
                continue
            }
        }

        let allRecords = manifest.pages + manifest.trash.map(\.page)
        for record in allRecords where record.designKind == .html {
            guard let designID = record.designID else { continue }
            guard let document = documents[designID], document.pageID == record.id else {
                documents.removeValue(forKey: designID)
                continue
            }
        }
        return documents
    }

    private static func loadDatabaseDocuments(
        packageURL: URL,
        manifest: ProjectManifest
    ) throws -> ([UUID: DatabaseDocument], [UUID: ProjectIssue], Set<UUID>) {
        let databasesDirectory = packageURL.appendingPathComponent(
            ProjectPackagePaths.databasesDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: databasesDirectory.path) else {
            let (documents, issues) = validateDatabaseLinks(
                databaseDocuments: [:],
                databaseIssues: [:],
                manifest: manifest
            )
            return (documents, issues, [])
        }

        var databaseDocuments: [UUID: DatabaseDocument] = [:]
        var databaseIssues: [UUID: ProjectIssue] = [:]
        var schemaMigratedDatabaseIDs: Set<UUID> = []

        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: databasesDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for fileURL in fileURLs {
            let databaseIDFromFileName = UUID(uuidString: fileURL.deletingPathExtension().lastPathComponent)
            do {
                let data = try Data(contentsOf: fileURL)
                var document = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
                let viewsWereEmpty = document.views.isEmpty
                var needsSchemaMigration = document.schemaVersion < DatabaseDocument.currentSchemaVersion
                if needsSchemaMigration {
                    document.schemaVersion = DatabaseDocument.currentSchemaVersion
                }
                document.normalizeViewsAndWorkingState()
                if viewsWereEmpty {
                    needsSchemaMigration = true
                }
                switch document.validate() {
                case .success:
                    if let expectedID = databaseIDFromFileName, document.id != expectedID {
                        databaseIssues[document.id] = .decodeFailed(
                            "databaseIDMismatch(file: \(expectedID.uuidString), document: \(document.id.uuidString))"
                        )
                    } else {
                        databaseDocuments[document.id] = document
                        if needsSchemaMigration {
                            schemaMigratedDatabaseIDs.insert(document.id)
                        }
                    }
                case .failure(let error):
                    databaseIssues[document.id] = .decodeFailed(String(describing: error))
                }
            } catch {
                if let databaseID = databaseIDFromFileName {
                    databaseIssues[databaseID] = .decodeFailed(String(describing: error))
                }
            }
        }

        let (documents, issues) = validateDatabaseLinks(
            databaseDocuments: databaseDocuments,
            databaseIssues: databaseIssues,
            manifest: manifest
        )
        return (documents, issues, schemaMigratedDatabaseIDs)
    }

    private static func validateDatabaseLinks(
        databaseDocuments: [UUID: DatabaseDocument],
        databaseIssues: [UUID: ProjectIssue],
        manifest: ProjectManifest
    ) -> ([UUID: DatabaseDocument], [UUID: ProjectIssue]) {
        var documents = databaseDocuments
        var issues = databaseIssues

        let allRecords = manifest.pages + manifest.trash.map(\.page)
        for record in allRecords {
            guard let databaseID = record.databaseID else { continue }
            if let issue = issues[databaseID] {
                issues[record.id] = issue
                continue
            }
            guard let database = documents[databaseID] else {
                issues[databaseID] = .missingDocument
                issues[record.id] = .missingDocument
                continue
            }
            guard database.pageID == record.id else {
                let message =
                    "databasePageMismatch(database: \(database.pageID.uuidString), page: \(record.id.uuidString))"
                issues[databaseID] = .decodeFailed(message)
                issues[record.id] = .decodeFailed(message)
                documents.removeValue(forKey: databaseID)
                continue
            }
        }

        return (documents, issues)
    }

    private static func loadTemplateDocuments(
        packageURL: URL
    ) throws -> ([UUID: TemplateDocument], [UUID: ProjectIssue], Set<UUID>) {
        let templatesDirectory = packageURL.appendingPathComponent(
            ProjectPackagePaths.templatesDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: templatesDirectory.path) else {
            return ([:], [:], [])
        }

        var templateDocuments: [UUID: TemplateDocument] = [:]
        var templateIssues: [UUID: ProjectIssue] = [:]
        var schemaMigratedTemplateIDs: Set<UUID> = []

        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: templatesDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for fileURL in fileURLs {
            let templateIDFromFileName = UUID(uuidString: fileURL.deletingPathExtension().lastPathComponent)
            do {
                let data = try Data(contentsOf: fileURL)
                var document = try JSONDecoder.projectDecoder.decode(TemplateDocument.self, from: data)
                let needsSchemaMigration = document.schemaVersion < TemplateDocument.currentSchemaVersion
                if needsSchemaMigration {
                    document.schemaVersion = TemplateDocument.currentSchemaVersion
                }
                switch document.validate() {
                case .success:
                    if let expectedID = templateIDFromFileName, document.id != expectedID {
                        templateIssues[document.id] = .decodeFailed(
                            "templateIDMismatch(file: \(expectedID.uuidString), document: \(document.id.uuidString))"
                        )
                    } else {
                        templateDocuments[document.id] = document
                        if needsSchemaMigration {
                            schemaMigratedTemplateIDs.insert(document.id)
                        }
                    }
                case .failure(let error):
                    templateIssues[document.id] = .decodeFailed(String(describing: error))
                }
            } catch {
                if let templateID = templateIDFromFileName {
                    templateIssues[templateID] = .decodeFailed(String(describing: error))
                }
            }
        }

        return (templateDocuments, templateIssues, schemaMigratedTemplateIDs)
    }

    private static func loadPluginManifests(
        packageURL: URL
    ) throws -> ([String: PluginManifest], [String: ProjectIssue], Set<String>) {
        let pluginsDirectory = packageURL.appendingPathComponent(
            ProjectPackagePaths.pluginsDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: pluginsDirectory.path) else {
            return ([:], [:], [])
        }

        var pluginManifests: [String: PluginManifest] = [:]
        var pluginIssues: [String: ProjectIssue] = [:]
        var schemaMigratedPluginIDs: Set<String> = []

        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: pluginsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for fileURL in fileURLs {
            let pluginIDFromFileName = fileURL.deletingPathExtension().lastPathComponent
            do {
                let data = try Data(contentsOf: fileURL)
                var manifest = try JSONDecoder.projectDecoder.decode(PluginManifest.self, from: data)
                let needsSchemaMigration = manifest.schemaVersion < PluginManifest.currentSchemaVersion
                if needsSchemaMigration {
                    manifest.schemaVersion = PluginManifest.currentSchemaVersion
                }
                switch manifest.validate() {
                case .success:
                    if manifest.id != pluginIDFromFileName {
                        pluginIssues[manifest.id] = .decodeFailed(
                            "pluginIDMismatch(file: \(pluginIDFromFileName), manifest: \(manifest.id))"
                        )
                    } else if pluginManifests[manifest.id] != nil {
                        pluginIssues[manifest.id] = .decodeFailed("duplicatePluginID(\(manifest.id))")
                    } else {
                        pluginManifests[manifest.id] = manifest
                        if needsSchemaMigration {
                            schemaMigratedPluginIDs.insert(manifest.id)
                        }
                    }
                case .failure(let error):
                    let issueKey = pluginIDFromFileName.isEmpty ? manifest.id : pluginIDFromFileName
                    pluginIssues[issueKey] = .decodeFailed(String(describing: error))
                }
            } catch {
                let issueKey = pluginIDFromFileName.isEmpty ? fileURL.lastPathComponent : pluginIDFromFileName
                pluginIssues[issueKey] = .decodeFailed(String(describing: error))
            }
        }

        return (pluginManifests, pluginIssues, schemaMigratedPluginIDs)
    }

    private static func loadComponentLibraryDocuments(
        packageURL: URL
    ) throws -> ([UUID: DesignComponentDocument], [UUID: ProjectIssue], Set<UUID>) {
        let componentsDirectory = packageURL.appendingPathComponent(
            ProjectPackagePaths.componentsDirectoryName,
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: componentsDirectory.path) else {
            return ([:], [:], [])
        }

        var documents: [UUID: DesignComponentDocument] = [:]
        var issues: [UUID: ProjectIssue] = [:]
        var schemaMigratedIDs: Set<UUID> = []

        let fileURLs = try FileManager.default.contentsOfDirectory(
            at: componentsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .filter { !ProjectPackageValidator.isTemporaryFileName($0.lastPathComponent) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for fileURL in fileURLs {
            let idFromFileName = UUID(uuidString: fileURL.deletingPathExtension().lastPathComponent)
            do {
                let data = try Data(contentsOf: fileURL)
                var document = try JSONDecoder.projectDecoder.decode(
                    DesignComponentDocument.self,
                    from: data
                )
                let needsSchemaMigration =
                    document.schemaVersion < DesignComponentDocument.currentSchemaVersion
                if needsSchemaMigration {
                    document.schemaVersion = DesignComponentDocument.currentSchemaVersion
                }
                switch document.validate() {
                case .success:
                    if let expectedID = idFromFileName, document.id != expectedID {
                        issues[document.id] = .decodeFailed(
                            "componentIDMismatch(file: \(expectedID.uuidString), document: \(document.id.uuidString))"
                        )
                    } else {
                        documents[document.id] = document
                        if needsSchemaMigration {
                            schemaMigratedIDs.insert(document.id)
                        }
                    }
                case .failure(let error):
                    issues[document.id] = .decodeFailed(String(describing: error))
                }
            } catch {
                if let componentID = idFromFileName {
                    issues[componentID] = .decodeFailed(String(describing: error))
                }
            }
        }

        return (documents, issues, schemaMigratedIDs)
    }
}
