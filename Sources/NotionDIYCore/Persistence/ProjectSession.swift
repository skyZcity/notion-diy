import Foundation

/// Injectable package writer used by `ProjectSession` so checks can inject failures or delays.
public protocol ProjectPackageSaving: Sendable {
    func save(
        dirtyManifest: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyDesignIDs: Set<UUID>,
        dirtyDatabaseIDs: Set<UUID>,
        dirtyTemplateIDs: Set<UUID>,
        dirtyPluginIDs: Set<String>,
        dirtyComponentLibraryIDs: Set<UUID>,
        movedToTrash: Set<UUID>,
        restoredFromTrash: Set<UUID>,
        from state: ProjectState,
        packageURL: URL
    ) throws
}

public struct DefaultProjectPackageSaver: ProjectPackageSaving {
    public init() {}

    public func save(
        dirtyManifest: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyDesignIDs: Set<UUID>,
        dirtyDatabaseIDs: Set<UUID>,
        dirtyTemplateIDs: Set<UUID>,
        dirtyPluginIDs: Set<String>,
        dirtyComponentLibraryIDs: Set<UUID>,
        movedToTrash: Set<UUID>,
        restoredFromTrash: Set<UUID>,
        from state: ProjectState,
        packageURL: URL
    ) throws {
        try ProjectPackageWriter.save(
            dirtyManifest: dirtyManifest,
            dirtyPageIDs: dirtyPageIDs,
            dirtyDesignIDs: dirtyDesignIDs,
            dirtyDatabaseIDs: dirtyDatabaseIDs,
            dirtyTemplateIDs: dirtyTemplateIDs,
            dirtyPluginIDs: dirtyPluginIDs,
            dirtyComponentLibraryIDs: dirtyComponentLibraryIDs,
            movedToTrash: movedToTrash,
            restoredFromTrash: restoredFromTrash,
            from: state,
            packageURL: packageURL
        )
    }
}

@MainActor
public final class ProjectSession {
    public enum SaveStatus: Equatable, Sendable {
        case saved
        case saving
        case failed(String)
    }

    public let packageURL: URL
    public var state: ProjectState
    public private(set) var saveStatus: SaveStatus = .saved
    public private(set) var dirtyManifest = false
    public private(set) var dirtyPageIDs: Set<UUID> = []
    public private(set) var dirtyDesignIDs: Set<UUID> = []
    public private(set) var dirtyDatabaseIDs: Set<UUID> = []
    public private(set) var dirtyTemplateIDs: Set<UUID> = []
    public private(set) var dirtyPluginIDs: Set<String> = []
    public private(set) var dirtyComponentLibraryIDs: Set<UUID> = []
    public private(set) var movedToTrash: Set<UUID> = []
    public private(set) var restoredFromTrash: Set<UUID> = []

    private let saver: any ProjectPackageSaving
    private var isSaving = false
    private var needsAnotherPass = false

    public var isDirty: Bool {
        dirtyManifest
            || !dirtyPageIDs.isEmpty
            || !dirtyDesignIDs.isEmpty
            || !dirtyDatabaseIDs.isEmpty
            || !dirtyTemplateIDs.isEmpty
            || !dirtyPluginIDs.isEmpty
            || !dirtyComponentLibraryIDs.isEmpty
            || !movedToTrash.isEmpty
            || !restoredFromTrash.isEmpty
    }

    public var homePageID: UUID {
        guard let id = state.manifest.pages.first?.id else {
            preconditionFailure("ProjectSession requires at least one page")
        }
        return id
    }

    public init(
        packageURL: URL,
        state: ProjectState,
        saver: any ProjectPackageSaving = DefaultProjectPackageSaver()
    ) {
        self.packageURL = packageURL
        self.state = state
        self.saver = saver
    }

    public static func open(
        at packageURL: URL,
        saver: any ProjectPackageSaving = DefaultProjectPackageSaver()
    ) throws -> ProjectSession {
        let state = try ProjectPackageReader.load(from: packageURL)
        let session = ProjectSession(packageURL: packageURL, state: state, saver: saver)
        if !state.schemaMigratedPageIDs.isEmpty {
            session.markPagesDirty(state.schemaMigratedPageIDs)
        }
        if state.schemaMigratedManifest {
            session.dirtyManifest = true
        }
        if !state.schemaMigratedDesignIDs.isEmpty {
            session.markDesignsDirty(state.schemaMigratedDesignIDs)
        }
        if !state.schemaMigratedDatabaseIDs.isEmpty {
            session.markDatabasesDirty(state.schemaMigratedDatabaseIDs)
        }
        if !state.schemaMigratedTemplateIDs.isEmpty {
            session.markTemplatesDirty(state.schemaMigratedTemplateIDs)
        }
        if !state.schemaMigratedPluginIDs.isEmpty {
            session.markPluginsDirty(state.schemaMigratedPluginIDs)
        }
        if !state.schemaMigratedComponentLibraryIDs.isEmpty {
            session.markComponentLibraryDirty(state.schemaMigratedComponentLibraryIDs)
        }
        return session
    }

    public static func create(
        at packageURL: URL,
        title: String,
        now: Date = Date(),
        id: UUID = UUID(),
        homePageID: UUID = UUID(),
        saver: any ProjectPackageSaving = DefaultProjectPackageSaver()
    ) throws -> ProjectSession {
        let state = try ProjectPackageWriter.createDefaultProject(
            at: packageURL,
            title: title,
            now: now,
            id: id,
            homePageID: homePageID
        )
        return ProjectSession(packageURL: packageURL, state: state, saver: saver)
    }

    public func markDirty(from result: CommandResult) {
        guard result.succeeded else { return }
        if result.dirtyManifest {
            dirtyManifest = true
        }
        dirtyPageIDs.formUnion(result.dirtyPageIDs)
        movedToTrash.formUnion(result.movedToTrash)
        restoredFromTrash.formUnion(result.restoredFromTrash)
    }

    public func markPagesDirty(_ pageIDs: Set<UUID>) {
        guard !pageIDs.isEmpty else { return }
        dirtyPageIDs.formUnion(pageIDs)
    }

    public func markDesignsDirty(_ designIDs: Set<UUID>) {
        guard !designIDs.isEmpty else { return }
        dirtyDesignIDs.formUnion(designIDs)
    }

    public func markDatabasesDirty(_ databaseIDs: Set<UUID>) {
        guard !databaseIDs.isEmpty else { return }
        dirtyDatabaseIDs.formUnion(databaseIDs)
    }

    public func markTemplatesDirty(_ templateIDs: Set<UUID>) {
        guard !templateIDs.isEmpty else { return }
        dirtyTemplateIDs.formUnion(templateIDs)
    }

    public func markPluginsDirty(_ pluginIDs: Set<String>) {
        guard !pluginIDs.isEmpty else { return }
        dirtyPluginIDs.formUnion(pluginIDs)
    }

    public func markComponentLibraryDirty(_ componentIDs: Set<UUID>) {
        guard !componentIDs.isEmpty else { return }
        dirtyComponentLibraryIDs.formUnion(componentIDs)
    }

    /// Immediately persists any dirty state.
    /// Session-level mutex: concurrent callers never overlap `Task.detached` package writes.
    public func saveNow() async {
        await performSave()
    }

    func performSave() async {
        if isSaving {
            needsAnotherPass = true
            return
        }

        isSaving = true
        defer { isSaving = false }

        while true {
            needsAnotherPass = false

            guard isDirty else {
                if case .failed = saveStatus {
                    return
                }
                saveStatus = .saved
                return
            }

            saveStatus = .saving

            let dirtyManifestSnapshot = dirtyManifest
            let dirtyPageIDsSnapshot = dirtyPageIDs
            let dirtyDesignIDsSnapshot = dirtyDesignIDs
            let dirtyDatabaseIDsSnapshot = dirtyDatabaseIDs
            let dirtyTemplateIDsSnapshot = dirtyTemplateIDs
            let dirtyPluginIDsSnapshot = dirtyPluginIDs
            let dirtyComponentLibraryIDsSnapshot = dirtyComponentLibraryIDs
            let movedToTrashSnapshot = movedToTrash
            let restoredFromTrashSnapshot = restoredFromTrash
            let stateSnapshot = state
            let packageURL = packageURL
            let saver = saver

            dirtyManifest = false
            dirtyPageIDs = []
            dirtyDesignIDs = []
            dirtyDatabaseIDs = []
            dirtyTemplateIDs = []
            dirtyPluginIDs = []
            dirtyComponentLibraryIDs = []
            movedToTrash = []
            restoredFromTrash = []

            do {
                try await Task.detached {
                    try saver.save(
                        dirtyManifest: dirtyManifestSnapshot,
                        dirtyPageIDs: dirtyPageIDsSnapshot,
                        dirtyDesignIDs: dirtyDesignIDsSnapshot,
                        dirtyDatabaseIDs: dirtyDatabaseIDsSnapshot,
                        dirtyTemplateIDs: dirtyTemplateIDsSnapshot,
                        dirtyPluginIDs: dirtyPluginIDsSnapshot,
                        dirtyComponentLibraryIDs: dirtyComponentLibraryIDsSnapshot,
                        movedToTrash: movedToTrashSnapshot,
                        restoredFromTrash: restoredFromTrashSnapshot,
                        from: stateSnapshot,
                        packageURL: packageURL
                    )
                }.value

                // Successful write for this pass. Remaining dirty is pending work for
                // Autosave (schedule/flush) or a queued another pass — not "saving".
                saveStatus = .saved

                if needsAnotherPass && isDirty {
                    continue
                }
                return
            } catch {
                dirtyManifest = dirtyManifest || dirtyManifestSnapshot
                dirtyPageIDs.formUnion(dirtyPageIDsSnapshot)
                dirtyDesignIDs.formUnion(dirtyDesignIDsSnapshot)
                dirtyDatabaseIDs.formUnion(dirtyDatabaseIDsSnapshot)
                dirtyTemplateIDs.formUnion(dirtyTemplateIDsSnapshot)
                dirtyPluginIDs.formUnion(dirtyPluginIDsSnapshot)
                dirtyComponentLibraryIDs.formUnion(dirtyComponentLibraryIDsSnapshot)
                movedToTrash.formUnion(movedToTrashSnapshot)
                restoredFromTrash.formUnion(restoredFromTrashSnapshot)
                saveStatus = .failed(Self.failureReason(from: error))
                return
            }
        }
    }

    private static func failureReason(from error: Error) -> String {
        if let packageError = error as? ProjectPackageError {
            return String(describing: packageError)
        }
        return String(describing: error)
    }
}
