import SwiftUI

@main
struct NotionDIYApp: App {
    @NSApplicationDelegateAdaptor(NotionDIYAppDelegate.self) private var appDelegate
    @StateObject private var appModel = AppWorkspaceModel()
    @FocusedValue(\.pageTreeCommands) private var pageTreeCommands

    var body: some Scene {
        WindowGroup {
            ProjectWorkspaceView(appModel: appModel)
                .frame(minWidth: 960, minHeight: 640)
                .background {
                    AppActivationView()
                }
                .onAppear {
                    appDelegate.prepareToClose = {
                        await appModel.flushPendingSaves()
                    }
                    NSApp.windows.forEach { $0.title = appModel.windowTitle }
                }
                .onChange(of: appModel.windowTitle) { _, title in
                    NSApp.windows.forEach { $0.title = title }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                if pageTreeCommands != nil {
                    Button("新建同级页面") {
                        pageTreeCommands?.createSibling()
                    }
                    .keyboardShortcut("n")

                    Button("新建子页面") {
                        pageTreeCommands?.createChild()
                    }
                    .keyboardShortcut("n", modifiers: [.command, .shift])

                    Divider()

                    Button("新建项目") {
                        appModel.createProject()
                    }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                } else {
                    Button("新建项目") {
                        appModel.createProject()
                    }
                    .keyboardShortcut("n")
                }

                Button("打开项目") {
                    appModel.openProject()
                }
                .keyboardShortcut("o")
            }
        }
    }
}
