import SwiftUI

@main
struct NotionDIYApp: App {
    @StateObject private var appModel = AppWorkspaceModel()

    var body: some Scene {
        WindowGroup {
            ProjectWorkspaceView(appModel: appModel)
                .frame(minWidth: 960, minHeight: 640)
                .background {
                    AppActivationView()
                }
                .onAppear {
                    NSApp.windows.forEach { $0.title = appModel.windowTitle }
                }
                .onChange(of: appModel.windowTitle) { _, title in
                    NSApp.windows.forEach { $0.title = title }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建项目") {
                    appModel.createProject()
                }
                .keyboardShortcut("n")

                Button("打开项目") {
                    appModel.openProject()
                }
                .keyboardShortcut("o")
            }
        }
    }
}
