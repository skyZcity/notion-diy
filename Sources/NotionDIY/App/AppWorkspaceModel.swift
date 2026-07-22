import AppKit
import Combine
import Foundation
import NotionDIYCore

@MainActor
final class AppWorkspaceModel: ObservableObject {
    @Published private(set) var session: ProjectSession?
    @Published private(set) var recentProjects: [URL] = []
    @Published var lastErrorMessage: String?

    /// Active workspace flush hook (autosave). Cleared when no project view is mounted.
    var flushHandler: (() async -> Bool)?

    private let recentStore: RecentProjectsStore

    var windowTitle: String {
        session?.state.manifest.title ?? L10n.tr("app.name")
    }

    init(recentStore: RecentProjectsStore = RecentProjectsStore()) {
        self.recentStore = recentStore
        self.recentProjects = recentStore.recentURLs()
    }

    func createProject() {
        Task {
            guard await prepareForProjectSwitch() else { return }
            switch ProjectFilePanels.pickCreateLocation() {
            case .success(let packageURL):
                let title = packageURL.deletingPathExtension().lastPathComponent
                await createProject(at: packageURL, title: title, flushFirst: false)
            case .failure(.cancelled):
                return
            case .failure(.pathExists):
                lastErrorMessage = L10n.tr("panel.error.exists")
                presentErrorAlert(lastErrorMessage!)
            case .failure(.invalidPackage):
                lastErrorMessage = L10n.tr("panel.error.invalidPackage")
                presentErrorAlert(lastErrorMessage!)
            }
        }
    }

    func openProject() {
        Task {
            guard await prepareForProjectSwitch() else { return }
            switch ProjectFilePanels.pickOpenPackage() {
            case .success(let packageURL):
                await openProject(at: packageURL, flushFirst: false)
            case .failure(.cancelled):
                return
            case .failure(.pathExists):
                lastErrorMessage = L10n.tr("panel.error.exists")
                presentErrorAlert(lastErrorMessage!)
            case .failure(.invalidPackage):
                lastErrorMessage = L10n.tr("panel.error.invalidPackage")
                presentErrorAlert(lastErrorMessage!)
            }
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
            lastErrorMessage = L10n.tr("panel.error.createFailed", String(describing: error))
            presentErrorAlert(lastErrorMessage!)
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
            lastErrorMessage = L10n.tr("panel.error.openFailed", String(describing: error))
            presentErrorAlert(lastErrorMessage!)
        }
    }

    /// Opens the first valid `.notdiy` package from Finder / `open` / `onOpenURL`.
    func openProjects(fromExternalURLs urls: [URL]) {
        Task {
            for url in urls {
                let packageURL = ProjectFilePanels.normalizedPackageURL(from: url)
                guard ProjectPackageValidator.isValidPackage(at: packageURL) else {
                    lastErrorMessage = L10n.tr("panel.error.invalidPackage")
                    presentErrorAlert(lastErrorMessage!)
                    continue
                }
                await openProject(at: packageURL, flushFirst: true)
                return
            }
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

            let failureReason: String
            if case .failed(let reason) = session?.saveStatus {
                failureReason = reason
            } else {
                failureReason = ""
            }
            let informativeText = failureReason.isEmpty
                ? L10n.tr("flush.switchFailed")
                : L10n.tr("flush.switchFailed") + "\n\n" + failureReason

            switch NotionDIYAppDelegate.presentFlushFailureAlert(
                informativeText: informativeText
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

    private func presentErrorAlert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = L10n.tr("app.name")
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
