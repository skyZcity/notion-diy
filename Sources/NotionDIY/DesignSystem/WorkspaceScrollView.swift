import AppKit
import SwiftUI

@MainActor
enum WorkspaceScrollbarAppearance {
    static func applyAppLaunchDefaults() {
        UserDefaults.standard.register(defaults: ["AppleShowScrollBars": "WhenScrolling"])
    }

    static func configure(_ scrollView: NSScrollView) {
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
    }
}

/// Scroll view with hidden SwiftUI indicators and overlay AppKit scrollers when needed.
struct WorkspaceScrollView<Content: View>: View {
    private let axes: Axis.Set
    private let content: Content

    init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    var body: some View {
        ScrollView(axes) {
            content
            ScrollViewScrollbarConfigurator()
                .frame(width: 0, height: 0)
        }
        .scrollIndicators(.hidden)
    }
}

private struct ScrollViewScrollbarConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.isHidden = true
        configure(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(from: nsView)
    }

    private func configure(from view: NSView) {
        DispatchQueue.main.async {
            var ancestor: NSView? = view
            while let current = ancestor {
                if let scrollView = current as? NSScrollView {
                    WorkspaceScrollbarAppearance.configure(scrollView)
                    return
                }
                ancestor = current.superview
            }
        }
    }
}

extension View {
    /// Hides SwiftUI scroll indicators and applies overlay AppKit scrollers where available.
    func workspaceScrollbarsStyled() -> some View {
        scrollIndicators(.hidden)
            .background(ScrollViewScrollbarConfigurator())
    }
}
