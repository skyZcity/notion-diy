import AppKit
import SwiftUI

struct AppActivationView: View {
    @State private var hasActivated = false

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onAppear {
                guard !hasActivated else {
                    return
                }

                hasActivated = true

                DispatchQueue.main.async {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first?.makeKeyAndOrderFront(nil)
                }
            }
    }
}
