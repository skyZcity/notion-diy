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
    @StateObject private var compactLayoutState = WorkspaceCompactLayoutState()
    @StateObject private var editorController = BlockEditorController()
    @StateObject private var previewDeviceState = PreviewDeviceState()
    @StateObject private var aiScrollState = AIChatScrollState()
    @StateObject private var paneResizeState = WorkspacePaneResizeState()
    @StateObject private var overlayExitState = WorkspaceOverlayExitState()

    init(appModel: AppWorkspaceModel, session: ProjectSession) {
        self.appModel = appModel
        let workspaceStore = ProjectWorkspaceStore(session: session)
        _store = StateObject(wrappedValue: workspaceStore)
        _chatStore = StateObject(wrappedValue: AIChatStore(workspace: workspaceStore))
    }

    var body: some View {
        GeometryReader { geometry in
            let isCompact = WorkspaceDesktopLayoutPolicy.usesCompactLayout(
                containerWidth: geometry.size.width
            )
            workspaceContent(
                isCompact: isCompact,
                containerWidth: geometry.size.width
            )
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
        .onChange(of: store.selectedPageID) { _, newPageID in
            editorController.pageDidChange(to: newPageID)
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
            editorController.attach(to: store)
            let workspaceStore = store
            let stableEditorController = editorController
            appModel.flushHandler = { [weak workspaceStore, weak stableEditorController] in
                stableEditorController?.flushAllDrafts()
                guard let workspaceStore else { return true }
                return await workspaceStore.flush()
            }
        }
        .onDisappear {
            editorController.editorDidDisappear()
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
        .onExitCommand {
            handleWorkspaceDrawerExit()
        }
    }

    @ViewBuilder
    private func workspaceContent(
        isCompact: Bool,
        containerWidth: CGFloat
    ) -> some View {
        if let target = layout.focusTarget {
            focusedWorkspace(target)
        } else if layout.mode == .prototype {
            prototypeWorkspace(
                isCompact: isCompact,
                containerWidth: containerWidth
            )
        } else {
            contentWorkspace(
                isCompact: isCompact,
                containerWidth: containerWidth
            )
        }
    }

    @ViewBuilder
    private func prototypeWorkspace(
        isCompact: Bool,
        containerWidth: CGFloat
    ) -> some View {
        ZStack {
            if isCompact {
                compactPrototypePane
            } else {
                desktopWorkspace(
                    mode: .prototype,
                    containerWidth: containerWidth
                )
            }

            if isCompact, layout.isFileTreeVisible {
                pageTreeOverlay
            }
        }
    }

    @ViewBuilder
    private func contentWorkspace(
        isCompact: Bool,
        containerWidth: CGFloat
    ) -> some View {
        ZStack {
            if isCompact {
                editorPane
            } else {
                desktopWorkspace(
                    mode: .content,
                    containerWidth: containerWidth
                )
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
    private func desktopWorkspace(
        mode: WorkspaceMode,
        containerWidth: CGFloat
    ) -> some View {
        let allocation = WorkspaceDesktopLayoutPolicy.allocation(
            containerWidth: containerWidth,
            mode: mode,
            isFileTreeVisible: layout.isFileTreeVisible,
            pageTreeWidth: paneResizeState.effectiveWidth(
                for: .pageTree,
                savedWidth: layout.pageTreeWidth
            ),
            aiWidth: paneResizeState.effectiveWidth(
                for: .ai,
                savedWidth: layout.aiWidth
            )
        )

        HStack(spacing: 0) {
            if let pageTreeWidth = allocation.pageTreeWidth {
                pageTreePane
                    .frame(width: pageTreeWidth)
                pageTreeDivider
            }

            if let aiWidth = allocation.aiWidth {
                aiPane
                    .frame(width: aiWidth)
                aiDivider
            }

            if mode == .prototype {
                previewPane
                    .frame(
                        minWidth: WorkspaceDesktopLayoutPolicy.minimumMainWidth,
                        maxWidth: .infinity
                    )
            } else {
                editorPane
                    .frame(
                        minWidth: WorkspaceDesktopLayoutPolicy.minimumMainWidth,
                        maxWidth: .infinity
                    )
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
    }

    private var pageTreeOverlay: some View {
        WorkspaceOverlayDrawer(
            edge: .leading,
            width: CGFloat(layout.pageTreeWidth),
            onClose: {
                handleWorkspaceDrawerExit()
            }
        ) {
            PageTreePane(store: store)
        }
    }

    private var editorPane: some View {
        BlockEditorView(store: store, controller: editorController)
            .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
    }

    private var previewPane: some View {
        WorkspacePane(surface: .canvas) {
            DesignPreviewPane(
                store: store,
                chatStore: chatStore,
                previewDeviceState: previewDeviceState,
                onUtilityDrawerExit: {
                    handleWorkspaceDrawerExit()
                },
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
    }

    private var pageTreeDivider: some View {
        WorkspaceSplitDivider(
            pane: .pageTree,
            width: paneResizeState.effectiveWidth(
                for: .pageTree,
                savedWidth: layout.pageTreeWidth
            ),
            accessibilityLabel: L10n.tr("workspace.pane.pageTree"),
            onResize: { paneResizeState.update(.pageTree, width: $0) },
            onCommit: {
                paneResizeState.update(.pageTree, width: $0)
                if let width = paneResizeState.commit(.pageTree) {
                    persistDividerWidth(.pageTree, proposedWidth: width)
                }
            },
            onCancel: { paneResizeState.cancel(.pageTree) }
        )
    }

    private var aiDivider: some View {
        WorkspaceSplitDivider(
            pane: .ai,
            width: paneResizeState.effectiveWidth(
                for: .ai,
                savedWidth: layout.aiWidth
            ),
            accessibilityLabel: L10n.tr("workspace.pane.ai"),
            onResize: { paneResizeState.update(.ai, width: $0) },
            onCommit: {
                paneResizeState.update(.ai, width: $0)
                if let width = paneResizeState.commit(.ai) {
                    persistDividerWidth(.ai, proposedWidth: width)
                }
            },
            onCancel: { paneResizeState.cancel(.ai) }
        )
    }

    private var aiDrawer: some View {
        WorkspaceOverlayDrawer(
            edge: .trailing,
            width: WorkspaceChrome.aiDrawerWidth,
            onClose: {
                handleWorkspaceDrawerExit()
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
                layout.clearFocus()
            }
        } else {
            Menu(L10n.tr("workspace.focus")) {
                ForEach(focusTargets, id: \.rawValue) { target in
                    Button(focusTitle(target)) {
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

    private func persistDividerWidth(
        _ pane: WorkspaceDesktopLayoutPolicy.Pane,
        proposedWidth: Double
    ) {
        guard let width = WorkspaceDesktopLayoutPolicy.persistedWidth(
            pane: pane,
            proposedWidth: proposedWidth,
            origin: .dividerInteraction
        ) else {
            return
        }

        switch pane {
        case .pageTree:
            layout.updatePageTreeWidth(width)
        case .ai:
            layout.updateAIWidth(width)
        }
    }

    private func handleWorkspaceDrawerExit() {
        overlayExitState.perform {
            guard !store.isSearchPalettePresented else { return }
            let isCompact = compactLayoutState.isCompact
            guard let topmostDrawer = WorkspaceOverlayDismissalPolicy.topmostVisibleDrawer(
                preferences: layout.preferences,
                isCompact: isCompact
            ) else {
                return
            }
            layout.dismissVisibleDrawer(topmostDrawer, isCompact: isCompact)
        }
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

@MainActor
private final class WorkspacePaneResizeState: ObservableObject {
    @Published private var session = WorkspacePaneResizeSession()

    func update(_ pane: WorkspaceDesktopLayoutPolicy.Pane, width: Double) {
        session.update(pane, width: width)
    }

    func cancel(_ pane: WorkspaceDesktopLayoutPolicy.Pane) {
        session.cancel(pane)
    }

    func commit(_ pane: WorkspaceDesktopLayoutPolicy.Pane) -> Double? {
        session.commit(pane)
    }

    func effectiveWidth(
        for pane: WorkspaceDesktopLayoutPolicy.Pane,
        savedWidth: Double
    ) -> Double {
        session.effectiveWidth(for: pane, savedWidth: savedWidth)
    }
}

@MainActor
private final class WorkspaceOverlayExitState: ObservableObject {
    private var gate = WorkspaceExitCommandGate()
    private var resetTask: Task<Void, Never>?

    func perform(_ action: () -> Void) {
        guard gate.begin() else { return }
        action()
        resetTask?.cancel()
        resetTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard !Task.isCancelled else { return }
            self?.gate.reset()
        }
    }
}

private struct WorkspaceSplitDivider: View {
    let pane: WorkspaceDesktopLayoutPolicy.Pane
    let width: Double
    let accessibilityLabel: String
    let onResize: (Double) -> Void
    let onCommit: (Double) -> Void
    let onCancel: () -> Void
    @StateObject private var dragState = WorkspaceDividerDragState()

    var body: some View {
        Divider()
            .frame(width: WorkspaceDesktopLayoutPolicy.dividerWidth)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        onResize(resizedWidth(translation: value.translation.width))
                    }
                    .onEnded { value in
                        let finalWidth = resizedWidth(translation: value.translation.width)
                        dragState.startingWidth = nil
                        onCommit(finalWidth)
                    }
            )
            .focusable()
            .onKeyPress(.leftArrow) {
                adjust(by: -10)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                adjust(by: 10)
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(Text("\(Int(width.rounded()))"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    adjust(by: 10)
                case .decrement:
                    adjust(by: -10)
                @unknown default:
                    break
                }
            }
            .onDisappear {
                dragState.startingWidth = nil
                onCancel()
            }
    }

    private func resizedWidth(translation: CGFloat) -> Double {
        let startingWidth = dragState.startingWidth ?? width
        if dragState.startingWidth == nil {
            dragState.startingWidth = startingWidth
        }
        return WorkspaceDesktopLayoutPolicy.resizedWidth(
            pane: pane,
            startingWidth: startingWidth,
            translation: translation
        )
    }

    private func adjust(by amount: Double) {
        onCommit(
            WorkspaceDesktopLayoutPolicy.resizedWidth(
                pane: pane,
                startingWidth: width,
                translation: amount
            )
        )
    }
}

@MainActor
private final class WorkspaceDividerDragState: ObservableObject {
    var startingWidth: Double?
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
