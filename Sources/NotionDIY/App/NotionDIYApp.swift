import SwiftUI

extension Notification.Name {
    static let openAISettings = Notification.Name("NotionDIY.openAISettings")
}

@main
struct NotionDIYApp: App {
    @NSApplicationDelegateAdaptor(NotionDIYAppDelegate.self) private var appDelegate
    @StateObject private var appModel = AppWorkspaceModel()
    @StateObject private var languageStore = AppLanguageStore.shared
    @FocusedValue(\.pageTreeCommands) private var pageTreeCommands
    @FocusedValue(\.blockEditorCommands) private var blockEditorCommands
    @FocusedValue(\.searchCommands) private var searchCommands

    var body: some Scene {
        WindowGroup {
            ProjectWorkspaceView(appModel: appModel)
                .frame(minWidth: 960, minHeight: 640)
                .background {
                    AppActivationView()
                    OpenAISettingsWindowBridge()
                }
                .environmentObject(languageStore)
                .id(languageStore.language)
                .onAppear {
                    AIProviderSettingsStore.shared.warmAPIKeyCache()
                    appDelegate.prepareToClose = {
                        await appModel.flushPendingSaves()
                    }
                    appDelegate.attachOpenHandler { urls in
                        appModel.openProjects(fromExternalURLs: urls)
                    }
                    NSApp.windows.forEach { $0.title = appModel.windowTitle }
                }
                .onOpenURL { url in
                    appModel.openProjects(fromExternalURLs: [url])
                }
                .onChange(of: appModel.windowTitle) { _, title in
                    NSApp.windows.forEach { $0.title = title }
                }
        }
        // Standard title bar so OpenedProjectWorkspaceView `.toolbar` (Panes menu, status) is visible.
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

            CommandGroup(after: .textEditing) {
                Button(L10n.tr("menu.search")) {
                    searchCommands?.openSearch()
                }
                .keyboardShortcut("k")
                .disabled(searchCommands == nil)

                Button(L10n.tr("menu.aiSettings")) {
                    NotificationCenter.default.post(name: .openAISettings, object: nil)
                }
            }

            CommandGroup(replacing: .undoRedo) {
                Button(L10n.tr("menu.undo")) {
                    blockEditorCommands?.undo()
                }
                .keyboardShortcut("z")
                .disabled(blockEditorCommands == nil)

                Button(L10n.tr("menu.redo")) {
                    blockEditorCommands?.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(blockEditorCommands == nil)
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

        Window(L10n.tr("ai.settings.title"), id: "ai-settings") {
            AISettingsView()
                .environmentObject(AIProviderSettingsStore.shared)
                .environmentObject(languageStore)
                .id(languageStore.language)
        }
        .defaultSize(width: 420, height: 360)
    }
}

private struct OpenAISettingsWindowBridge: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .openAISettings)) { _ in
                openWindow(id: "ai-settings")
            }
    }
}
