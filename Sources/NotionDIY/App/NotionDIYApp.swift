import SwiftUI

@main
struct NotionDIYApp: App {
    @NSApplicationDelegateAdaptor(NotionDIYAppDelegate.self) private var appDelegate
    @StateObject private var appModel = AppWorkspaceModel()
    @StateObject private var languageStore = AppLanguageStore.shared
    @FocusedValue(\.pageTreeCommands) private var pageTreeCommands

    var body: some Scene {
        WindowGroup {
            ProjectWorkspaceView(appModel: appModel)
                .frame(minWidth: 960, minHeight: 640)
                .background {
                    AppActivationView()
                }
                .environmentObject(languageStore)
                .id(languageStore.language)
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
                Button(L10n.tr("menu.newProject")) {
                    appModel.createProject()
                }
                .keyboardShortcut("n")

                Button(L10n.tr("menu.openProject")) {
                    appModel.openProject()
                }
                .keyboardShortcut("o")

                if pageTreeCommands != nil {
                    Divider()

                    Button(L10n.tr("menu.newSiblingPage")) {
                        pageTreeCommands?.createSibling()
                    }
                    .keyboardShortcut("n", modifiers: [.command, .shift])

                    Button(L10n.tr("menu.newChildPage")) {
                        pageTreeCommands?.createChild()
                    }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                }
            }

            CommandMenu(L10n.tr("menu.language")) {
                ForEach(AppLanguage.allCases) { language in
                    Button {
                        languageStore.setLanguage(language)
                    } label: {
                        HStack {
                            Text(language.menuTitle)
                            if languageStore.language == language {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }
    }
}
