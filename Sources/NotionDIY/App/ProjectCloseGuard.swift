import AppKit
import NotionDIYCore
import SwiftUI

/// AppKit terminate hook that flushes pending autosaves before quit,
/// and opens `.notdiy` packages launched from Finder / `open`.
@MainActor
final class NotionDIYAppDelegate: NSObject, NSApplicationDelegate {
    var prepareToClose: (() async -> Bool)?
    var openProjectURLs: (([URL]) -> Void)?

    private var isFlushing = false
    private var allowNextTerminate = false
    private var pendingOpenURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        deliverOpenURLs(urls)
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        deliverOpenURLs([URL(fileURLWithPath: filename)])
        return true
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        deliverOpenURLs(filenames.map { URL(fileURLWithPath: $0) })
        sender.reply(toOpenOrPrint: .success)
    }

    /// Called once the SwiftUI workspace model is ready to receive open requests.
    func attachOpenHandler(_ handler: @escaping ([URL]) -> Void) {
        openProjectURLs = handler
        let queued = pendingOpenURLs
        pendingOpenURLs = []
        if !queued.isEmpty {
            handler(queued)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        WorkspaceScrollbarAppearance.applyAppLaunchDefaults()
    }

    private func deliverOpenURLs(_ urls: [URL]) {
        let packages = urls.filter { url in
            url.pathExtension.lowercased() == ProjectPackageUTTypes.projectExtension
                || ProjectPackageValidator.isValidPackage(at: url)
        }
        guard !packages.isEmpty else { return }
        if let openProjectURLs {
            openProjectURLs(packages)
        } else {
            pendingOpenURLs.append(contentsOf: packages)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if allowNextTerminate {
            allowNextTerminate = false
            return .terminateNow
        }
        guard !isFlushing else { return .terminateCancel }

        isFlushing = true
        Task { @MainActor in
            let succeeded = await Self.runFlushLoop(prepareToClose: self.prepareToClose)
            self.isFlushing = false
            if succeeded {
                self.allowNextTerminate = true
            }
            sender.reply(toApplicationShouldTerminate: succeeded)
        }
        return .terminateLater
    }

    static func runFlushLoop(prepareToClose: (() async -> Bool)?) async -> Bool {
        while true {
            let succeeded = await prepareToClose?() ?? true
            if succeeded {
                return true
            }
            switch presentFlushFailureAlert() {
            case .retry:
                continue
            case .cancel:
                return false
            }
        }
    }

    enum FlushAlertChoice {
        case retry
        case cancel
    }

    static func presentFlushFailureAlert(
        informativeText: String = L10n.tr("flush.switchFailed")
    ) -> FlushAlertChoice {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("app.name")
        alert.informativeText = informativeText
        alert.addButton(withTitle: L10n.tr("flush.retry"))
        alert.addButton(withTitle: L10n.tr("flush.cancel"))
        let response = alert.runModal()
        return response == .alertFirstButtonReturn ? .retry : .cancel
    }
}

/// Installs an `NSWindowDelegate` that flushes pending autosaves before the window closes.
/// On flush failure, presents Retry / Cancel — never "discard unsaved changes".
struct ProjectCloseGuard: NSViewRepresentable {
    var prepareToClose: () async -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(prepareToClose: prepareToClose)
    }

    func makeNSView(context: Context) -> CloseGuardHostView {
        let view = CloseGuardHostView()
        view.setAccessibilityElement(false)
        view.onMoveToWindow = { [weak coordinator = context.coordinator] host in
            coordinator?.attach(to: host)
        }
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: CloseGuardHostView, context: Context) {
        context.coordinator.prepareToClose = prepareToClose
        nsView.onMoveToWindow = { [weak coordinator = context.coordinator] host in
            coordinator?.attach(to: host)
        }
        context.coordinator.attach(to: nsView)
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        var prepareToClose: () async -> Bool

        private weak var window: NSWindow?
        /// Forwarded to preserve SwiftUI's window delegate behavior.
        nonisolated(unsafe) private weak var previousDelegate: NSWindowDelegate?
        private var allowNextClose = false
        private var isFlushing = false

        init(prepareToClose: @escaping () async -> Bool) {
            self.prepareToClose = prepareToClose
        }

        func attach(to view: NSView) {
            guard let hostWindow = view.window else { return }
            install(on: hostWindow)
        }

        private func install(on hostWindow: NSWindow) {
            if window === hostWindow { return }

            if let window, window.delegate === self {
                window.delegate = previousDelegate
            }

            window = hostWindow
            previousDelegate = hostWindow.delegate
            hostWindow.delegate = self
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            if allowNextClose {
                allowNextClose = false
                return true
            }
            guard !isFlushing else { return false }

            isFlushing = true
            Task { @MainActor in
                let succeeded = await NotionDIYAppDelegate.runFlushLoop(
                    prepareToClose: self.prepareToClose
                )
                self.isFlushing = false
                if succeeded {
                    self.allowNextClose = true
                    sender.performClose(nil)
                }
            }
            return false
        }

        override func responds(to aSelector: Selector!) -> Bool {
            if super.responds(to: aSelector) {
                return true
            }
            return previousDelegate?.responds(to: aSelector) ?? false
        }

        override func forwardingTarget(for aSelector: Selector!) -> Any? {
            if let previousDelegate, previousDelegate.responds(to: aSelector) {
                return previousDelegate
            }
            return super.forwardingTarget(for: aSelector)
        }
    }
}

@MainActor
final class CloseGuardHostView: NSView {
    var onMoveToWindow: ((NSView) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onMoveToWindow?(self)
    }
}
