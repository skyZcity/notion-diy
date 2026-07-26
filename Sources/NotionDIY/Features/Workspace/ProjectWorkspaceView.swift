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
    @StateObject private var compactLayoutState = WorkspaceCompactLayoutState()
    @StateObject private var editorController = BlockEditorController()
    @StateObject private var previewDeviceState = PreviewDeviceState()
    @StateObject private var aiScrollState = AIChatScrollState()

    init(appModel: AppWorkspaceModel, session: ProjectSession) {
        self.appModel = appModel
        let workspaceStore = ProjectWorkspaceStore(session: session)
        _store = StateObject(wrappedValue: workspaceStore)
        _chatStore = StateObject(wrappedValue: AIChatStore(workspace: workspaceStore))
    }

    var body: some View {
        GeometryReader { geometry in
            let isCompact = geometry.size.width < WorkspaceChrome.compactBreakpoint
            workspaceContent(isCompact: isCompact)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear {
                    compactLayoutState.isCompact = isCompact
                }
                .onChange(of: isCompact) { _, value in
                    compactLayoutState.isCompact = value
                }
        }
        .background(WorkspaceChrome.Surface.window)
        .id(languageStore.language)
        .onChange(of: store.selectedPageID) { _, _ in
            previewDeviceState.selectedDesignNodeID = nil
            previewDeviceState.selectedDesignNodeIDs = []
            store.setCanvasSelectedNodeID(nil)
            layout.closePreviewUtility()
        }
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
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("", selection: Binding(
                    get: { layout.mode },
                    set: { layout.setMode($0) }
                )) {
                    Text(L10n.tr("workspace.mode.prototype")).tag(WorkspaceMode.prototype)
                    Text(L10n.tr("workspace.mode.content")).tag(WorkspaceMode.content)
                }
                .pickerStyle(.segmented)

                if layout.focusTarget == nil {
                    Button(
                        layout.isFileTreeVisible
                            ? L10n.tr("workspace.fileTree.hide")
                            : L10n.tr("workspace.fileTree.show")
                    ) {
                        layout.setFileTreeVisible(!layout.isFileTreeVisible)
                    }

                    if compactLayoutState.isCompact, layout.mode == .prototype {
                        Picker("", selection: Binding(
                            get: { layout.compactPane },
                            set: { layout.setCompactPane($0) }
                        )) {
                            Text(L10n.tr("workspace.compact.ai")).tag(CompactPrototypePane.ai)
                            Text(L10n.tr("workspace.compact.preview")).tag(CompactPrototypePane.preview)
                        }
                        .pickerStyle(.segmented)
                    }

                    if layout.mode == .content {
                        Button(
                            layout.isContentAIVisible
                                ? L10n.tr("workspace.ai.hide")
                                : L10n.tr("workspace.ai.show")
                        ) {
                            layout.setContentAIVisible(!layout.isContentAIVisible)
                        }
                    }
                }

                focusControl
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
    private func workspaceContent(isCompact: Bool) -> some View {
        if let target = layout.focusTarget {
            focusedWorkspace(target)
        } else if layout.mode == .prototype {
            prototypeWorkspace(isCompact: isCompact)
        } else {
            contentWorkspace(isCompact: isCompact)
        }
    }

    @ViewBuilder
    private func prototypeWorkspace(isCompact: Bool) -> some View {
        ZStack {
            if isCompact {
                compactPrototypePane
            } else {
                HSplitView {
                    if layout.isFileTreeVisible {
                        pageTreePane
                    }
                    aiPane
                    previewPane
                }
            }

            if isCompact, layout.isFileTreeVisible {
                pageTreeOverlay
            }
        }
    }

    @ViewBuilder
    private func contentWorkspace(isCompact: Bool) -> some View {
        ZStack {
            if isCompact {
                editorPane
            } else {
                HSplitView {
                    if layout.isFileTreeVisible {
                        pageTreePane
                    }
                    editorPane
                }
            }

            if isCompact, layout.isFileTreeVisible {
                pageTreeOverlay
            }

            if layout.isContentAIVisible {
                aiDrawer
            }
        }
    }

    @ViewBuilder
    private func focusedWorkspace(_ target: WorkspaceFocusTarget) -> some View {
        switch target {
        case .pageTree:
            WorkspacePane(surface: .sidebar) {
                PageTreePane(store: store)
            }
        case .ai:
            WorkspacePane(surface: .sidebar) {
                AIChatPanel(
                    store: chatStore,
                    pageTitle: store.selectedPageTitle,
                    selectedPageID: store.selectedPageID,
                    scrollState: aiScrollState
                )
            }
        case .preview:
            previewPane
        case .editor:
            editorPane
        }
    }

    @ViewBuilder
    private var compactPrototypePane: some View {
        switch layout.compactPane {
        case .ai:
            WorkspacePane(surface: .sidebar) {
                AIChatPanel(
                    store: chatStore,
                    pageTitle: store.selectedPageTitle,
                    selectedPageID: store.selectedPageID,
                    scrollState: aiScrollState
                )
            }
        case .preview:
            previewPane
        }
    }

    private var pageTreePane: some View {
        WorkspacePane(surface: .sidebar) {
            PageTreePane(store: store)
        }
            .frame(minWidth: 180, idealWidth: layout.pageTreeWidth, maxWidth: 480)
            .modifier(PaneWidthReporter { noteWidth(.pageTree, $0) })
    }

    private var pageTreeOverlay: some View {
        WorkspaceOverlayDrawer(
            edge: .leading,
            width: CGFloat(layout.pageTreeWidth),
            onClose: {
                layout.setFileTreeVisible(false)
            }
        ) {
            PageTreePane(store: store)
        }
    }

    private var editorPane: some View {
        WorkspacePane(surface: .content) {
            BlockEditorView(store: store, controller: editorController)
                .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
                .padding(WorkspaceChrome.Spacing.sm)
        }
    }

    private var previewPane: some View {
        WorkspacePane(surface: .canvas) {
            DesignPreviewPane(
                store: store,
                chatStore: chatStore,
                previewDeviceState: previewDeviceState,
                isUtilityDrawerPresented: Binding(
                    get: { layout.isPreviewUtilityVisible },
                    set: { presented in
                        if presented {
                            layout.showPreviewUtility(layout.previewUtilitySection)
                        } else {
                            layout.closePreviewUtility()
                        }
                    }
                ),
                utilitySection: Binding(
                    get: { layout.previewUtilitySection },
                    set: { layout.showPreviewUtility($0) }
                )
            )
            .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
            .padding(WorkspaceChrome.Spacing.sm)
        }
    }

    private var aiPane: some View {
        WorkspacePane(surface: .sidebar) {
            AIChatPanel(
                store: chatStore,
                pageTitle: store.selectedPageTitle,
                selectedPageID: store.selectedPageID,
                scrollState: aiScrollState
            )
        }
        .frame(minWidth: 180, idealWidth: layout.aiWidth, maxWidth: 480)
        .modifier(PaneWidthReporter { noteWidth(.ai, $0) })
    }

    private var aiDrawer: some View {
        WorkspaceOverlayDrawer(
            edge: .trailing,
            width: WorkspaceChrome.aiDrawerWidth,
            onClose: {
                layout.setContentAIVisible(false)
            }
        ) {
            AIChatPanel(
                store: chatStore,
                pageTitle: store.selectedPageTitle,
                selectedPageID: store.selectedPageID,
                scrollState: aiScrollState
            )
        }
    }

    @ViewBuilder
    private var focusControl: some View {
        if layout.focusTarget != nil {
            Button(L10n.tr("workspace.focus.exit")) {
                widthTracker.flush(into: layout)
                layout.clearFocus()
            }
        } else {
            Menu(L10n.tr("workspace.focus")) {
                ForEach(focusTargets, id: \.rawValue) { target in
                    Button(focusTitle(target)) {
                        widthTracker.flush(into: layout)
                        layout.toggleFocus(target)
                    }
                }
            }
        }
    }

    private var focusTargets: [WorkspaceFocusTarget] {
        switch layout.mode {
        case .prototype:
            [.ai, .preview]
        case .content:
            layout.isContentAIVisible ? [.editor, .ai] : [.editor]
        }
    }

    private func focusTitle(_ target: WorkspaceFocusTarget) -> String {
        switch target {
        case .pageTree:
            L10n.tr("workspace.pane.pageTree")
        case .ai:
            L10n.tr("workspace.pane.ai")
        case .preview:
            L10n.tr("workspace.pane.preview")
        case .editor:
            L10n.tr("workspace.pane.editor")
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
            return WorkspaceChrome.Status.destructive
        }
    }
}

@MainActor
private final class WorkspaceCompactLayoutState: ObservableObject {
    @Published var isCompact = false
}

/// Debounced width write-back for HSplitView side panes (avoids @State; CLT lacks SwiftUIMacros).
@MainActor
private final class PaneWidthTracker: ObservableObject {
    enum Pane {
        case pageTree, ai
    }

    private var pendingPageTreeWidth: Double?
    private var pendingAIWidth: Double?
    private var persistTask: Task<Void, Never>?

    func note(_ pane: Pane, _ width: CGFloat, layout: WorkspaceLayoutStore) {
        let value = Double(width)
        let current: Double
        switch pane {
        case .pageTree: current = layout.pageTreeWidth
        case .ai: current = layout.aiWidth
        }
        // Ignore noise / first-layout jitter within ~2pt of the stored ideal.
        guard abs(value - current) > 2 else { return }

        switch pane {
        case .pageTree: pendingPageTreeWidth = value
        case .ai: pendingAIWidth = value
        }
        persistTask?.cancel()
        persistTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            applyPending(into: layout)
        }
    }

    func flush(into layout: WorkspaceLayoutStore) {
        persistTask?.cancel()
        persistTask = nil
        applyPending(into: layout)
    }

    private func applyPending(into layout: WorkspaceLayoutStore) {
        if let pendingPageTreeWidth {
            layout.updatePageTreeWidth(pendingPageTreeWidth)
            self.pendingPageTreeWidth = nil
        }
        if let pendingAIWidth {
            layout.updateAIWidth(pendingAIWidth)
            self.pendingAIWidth = nil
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
        .background(WorkspaceChrome.Surface.window)
    }

    private func displayName(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.isEmpty ? url.lastPathComponent : name
    }
}
