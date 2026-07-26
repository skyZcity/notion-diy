import Foundation

public enum ProjectPackageWriter {
    public static func createDefaultProject(
        at packageURL: URL,
        title: String,
        now: Date,
        id: UUID,
        homePageID: UUID = UUID()
    ) throws -> ProjectState {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ProjectPackageError.validationFailed("Project title must not be empty")
        }

        if FileManager.default.fileExists(atPath: packageURL.path) {
            throw ProjectPackageError.writeFailed("Package already exists at \(packageURL.path)")
        }

        let parent = packageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        let temporaryPackageURL = parent.appendingPathComponent(
            ".\(packageURL.lastPathComponent).\(UUID().uuidString).tmp",
            isDirectory: true
        )

        do {
            try writePackageSkeleton(at: temporaryPackageURL)

            let homeRecord = PageRecord(
                id: homePageID,
                title: "Home",
                parentID: nil,
                position: 0,
                createdAt: now,
                updatedAt: now
            )
            let homeDocument = PageDocument(
                pageID: homePageID,
                contentVersion: 1,
                blocks: makeSampleHomeBlocks(now: now)
            )
            let manifest = ProjectManifest(
                id: id,
                title: trimmed,
                createdAt: now,
                updatedAt: now,
                pages: [homeRecord],
                trash: []
            )
            let state = ProjectState(
                manifest: manifest,
                pageDocuments: [homePageID: homeDocument]
            )

            try writeManifest(manifest, to: temporaryPackageURL)
            try writePageDocument(homeDocument, to: temporaryPackageURL, isTrashed: false)

            try FileManager.default.moveItem(at: temporaryPackageURL, to: packageURL)
            return state
        } catch {
            try? FileManager.default.removeItem(at: temporaryPackageURL)
            if error is ProjectPackageError {
                throw error
            }
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    public static func save(
        dirtyManifest: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyDesignIDs: Set<UUID> = [],
        dirtyDatabaseIDs: Set<UUID> = [],
        dirtyTemplateIDs: Set<UUID> = [],
        dirtyPluginIDs: Set<String> = [],
        dirtyComponentLibraryIDs: Set<UUID> = [],
        movedToTrash: Set<UUID> = [],
        restoredFromTrash: Set<UUID> = [],
        from state: ProjectState,
        packageURL: URL
    ) throws {
        try ProjectPackageMigrator.prepareManifestForSave(schemaVersion: state.manifest.schemaVersion)
        try ProjectPackageValidator.validatePackageStructure(at: packageURL)
        try ProjectPackageValidator.validateManifestConsistency(state.manifest)

        // File moves first; manifest commits last so a failed move leaves the previous index.
        for pageID in movedToTrash.sorted(by: { $0.uuidString < $1.uuidString }) {
            try movePageFile(pageID: pageID, toTrash: true, packageURL: packageURL)
        }
        for pageID in restoredFromTrash.sorted(by: { $0.uuidString < $1.uuidString }) {
            try movePageFile(pageID: pageID, toTrash: false, packageURL: packageURL)
        }

        let activeIDs = Set(state.manifest.pages.map(\.id))
        let trashIDs = Set(state.manifest.trash.map(\.id))

        for pageID in dirtyPageIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            guard let document = state.pageDocuments[pageID] else {
                throw ProjectPackageError.pageMissing(pageID)
            }
            try ProjectPackageValidator.validatePageDocument(
                document,
                expectedPageID: pageID,
                fileURL: ProjectPackagePaths.pageURL(
                    pageID: pageID,
                    in: packageURL,
                    isTrashed: trashIDs.contains(pageID)
                )
            )

            let isTrashed: Bool
            if trashIDs.contains(pageID) {
                isTrashed = true
            } else if activeIDs.contains(pageID) {
                isTrashed = false
            } else {
                throw ProjectPackageError.pageMissing(pageID)
            }
            try writePageDocument(document, to: packageURL, isTrashed: isTrashed)
        }

        for designID in dirtyDesignIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let htmlDocument = state.htmlDesignDocuments[designID] {
                try writeHTMLDesignDocument(htmlDocument, to: packageURL)
                continue
            }
            guard let document = state.designDocuments[designID] else {
                throw ProjectPackageError.validationFailed("Missing design document for \(designID.uuidString)")
            }
            let library = state.componentLibraryDocuments.values.map(\.asComponent)
            switch document.validate(library: library) {
            case .success:
                break
            case .failure(let error):
                throw ProjectPackageError.validationFailed(
                    "Design \(designID) invalid: \(String(describing: error))"
                )
            }
            try writeDesignDocument(document, to: packageURL)
        }

        for databaseID in dirtyDatabaseIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            guard let document = state.databaseDocuments[databaseID] else {
                throw ProjectPackageError.validationFailed(
                    "Missing database document for \(databaseID.uuidString)"
                )
            }
            switch document.validate() {
            case .success:
                break
            case .failure(let error):
                throw ProjectPackageError.validationFailed(
                    "Database \(databaseID) invalid: \(String(describing: error))"
                )
            }
            try writeDatabaseDocument(document, to: packageURL)
        }

        for templateID in dirtyTemplateIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            guard let document = state.templateDocuments[templateID] else {
                throw ProjectPackageError.validationFailed(
                    "Missing template document for \(templateID.uuidString)"
                )
            }
            switch document.validate() {
            case .success:
                break
            case .failure(let error):
                throw ProjectPackageError.validationFailed(
                    "Template \(templateID) invalid: \(String(describing: error))"
                )
            }
            try writeTemplateDocument(document, to: packageURL)
        }

        for pluginID in dirtyPluginIDs.sorted() {
            guard let manifest = state.pluginManifests[pluginID] else {
                throw ProjectPackageError.validationFailed(
                    "Missing plugin manifest for \(pluginID)"
                )
            }
            switch manifest.validate() {
            case .success:
                break
            case .failure(let error):
                throw ProjectPackageError.validationFailed(
                    "Plugin \(pluginID) invalid: \(String(describing: error))"
                )
            }
            try writePluginManifest(manifest, to: packageURL)
        }

        for componentID in dirtyComponentLibraryIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let document = state.componentLibraryDocuments[componentID] {
                switch document.validate() {
                case .success:
                    break
                case .failure(let error):
                    throw ProjectPackageError.validationFailed(
                        "Component library \(componentID) invalid: \(String(describing: error))"
                    )
                }
                try writeComponentLibraryDocument(document, to: packageURL)
            } else {
                let destination = ProjectPackagePaths.componentURL(
                    componentID: componentID,
                    in: packageURL
                )
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
            }
        }


        if dirtyManifest {
            try writeManifest(state.manifest, to: packageURL)
        }
    }

    private static func writePackageSkeleton(at packageURL: URL) throws {
        try FileManager.default.createDirectory(at: packageURL, withIntermediateDirectories: true)
        for name in [
            ProjectPackagePaths.pagesDirectoryName,
            ProjectPackagePaths.trashDirectoryName,
            ProjectPackagePaths.assetsDirectoryName,
            ProjectPackagePaths.designsDirectoryName,
            ProjectPackagePaths.databasesDirectoryName,
            ProjectPackagePaths.templatesDirectoryName,
            ProjectPackagePaths.pluginsDirectoryName,
            ProjectPackagePaths.componentsDirectoryName
        ] {
            try FileManager.default.createDirectory(
                at: packageURL.appendingPathComponent(name, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
    }

    private static func writeManifest(_ manifest: ProjectManifest, to packageURL: URL) throws {
        do {
            let data = try JSONEncoder.projectEncoder.encode(manifest)
            try AtomicFileWriter.write(data, to: ProjectPackagePaths.manifestURL(in: packageURL))
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writePageDocument(
        _ document: PageDocument,
        to packageURL: URL,
        isTrashed: Bool
    ) throws {
        do {
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.pageURL(
                pageID: document.pageID,
                in: packageURL,
                isTrashed: isTrashed
            )
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writeDesignDocument(
        _ document: DesignDocument,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.designsDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.designURL(designID: document.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writeHTMLDesignDocument(
        _ document: DesignHTMLDocument,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.htmlDesignsDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.htmlDesignURL(designID: document.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writeDatabaseDocument(
        _ document: DatabaseDocument,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.databasesDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.databaseURL(databaseID: document.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writeTemplateDocument(
        _ document: TemplateDocument,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.templatesDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.templateURL(templateID: document.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writePluginManifest(
        _ manifest: PluginManifest,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.pluginsDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(manifest)
            let destination = ProjectPackagePaths.pluginURL(pluginID: manifest.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func writeComponentLibraryDocument(
        _ document: DesignComponentDocument,
        to packageURL: URL
    ) throws {
        do {
            let directory = packageURL.appendingPathComponent(
                ProjectPackagePaths.componentsDirectoryName,
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.projectEncoder.encode(document)
            let destination = ProjectPackagePaths.componentURL(componentID: document.id, in: packageURL)
            try AtomicFileWriter.write(data, to: destination)
        } catch let error as ProjectPackageError {
            throw error
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func movePageFile(pageID: UUID, toTrash: Bool, packageURL: URL) throws {
        let source = ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: !toTrash)
        let destination = ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: toTrash)

        guard FileManager.default.fileExists(atPath: source.path) else {
            throw ProjectPackageError.pageMissing(pageID)
        }

        if FileManager.default.fileExists(atPath: destination.path) {
            throw ProjectPackageError.writeFailed(
                "Destination already exists for page move: \(destination.lastPathComponent)"
            )
        }

        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            throw ProjectPackageError.writeFailed(String(describing: error))
        }
    }

    private static func makeSampleHomeBlocks(now: Date) -> [Block] {
        let heading = Block(
            id: UUID(),
            content: .heading(level: .one, text: .plain("Welcome")),
            createdAt: now,
            updatedAt: now
        )
        let paragraph = Block(
            id: UUID(),
            content: .paragraph(text: .plain("This is your local Notion DIY project.")),
            createdAt: now,
            updatedAt: now
        )
        let taskChild = Block(
            id: UUID(),
            content: .paragraph(text: .plain("Break the design into clear sections.")),
            createdAt: now,
            updatedAt: now
        )
        let task = Block(
            id: UUID(),
            content: .task(text: .plain("Sketch the first screen"), isCompleted: false),
            children: [taskChild],
            createdAt: now,
            updatedAt: now
        )
        let designTask = Block(
            id: UUID(),
            content: .designTask(prompt: "Design a Liquid Glass macOS workspace shell"),
            createdAt: now,
            updatedAt: now
        )
        return [heading, paragraph, task, designTask]
    }
}
