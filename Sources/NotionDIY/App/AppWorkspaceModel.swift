import AppKit
import Combine
import Foundation
import NotionDIYCore

@MainActor
final class AppWorkspaceModel: ObservableObject {
    @Published private(set) var session: ProjectSession?
    @Published private(set) var recentProjects: [URL] = []
    @Published private(set) var lastErrorMessage: String?

    /// Active workspace flush hook (autosave). Cleared when no project view is mounted.
    var flushHandler: (() async -> Bool)?

    private let recentStore: RecentProjectsStore

    var windowTitle: String {
        session?.state.manifest.title ?? "NotionDIY"
    }

    init(recentStore: RecentProjectsStore = RecentProjectsStore()) {
        self.recentStore = recentStore
        self.recentProjects = recentStore.recentURLs()
    }

    func createProject() {
        Task {
            guard await prepareForProjectSwitch() else { return }
            guard let packageURL = ProjectFilePanels.pickCreateLocation() else {
                return
            }
            let title = packageURL.deletingPathExtension().lastPathComponent
            await createProject(at: packageURL, title: title, flushFirst: false)
        }
    }

    func openProject() {
        Task {
            guard await prepareForProjectSwitch() else { return }
            guard let packageURL = ProjectFilePanels.pickOpenPackage() else {
                return
            }
            await openProject(at: packageURL, flushFirst: false)
        }
    }

    /// Panel-free create path for smoke checks and future empty-state actions.
    func createProject(at packageURL: URL, title: String, flushFirst: Bool = true) async {
        if flushFirst {
            guard await prepareForProjectSwitch() else { return }
        }
        do {
            let created = try ProjectSession.create(at: packageURL, title: title)
            adopt(created)
        } catch {
            lastErrorMessage = String(describing: error)
        }
    }

    /// Panel-free open path for smoke checks, recent-project list, and future empty-state actions.
    func openProject(at packageURL: URL, flushFirst: Bool = true) async {
        if flushFirst {
            guard await prepareForProjectSwitch() else { return }
        }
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
        guard await prepareForProjectSwitch() else { return }
        session = nil
        flushHandler = nil
        applyWindowTitle()
    }

    /// Flushes pending autosave for the open project. Returns `true` when safe to close/switch.
    func flushPendingSaves() async -> Bool {
        if let flushHandler {
            return await flushHandler()
        }
        guard let session else { return true }
        await session.saveNow()
        if case .failed = session.saveStatus {
            return false
        }
        return !session.isDirty
    }

    /// Flush with retry/cancel alert. Returns `false` if the user cancels.
    func prepareForProjectSwitch() async -> Bool {
        guard session != nil else { return true }

        while true {
            let succeeded = await flushPendingSaves()
            if succeeded {
                return true
            }

            switch NotionDIYAppDelegate.presentFlushFailureAlert(
                informativeText: "切换或关闭项目前保存失败。请重试保存，或取消以继续当前项目。"
            ) {
            case .retry:
                continue
            case .cancel:
                return false
            }
        }
    }

    private func adopt(_ newSession: ProjectSession) {
        session = newSession
        recentStore.recordOpen(newSession.packageURL)
        refreshRecents()
        lastErrorMessage = nil
        applyWindowTitle()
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
