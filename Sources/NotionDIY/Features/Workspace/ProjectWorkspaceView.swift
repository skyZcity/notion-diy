import NotionDIYCore
import SwiftUI

/// Focused actions so app-level commands can open search while a project is open.
struct SearchCommandActions {
    var openSearch: () -> Void
}

private struct SearchCommandActionsKey: FocusedValueKey {
    typealias Value = SearchCommandActions
}

extension FocusedValues {
    var searchCommands: SearchCommandActions? {
        get { self[SearchCommandActionsKey.self] }
        set { self[SearchCommandActionsKey.self] = newValue }
    }
}

struct ProjectWorkspaceView: View {
    @ObservedObject var appModel: AppWorkspaceModel

    var body: some View {
        Group {
            if let session = appModel.session {
                OpenedProjectWorkspaceView(appModel: appModel, session: session)
                    .id(session.packageURL)
            } else {
                EmptyProjectWorkspaceView(appModel: appModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ProjectCloseGuard {
                await appModel.flushPendingSaves()
            }
        }
    }
}

// MARK: - Opened project

private struct OpenedProjectWorkspaceView: View {
    @ObservedObject var appModel: AppWorkspaceModel
    @EnvironmentObject private var languageStore: AppLanguageStore
    @StateObject private var store: ProjectWorkspaceStore
    @StateObject private var chatStore = AIChatStore()

    init(appModel: AppWorkspaceModel, session: ProjectSession) {
        self.appModel = appModel
        let workspaceStore = ProjectWorkspaceStore(session: session)
        _store = StateObject(wrappedValue: workspaceStore)
        _chatStore = StateObject(wrappedValue: AIChatStore(workspace: workspaceStore))
    }

    var body: some View {
        VStack(spacing: 0) {
            workspaceHeader

            Divider()

            HStack(spacing: 0) {
                PageTreePane(store: store)
                    .frame(width: 260)
                    .background(.bar)

                Divider()

                BlockEditorView(store: store)
                    .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
                    .padding(18)
                    .background(workspaceBackground)

                Divider()

                DesignPreviewPane(store: store, chatStore: chatStore)
                    .frame(minWidth: 280, idealWidth: 360, maxHeight: .infinity)
                    .padding(18)
                    .background(workspaceBackground)

                Divider()

                AIChatPanel(
                    store: chatStore,
                    pageTitle: store.selectedPageTitle,
                    selectedPageID: store.selectedPageID
                )
                    .frame(width: 320)
                    .background(.bar)
            }
        }
        .id(languageStore.language)
        .onAppear {
            let workspaceStore = store
            appModel.flushHandler = { [weak workspaceStore] in
                guard let workspaceStore else { return true }
                return await workspaceStore.flush()
            }
        }
        .onDisappear {
            appModel.flushHandler = nil
        }
        .overlay {
            if store.isSearchPalettePresented {
                SearchPalette(store: store)
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .focusedSceneValue(
            \.searchCommands,
            SearchCommandActions(openSearch: {
                store.openSearchPalette()
            })
        )
    }

    private var workspaceHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(store.projectTitle)
                .font(.headline)
                .lineLimit(1)

            Text(saveStatusText)
                .font(.subheadline)
                .foregroundStyle(saveStatusColor)
                .lineLimit(1)

            Spacer(minLength: 8)

            if let pageTitle = store.selectedPageTitle {
                Text(pageTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var saveStatusText: String {
        switch store.saveStatus {
        case .saved:
            return L10n.tr("status.saved")
        case .saving:
            return L10n.tr("status.saving")
        case .failed(let reason):
            return L10n.tr("status.failed", reason)
        }
    }

    private var saveStatusColor: Color {
        switch store.saveStatus {
        case .saved:
            return .secondary
        case .saving:
            return .secondary
        case .failed:
            return .red
        }
    }

    @ViewBuilder
    private var workspaceBackground: some View {
        if #available(macOS 15.0, *) {
            Color(nsColor: .underPageBackgroundColor)
                .overlay(.thinMaterial.opacity(0.45))
        } else {
            Color(nsColor: .controlBackgroundColor)
        }
    }
}

// MARK: - Empty state

private struct EmptyProjectWorkspaceView: View {
    @ObservedObject var appModel: AppWorkspaceModel
    @EnvironmentObject private var languageStore: AppLanguageStore

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text(L10n.tr("app.name"))
                    .font(.largeTitle.weight(.semibold))
                Text(L10n.tr("empty.subtitle"))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 12) {
                Button(L10n.tr("empty.create")) {
                    appModel.createProject()
                }
                .buttonStyle(.borderedProminent)

                Button(L10n.tr("empty.open")) {
                    appModel.openProject()
                }
            }

            if !appModel.recentProjects.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.tr("empty.recent"))
                        .font(.headline)

                    ForEach(appModel.recentProjects, id: \.path) { url in
                        Button {
                            Task {
                                await appModel.openProject(at: url)
                            }
                        } label: {
                            HStack {
                                Image(systemName: "folder")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(displayName(for: url))
                                        .font(.body.weight(.medium))
                                    Text(url.path)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(16)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if let error = appModel.lastErrorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: 480)
            }
        }
        .id(languageStore.language)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func displayName(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.isEmpty ? url.lastPathComponent : name
    }
}
