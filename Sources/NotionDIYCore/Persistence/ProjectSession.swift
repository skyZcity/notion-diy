import Foundation

/// Injectable package writer used by `ProjectSession` so checks can inject failures or delays.
public protocol ProjectPackageSaving: Sendable {
    func save(
        dirtyManifest: Bool,
        dirtyPageIDs: Set<UUID>,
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
        movedToTrash: Set<UUID>,
        restoredFromTrash: Set<UUID>,
        from state: ProjectState,
        packageURL: URL
    ) throws {
        try ProjectPackageWriter.save(
            dirtyManifest: dirtyManifest,
            dirtyPageIDs: dirtyPageIDs,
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
    public private(set) var movedToTrash: Set<UUID> = []
    public private(set) var restoredFromTrash: Set<UUID> = []

    private let saver: any ProjectPackageSaving
    private var dirtyGeneration = 0

    public var isDirty: Bool {
        dirtyManifest
            || !dirtyPageIDs.isEmpty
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
        return ProjectSession(packageURL: packageURL, state: state, saver: saver)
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
        if isDirty {
            dirtyGeneration &+= 1
        }
    }

    /// Immediately persists any dirty state. Safe to call from autosave or UI flush paths.
    public func saveNow() async {
        await performSave()
    }

    func performSave() async {
        guard isDirty else {
            if case .failed = saveStatus {
                return
            }
            saveStatus = .saved
            return
        }

        saveStatus = .saving
        let generationAtStart = dirtyGeneration

        let dirtyManifestSnapshot = dirtyManifest
        let dirtyPageIDsSnapshot = dirtyPageIDs
        let movedToTrashSnapshot = movedToTrash
        let restoredFromTrashSnapshot = restoredFromTrash
        let stateSnapshot = state
        let packageURL = packageURL
        let saver = saver

        dirtyManifest = false
        dirtyPageIDs = []
        movedToTrash = []
        restoredFromTrash = []

        do {
            try await Task.detached {
                try saver.save(
                    dirtyManifest: dirtyManifestSnapshot,
                    dirtyPageIDs: dirtyPageIDsSnapshot,
                    movedToTrash: movedToTrashSnapshot,
                    restoredFromTrash: restoredFromTrashSnapshot,
                    from: stateSnapshot,
                    packageURL: packageURL
                )
            }.value

            if dirtyGeneration == generationAtStart && !isDirty {
                saveStatus = .saved
            } else if isDirty {
                // Newer edits arrived while saving; leave status for the follow-up save.
                saveStatus = .saving
            } else {
                saveStatus = .saved
            }
        } catch {
            dirtyManifest = dirtyManifest || dirtyManifestSnapshot
            dirtyPageIDs.formUnion(dirtyPageIDsSnapshot)
            movedToTrash.formUnion(movedToTrashSnapshot)
            restoredFromTrash.formUnion(restoredFromTrashSnapshot)
            saveStatus = .failed(Self.failureReason(from: error))
        }
    }

    private static func failureReason(from error: Error) -> String {
        if let packageError = error as? ProjectPackageError {
            return String(describing: packageError)
        }
        return String(describing: error)
    }
}
