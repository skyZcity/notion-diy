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
    @StateObject private var layout = WorkspaceLayoutStore()
    @StateObject private var widthTracker = PaneWidthTracker()

    init(appModel: AppWorkspaceModel, session: ProjectSession) {
        self.appModel = appModel
        let workspaceStore = ProjectWorkspaceStore(session: session)
        _store = StateObject(wrappedValue: workspaceStore)
        _chatStore = StateObject(wrappedValue: AIChatStore(workspace: workspaceStore))
    }

    var body: some View {
        Group {
            if let pane = layout.exclusivePane {
                exclusiveContent(pane)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    if layout.pageTreeVisible {
                        PageTreePane(store: store)
                            .frame(minWidth: 180, idealWidth: layout.pageTreeWidth, maxWidth: 480)
                            .modifier(PaneWidthReporter { noteWidth(.pageTree, $0) })
                            .background(WorkspaceChrome.sidebarBackground)
                    }
                    if layout.editorVisible {
                        BlockEditorView(store: store)
                            .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
                            .padding(WorkspaceChrome.spacingS)
                            .background(WorkspaceChrome.contentBackground)
                    }
                    if layout.previewVisible {
                        DesignPreviewPane(store: store, chatStore: chatStore)
                            .frame(minWidth: 240, idealWidth: layout.previewWidth, maxWidth: .infinity)
                            // Measure before padding so persisted idealWidth matches the frame, not frame+24.
                            .modifier(PaneWidthReporter { noteWidth(.preview, $0) })
                            .padding(WorkspaceChrome.spacingS)
                            .background(WorkspaceChrome.canvasBackground)
                    }
                    if layout.aiVisible {
                        AIChatPanel(
                            store: chatStore,
                            pageTitle: store.selectedPageTitle,
                            selectedPageID: store.selectedPageID
                        )
                        .frame(minWidth: 180, idealWidth: layout.aiWidth, maxWidth: 480)
                        .modifier(PaneWidthReporter { noteWidth(.ai, $0) })
                        .background(WorkspaceChrome.sidebarBackground)
                    }
                }
            }
        }
        .background(WorkspaceChrome.windowBackground)
        .id(languageStore.language)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Text(store.projectTitle)
                    .font(.headline)
                    .lineLimit(1)
                Text(saveStatusText)
                    .foregroundStyle(saveStatusColor)
                    .lineLimit(1)
                if let pageTitle = store.selectedPageTitle {
                    Text(pageTitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu(L10n.tr("workspace.panes")) {
                    Toggle(L10n.tr("workspace.pane.pageTree"), isOn: bindingVisible(.pageTree))
                    Toggle(L10n.tr("workspace.pane.editor"), isOn: bindingVisible(.editor))
                    Toggle(L10n.tr("workspace.pane.preview"), isOn: bindingVisible(.preview))
                    Toggle(L10n.tr("workspace.pane.ai"), isOn: bindingVisible(.ai))
                    Divider()
                    ForEach(WorkspacePaneID.allCases) { pane in
                        Button(
                            layout.exclusivePane == pane
                                ? L10n.tr("workspace.exclusiveExit")
                                : L10n.tr("workspace.exclusive") + " — " + paneTitle(pane)
                        ) {
                            widthTracker.flush(into: layout)
                            layout.toggleExclusive(pane)
                        }
                    }
                }
            }
        }
        .onAppear {
            let workspaceStore = store
            appModel.flushHandler = { [weak workspaceStore] in
                guard let workspaceStore else { return true }
                return await workspaceStore.flush()
            }
        }
        .onDisappear {
            widthTracker.flush(into: layout)
            appModel.flushHandler = nil
        }
        .overlay {
            if store.isSearchPalettePresented {
                SearchPalette(store: store)
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .sheet(isPresented: Binding(
            get: { store.isPageOverviewPresented },
            set: { presented in
                if presented {
                    store.openPageOverview()
                } else {
                    store.closePageOverview()
                }
            }
        )) {
            PageOverviewPane(store: store)
        }
        .focusedSceneValue(
            \.searchCommands,
            SearchCommandActions(openSearch: {
                store.openSearchPalette()
            })
        )
        .background {
            Button("") {
                store.openPageOverview()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func exclusiveContent(_ pane: WorkspacePaneID) -> some View {
        switch pane {
        case .pageTree:
            PageTreePane(store: store)
                .background(WorkspaceChrome.sidebarBackground)
        case .editor:
            BlockEditorView(store: store)
                .padding(WorkspaceChrome.spacingS)
                .background(WorkspaceChrome.contentBackground)
        case .preview:
            DesignPreviewPane(store: store, chatStore: chatStore)
                .padding(WorkspaceChrome.spacingS)
                .background(WorkspaceChrome.canvasBackground)
        case .ai:
            AIChatPanel(
                store: chatStore,
                pageTitle: store.selectedPageTitle,
                selectedPageID: store.selectedPageID
            )
            .background(WorkspaceChrome.sidebarBackground)
        }
    }

    private func bindingVisible(_ pane: WorkspacePaneID) -> Binding<Bool> {
        Binding(
            get: {
                switch pane {
                case .pageTree: layout.pageTreeVisible
                case .editor: layout.editorVisible
                case .preview: layout.previewVisible
                case .ai: layout.aiVisible
                }
            },
            set: { layout.setVisible(pane, $0) }
        )
    }

    private func paneTitle(_ pane: WorkspacePaneID) -> String {
        switch pane {
        case .pageTree: L10n.tr("workspace.pane.pageTree")
        case .editor: L10n.tr("workspace.pane.editor")
        case .preview: L10n.tr("workspace.pane.preview")
        case .ai: L10n.tr("workspace.pane.ai")
        }
    }

    private func noteWidth(_ pane: PaneWidthTracker.Pane, _ width: CGFloat) {
        widthTracker.note(pane, width, layout: layout)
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
}

/// Debounced width write-back for HSplitView side panes (avoids @State; CLT lacks SwiftUIMacros).
@MainActor
private final class PaneWidthTracker: ObservableObject {
    enum Pane {
        case pageTree, preview, ai
    }

    private var pendingPageTreeWidth: Double?
    private var pendingPreviewWidth: Double?
    private var pendingAIWidth: Double?
    private var persistTask: Task<Void, Never>?

    func note(_ pane: Pane, _ width: CGFloat, layout: WorkspaceLayoutStore) {
        let value = Double(width)
        let current: Double
        switch pane {
        case .pageTree: current = layout.pageTreeWidth
        case .preview: current = layout.previewWidth
        case .ai: current = layout.aiWidth
        }
        // Ignore noise / first-layout jitter within ~2pt of the stored ideal.
        guard abs(value - current) > 2 else { return }

        switch pane {
        case .pageTree: pendingPageTreeWidth = value
        case .preview: pendingPreviewWidth = value
        case .ai: pendingAIWidth = value
        }
        persistTask?.cancel()
        persistTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            applyPending(into: layout)
            layout.persistWidths()
        }
    }

    func flush(into layout: WorkspaceLayoutStore) {
        persistTask?.cancel()
        persistTask = nil
        applyPending(into: layout)
        layout.persistWidths()
    }

    private func applyPending(into layout: WorkspaceLayoutStore) {
        if let pendingPageTreeWidth {
            layout.pageTreeWidth = pendingPageTreeWidth
        }
        if let pendingPreviewWidth {
            layout.previewWidth = pendingPreviewWidth
        }
        if let pendingAIWidth {
            layout.aiWidth = pendingAIWidth
        }
    }
}

private struct PaneWidthReporter: ViewModifier {
    let onWidth: (CGFloat) -> Void

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { geo in
                Color.clear
                    // Skip onAppear so first-layout / constraint widths do not overwrite prefs.
                    .onChange(of: geo.size.width) { _, newWidth in
                        onWidth(newWidth)
                    }
            }
        )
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
                ChromeCard {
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
                }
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
        .background(WorkspaceChrome.windowBackground)
    }

    private func displayName(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.isEmpty ? url.lastPathComponent : name
    }
}
