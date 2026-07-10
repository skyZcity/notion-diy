import Combine
import Foundation
import NotionDIYCore

/// Main-thread workspace state for an open project: selection, expansion, and page commands.
@MainActor
final class ProjectWorkspaceStore: ObservableObject {
    let session: ProjectSession

    @Published var selectedPageID: UUID?
    @Published var expandedPageIDs: Set<UUID> = []
    @Published private(set) var saveStatus: ProjectSession.SaveStatus = .saved
    @Published private(set) var lastCommandError: ProjectDomainError?

    private let autosave: ProjectAutosaveController
    private var saveStatusMonitor: Task<Void, Never>?

    var projectTitle: String {
        session.state.manifest.title
    }

    var selectedPageTitle: String? {
        guard let selectedPageID else { return nil }
        return session.state.manifest.pages.first(where: { $0.id == selectedPageID })?.title
            ?? session.state.manifest.trash.first(where: { $0.id == selectedPageID })?.page.title
    }

    var selectedPageDocument: PageDocument? {
        guard let selectedPageID else { return nil }
        if session.state.pageIssues[selectedPageID] != nil {
            return nil
        }
        return session.state.pageDocuments[selectedPageID]
    }

    var selectedPageIssue: ProjectIssue? {
        guard let selectedPageID else { return nil }
        return session.state.pageIssues[selectedPageID]
    }

    init(
        session: ProjectSession,
        debounceNanoseconds: UInt64 = ProjectAutosaveController.defaultDebounceNanoseconds
    ) {
        self.session = session
        self.autosave = ProjectAutosaveController(
            session: session,
            debounceNanoseconds: debounceNanoseconds
        )
        self.selectedPageID = session.homePageID
        self.saveStatus = session.saveStatus
        self.expandedPageIDs = Set(
            session.state.manifest.pages.compactMap(\.parentID)
        )
    }

    func selectPage(_ id: UUID?) {
        selectedPageID = id
    }

    func createSiblingPage(title: String = "未命名页面") {
        let parentID: UUID?
        if let selectedPageID,
           let selected = session.state.manifest.pages.first(where: { $0.id == selectedPageID })
        {
            parentID = selected.parentID
        } else {
            parentID = nil
        }
        createPage(title: title, parentID: parentID)
    }

    func createChildPage(title: String = "未命名页面") {
        guard let selectedPageID,
              session.state.manifest.pages.contains(where: { $0.id == selectedPageID })
        else {
            createSiblingPage(title: title)
            return
        }
        expandedPageIDs.insert(selectedPageID)
        createPage(title: title, parentID: selectedPageID)
    }

    func renamePage(id: UUID, newTitle: String) {
        apply {
            ProjectCommands.renamePage(id: id, newTitle: newTitle, in: &$0)
        }
    }

    func movePage(id: UUID, newParentID: UUID?, newPosition: Int) {
        apply {
            ProjectCommands.movePage(
                id: id,
                newParentID: newParentID,
                newPosition: newPosition,
                in: &$0
            )
        }
    }

    func trashPage(id: UUID) {
        let result = apply {
            ProjectCommands.trashPage(id: id, in: &$0)
        }
        guard result.succeeded else { return }
        if let selected = selectedPageID, result.movedToTrash.contains(selected) {
            selectedPageID = session.state.manifest.pages.first?.id
        }
        expandedPageIDs.subtract(result.movedToTrash)
    }

    func restorePage(id: UUID) {
        let result = apply {
            ProjectCommands.restorePage(id: id, in: &$0)
        }
        guard result.succeeded else { return }
        selectedPageID = id
    }

    @discardableResult
    func flush() async -> Bool {
        let succeeded = await autosave.flush()
        saveStatus = session.saveStatus
        return succeeded
    }

    @discardableResult
    private func createPage(title: String, parentID: UUID?) -> CommandResult {
        let newID = UUID()
        let result = apply {
            ProjectCommands.createPage(
                title: title,
                parentID: parentID,
                id: newID,
                in: &$0
            )
        }
        if result.succeeded {
            selectedPageID = newID
        }
        return result
    }

    @discardableResult
    private func apply(
        _ mutate: (inout ProjectState) -> CommandResult
    ) -> CommandResult {
        let result = mutate(&session.state)
        guard result.succeeded else {
            lastCommandError = result.error
            return result
        }
        lastCommandError = nil
        session.markDirty(from: result)
        objectWillChange.send()
        autosave.scheduleSave()
        beginMonitoringSaveStatus()
        return result
    }

    private func beginMonitoringSaveStatus() {
        saveStatusMonitor?.cancel()
        saveStatusMonitor = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let status = self.session.saveStatus
                if self.saveStatus != status {
                    self.saveStatus = status
                }
                switch status {
                case .saved where !self.session.isDirty:
                    return
                case .failed:
                    return
                default:
                    break
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }
}
