import SwiftUI

@main
struct NotionDIYApp: App {
    var body: some Scene {
        WindowGroup {
            PrototypeWorkspaceView()
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Prototype") {}
                    .keyboardShortcut("n")
            }
        }
    }
}