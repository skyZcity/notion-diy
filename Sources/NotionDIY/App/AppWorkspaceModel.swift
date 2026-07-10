import AppKit
import Combine
import Foundation
import NotionDIYCore

@MainActor
final class AppWorkspaceModel: ObservableObject {
    @Published private(set) var session: ProjectSession?
    @Published private(set) var recentProjects: [URL] = []
    @Published private(set) var lastErrorMessage: String?

    private let recentStore: RecentProjectsStore

    var windowTitle: String {
        session?.state.manifest.title ?? "NotionDIY"
    }

    init(recentStore: RecentProjectsStore = RecentProjectsStore()) {
        self.recentStore = recentStore
        self.recentProjects = recentStore.recentURLs()
    }

    func createProject() {
        guard let packageURL = ProjectFilePanels.pickCreateLocation() else {
            return
        }
        let title = packageURL.deletingPathExtension().lastPathComponent
        Task {
            await createProject(at: packageURL, title: title)
        }
    }

    func openProject() {
        guard let packageURL = ProjectFilePanels.pickOpenPackage() else {
            return
        }
        Task {
            await openProject(at: packageURL)
        }
    }

    /// Panel-free create path for smoke checks and future empty-state actions.
    func createProject(at packageURL: URL, title: String) async {
        await flushCurrentSession()
        do {
            let created = try ProjectSession.create(at: packageURL, title: title)
            adopt(created)
        } catch {
            lastErrorMessage = String(describing: error)
        }
    }

    /// Panel-free open path for smoke checks, recent-project list, and future empty-state actions.
    func openProject(at packageURL: URL) async {
        await flushCurrentSession()
        do {
            let opened = try ProjectSession.open(at: packageURL)
            adopt(opened)
        } catch {
            recentStore.remove(packageURL)
            refreshRecents()
            lastErrorMessage = String(describing: error)
        }
    }

    func closeProject() async {
        await flushCurrentSession()
        session = nil
        applyWindowTitle()
    }

    private func adopt(_ newSession: ProjectSession) {
        session = newSession
        recentStore.recordOpen(newSession.packageURL)
        refreshRecents()
        lastErrorMessage = nil
        applyWindowTitle()
    }

    private func flushCurrentSession() async {
        guard let session else { return }
        await session.saveNow()
    }

    private func refreshRecents() {
        recentProjects = recentStore.recentURLs()
    }

    private func applyWindowTitle() {
        let title = windowTitle
        for window in NSApp.windows where window.isVisible || window.isKeyWindow {
            window.title = title
        }
    }
}
