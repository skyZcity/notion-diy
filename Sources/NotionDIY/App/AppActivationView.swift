import AppKit
import SwiftUI

struct AppActivationView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = AppActivationNSView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

@MainActor
private final class AppActivationNSView: NSView {
    private static var hasActivated = false

    private weak var hostWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        hostWindow = window

        guard let hostWindow, !Self.hasActivated else {
            return
        }

        Self.hasActivated = true

        guard NSApp.activationPolicy() != .regular else {
            return
        }

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        hostWindow.makeKeyAndOrderFront(nil)
    }
}
