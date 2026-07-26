import AppKit
import NotionDIYCore
import SwiftUI

private enum PreviewUtilityGroup: CaseIterable, Hashable {
    case inspector
    case colorTokens
    case numberTokens
    case components
    case projectLibrary
}

@MainActor
final class PreviewDeviceState: ObservableObject {
    @Published var previewDevice: DesignPreviewDevice = .phone
    @Published var isAddTokenPresented = false
    @Published var tokenNameDraft = ""
    @Published var tokenColorDraft = "#2563EB"
    @Published var isAddNumberTokenPresented = false
    @Published var numberTokenNameDraft = ""
    @Published var numberTokenValueDraft = "16"
    @Published var selectedDesignNodeID: UUID?
    @Published var selectedDesignNodeIDs: [UUID] = []
    @Published var inspectorFill = ""
    @Published var inspectorText = ""
    @Published var inspectorX = ""
    @Published var inspectorY = ""
    @Published var inspectorWidth = ""
    @Published var inspectorHeight = ""
    @Published var inspectorOpacity = ""
    @Published var inspectorStroke = ""
    @Published var inspectorStrokeWidth = ""
    @Published var interactionMode: DesignPreviewInteractionMode = .edit
    @Published var inspectorFontSize = ""
    @Published var inspectorCornerRadius = ""
    @Published var inspectorHoverFill = ""
    @Published var inspectorPressFill = ""
    @Published var inspectorTransitionMs = ""
    @Published var inspectorLinkURL = ""
    @Published var inspectorLinkPageID = ""
    @Published var isInspectorSyncing = false
    @Published fileprivate var expandedUtilityGroups = Set(PreviewUtilityGroup.allCases)
}

struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @ObservedObject var chatStore: AIChatStore
    @ObservedObject var previewDeviceState: PreviewDeviceState
    @Binding var isUtilityDrawerPresented: Bool
    @Binding var utilitySection: PreviewUtilitySection

    private var previewDevice: DesignPreviewDevice {
        previewDeviceState.previewDevice
    }

    private var activeProposal: DesignChangeSet? {
        chatStore.activeDesignProposalForSelectedPage
    }

    private var activeHTMLProposal: DesignHTMLChangeSet? {
        chatStore.activeHTMLProposalForSelectedPage
    }

    private var hasPendingProposal: Bool {
        activeProposal != nil || activeHTMLProposal != nil
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            VStack(spacing: 0) {
                PaneHeader(
                    title: previewTitle,
                    subtitle: L10n.tr("design.subtitle")
                ) {
                    EmptyView()
                }

                previewToolbar

                GlassPanel {
                    previewContent
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if isUtilityDrawerPresented {
                previewUtilityDrawer
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: store.selectedPageID) { _, _ in
            clearDesignNodeSelection()
            isUtilityDrawerPresented = false
        }
        .alert(
            "添加颜色令牌",
            isPresented: Binding(
                get: { previewDeviceState.isAddTokenPresented },
                set: { previewDeviceState.isAddTokenPresented = $0 }
            )
        ) {
            TextField(
                "名称（如 accent）",
                text: Binding(
                    get: { previewDeviceState.tokenNameDraft },
                    set: { previewDeviceState.tokenNameDraft = $0 }
                )
            )
            TextField(
                "颜色（#RRGGBB）",
                text: Binding(
                    get: { previewDeviceState.tokenColorDraft },
                    set: { previewDeviceState.tokenColorDraft = $0 }
                )
            )
            Button("取消", role: .cancel) {}
            Button("添加") {
                store.upsertDesignToken(
                    name: previewDeviceState.tokenNameDraft,
                    color: previewDeviceState.tokenColorDraft
                )
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("节点 fill 可写 $名称 引用此令牌。")
        }
        .alert(
            "添加数字令牌",
            isPresented: Binding(
                get: { previewDeviceState.isAddNumberTokenPresented },
                set: { previewDeviceState.isAddNumberTokenPresented = $0 }
            )
        ) {
            TextField(
                "名称（如 space.md）",
                text: Binding(
                    get: { previewDeviceState.numberTokenNameDraft },
                    set: { previewDeviceState.numberTokenNameDraft = $0 }
                )
            )
            TextField(
                "数值",
                text: Binding(
                    get: { previewDeviceState.numberTokenValueDraft },
                    set: { previewDeviceState.numberTokenValueDraft = $0 }
                )
            )
            Button("取消", role: .cancel) {}
            Button("添加") {
                let raw = previewDeviceState.numberTokenValueDraft
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let value = Double(raw) {
                    store.upsertDesignNumberToken(
                        name: previewDeviceState.numberTokenNameDraft,
                        value: value
                    )
                }
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("节点可用 widthToken 等字段写 $名称 引用。")
        }
    }

    private var previewTitle: String {
        activeProposal != nil && activeHTMLProposal != nil
            ? L10n.tr("design.compare.jsonHtml")
            : (hasPendingProposal ? L10n.tr("design.pendingTitle") : L10n.tr("design.title"))
    }

    private var previewToolbar: some View {
        PaneToolbar {
            if showsDevicePicker {
                Picker("", selection: $previewDeviceState.previewDevice) {
                    ForEach(DesignPreviewDevice.allCases, id: \.self) { device in
                        Text(deviceTitle(device)).tag(device)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 280)
            }

            if showsDevicePicker {
                Picker("", selection: $previewDeviceState.interactionMode) {
                    Text(L10n.tr("design.mode.edit")).tag(DesignPreviewInteractionMode.edit)
                    Text(L10n.tr("design.mode.play")).tag(DesignPreviewInteractionMode.play)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
            }

            Spacer(minLength: WorkspaceChrome.Spacing.xs)

            Button {
                toggleUtilitySection(.inspector)
            } label: {
                Label(
                    L10n.tr("workspace.preview.inspector"),
                    systemImage: "slider.horizontal.3"
                )
            }
            .controlSize(.small)
            .accessibilityAddTraits(
                isUtilityDrawerPresented && utilitySection == .inspector
                    ? .isSelected
                    : []
            )

            Button {
                toggleUtilitySection(.resources)
            } label: {
                Label(
                    L10n.tr("workspace.preview.resources"),
                    systemImage: "square.grid.2x2"
                )
            }
            .controlSize(.small)
            .accessibilityAddTraits(
                isUtilityDrawerPresented && utilitySection == .resources
                    ? .isSelected
                    : []
            )

            Menu(L10n.tr("workspace.more")) {
                if canExportDesign {
                    Button(L10n.tr("design.export.button")) {
                        exportDesignHTML()
                    }
                    Button(L10n.tr("design.reviewExport.button")) {
                        exportDesignReviewPack()
                    }
                    Button("导出 SwiftUI…") {
                        exportGeneratedSwiftUI()
                    }
                    Button("导出 React…") {
                        exportGeneratedReact()
                    }
                }

                Button {
                    chatStore.sendDualDesignCompare(pageTitle: store.selectedPageTitle)
                } label: {
                    Label(
                        L10n.tr("ai.dualDesign.button"),
                        systemImage: "rectangle.split.2x1"
                    )
                }
                .disabled(chatStore.isSending || store.selectedPageID == nil)
                .help(L10n.tr("ai.dualDesign.help"))
            }
            .controlSize(.small)
        }
    }

    private func toggleUtilitySection(_ section: PreviewUtilitySection) {
        if isUtilityDrawerPresented, utilitySection == section {
            isUtilityDrawerPresented = false
        } else {
            utilitySection = section
        }
    }

    private var showsDevicePicker: Bool {
        store.selectedPageID != nil
            && (
                hasPendingProposal
                    || store.designForSelectedPage() != nil
                    || store.htmlDesignForSelectedPage() != nil
            )
            && store.selectedPageDesignIssue == nil
    }

    private var canExportDesign: Bool {
        store.selectedPageID != nil
            && store.designForSelectedPage() != nil
            && store.selectedPageDesignIssue == nil
    }

    @ViewBuilder
    private var previewContent: some View {
        if store.selectedPageID == nil {
            selectPageState
        } else if let proposal = activeProposal, let htmlProposal = activeHTMLProposal {
            jsonHTMLCompareState(json: proposal, html: htmlProposal)
        } else if let proposal = activeProposal {
            comparisonState(proposal: proposal)
        } else if let htmlProposal = activeHTMLProposal {
            htmlComparisonState(proposal: htmlProposal)
        } else if let issue = store.selectedPageDesignIssue {
            errorState(issue)
        } else if let html = store.htmlDesignForSelectedPage() {
            htmlDesignState(html)
        } else if let design = store.designForSelectedPage() {
            designState(design)
        } else {
            emptyState
        }
    }

    private func jsonHTMLCompareState(
        json: DesignChangeSet,
        html: DesignHTMLChangeSet
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.compare.jsonHtml"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    jsonProposalPane(json)
                    htmlProposalPane(html)
                }
                VStack(spacing: 12) {
                    jsonProposalPane(json)
                    htmlProposalPane(html)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    private func jsonProposalPane(_ proposal: DesignChangeSet) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.compare.jsonPane"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            deviceChrome {
                designWebView(
                    design: proposal.document,
                    interactionMode: .play,
                    onMoveNode: nil
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func htmlComparisonState(proposal: DesignHTMLChangeSet) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                currentPane
                htmlProposalPane(proposal)
            }
            VStack(spacing: 12) {
                currentPane
                htmlProposalPane(proposal)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    private func htmlProposalPane(_ proposal: DesignHTMLChangeSet) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.compare.htmlPane"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            deviceChrome {
                DesignHTMLWebView(html: proposal.html, device: previewDevice)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func comparisonState(proposal: DesignChangeSet) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                currentPane
                proposalPane(proposal.document)
            }
            VStack(spacing: 12) {
                currentPane
                proposalPane(proposal.document)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    @ViewBuilder
    private var currentPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.current"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            if let issue = store.selectedPageDesignIssue {
                pendingCurrentIssueState(issue)
            } else if let html = store.htmlDesignForSelectedPage() {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("design.htmlReadonly"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    deviceChrome {
                        DesignHTMLWebView(html: html.html, device: previewDevice)
                    }
                    htmlAnnotationList
                }
            } else if let design = store.designForSelectedPage() {
                deviceChrome {
                    currentDesignWebView(design: design)
                }
            } else {
                pendingCurrentEmptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var htmlAnnotationList: some View {
        let annotations: [(text: String, targetNodeID: UUID?)] = {
            guard let pageID = store.selectedPageID else { return [] }
            return store.pageAnnotations(for: pageID)
        }()
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.tr("design.annotations.title"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if annotations.isEmpty {
                Text(L10n.tr("design.annotations.empty"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(Array(annotations.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 6, height: 6)
                            .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.text.isEmpty ? "—" : item.text)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Text(
                                item.targetNodeID.map { String($0.uuidString.prefix(8)) + "…" }
                                    ?? L10n.tr("design.annotations.pageLevel")
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func designWebView(
        design: DesignDocument,
        interactionMode: DesignPreviewInteractionMode,
        onMoveNode: ((UUID, Double, Double) -> Void)?
    ) -> some View {
        DesignWebView(
            design: design,
            library: store.projectComponentLibrary,
            device: previewDevice,
            selectedNodeIDs: previewDeviceState.selectedDesignNodeIDs,
            annotationHighlights: store.designAnnotationHighlights.map {
                (nodeID: $0.nodeID, label: $0.label)
            },
            interactionMode: interactionMode,
            onOpenPage: { store.selectPage($0) },
            onSelectNodes: { selectDesignNodes($0) },
            onMoveNode: onMoveNode,
            onGroupNodes: { groupSelectedNodes($0) },
            onUngroupNode: { ungroupSelectedNode($0) },
            onDeleteNodes: { deleteSelectedNodes($0) },
            onCopyNodesJSON: { copySelectedNodesJSON($0) }
        )
    }

    private func currentDesignWebView(design: DesignDocument) -> some View {
        designWebView(
            design: design,
            interactionMode: previewDeviceState.interactionMode,
            onMoveNode: { nodeID, x, y in
                handleMoveNode(id: nodeID, x: x, y: y)
            }
        )
    }

    private func proposalPane(_ document: DesignDocument) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("design.proposal"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            deviceChrome {
                // Proposal preview must not write back into the saved design.
                // Play mode keeps links usable without drag/edit.
                designWebView(
                    design: document,
                    interactionMode: .play,
                    onMoveNode: nil
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var selectPageState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sidebar.left")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.selectPage"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.empty"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.tr("design.createSample")) {
                store.createSampleDesignForSelectedPage()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private var pendingCurrentEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(L10n.tr("design.empty"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pendingCurrentIssueState(_ issue: ProjectIssue) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(L10n.tr("design.error", designIssueMessage(issue)))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func designState(_ design: DesignDocument) -> some View {
        VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.sm) {
            Text(design.name)
                .font(WorkspaceChrome.Typography.paneTitle)

            deviceChrome {
                currentDesignWebView(design: design)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    private func htmlDesignState(_ document: DesignHTMLDocument) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(document.name)
                .font(.headline)
            Text(L10n.tr("design.htmlReadonly"))
                .font(.caption)
                .foregroundStyle(.secondary)
            deviceChrome {
                DesignHTMLWebView(html: document.html, device: previewDevice)
            }
            htmlAnnotationList
        }
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
    }

    private var previewUtilityDrawer: some View {
        WorkspaceOverlayDrawer(
            edge: .trailing,
            width: WorkspaceChrome.previewUtilityWidth,
            onClose: {
                isUtilityDrawerPresented = false
            }
        ) {
            VStack(spacing: 0) {
                Picker("", selection: $utilitySection) {
                    Text(L10n.tr("workspace.preview.inspector"))
                        .tag(PreviewUtilitySection.inspector)
                    Text(L10n.tr("workspace.preview.resources"))
                        .tag(PreviewUtilitySection.resources)
                }
                .pickerStyle(.segmented)
                .padding(WorkspaceChrome.Spacing.md)

                Divider()

                previewUtilityContent
            }
        }
    }

    @ViewBuilder
    private var previewUtilityContent: some View {
        if let design = store.designForSelectedPage() {
            switch utilitySection {
            case .inspector:
                nodeInspectorSection(design)
            case .resources:
                resourcesSections(design)
            }
        } else {
            WorkspaceEmptyState(
                systemImage: "rectangle.dashed",
                title: L10n.tr("design.empty")
            )
        }
    }

    private func resourcesSections(_ design: DesignDocument) -> some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.sm) {
                tokensSection(design)
                numberTokensSection(design)
                componentsSection(design)
                projectLibrarySection()
            }
            .padding(WorkspaceChrome.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func nodeInspectorSection(_ design: DesignDocument) -> some View {
        if let nodeID = previewDeviceState.selectedDesignNodeID,
           let node = design.node(id: nodeID)
        {
            WorkspaceScrollView {
                InspectorSection(
                    title: "\(L10n.tr("workspace.preview.inspector")) · \(node.name ?? node.type.rawValue)",
                    isExpanded: utilityGroupBinding(.inspector)
                ) {
                    VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                        Text("类型：\(node.type.rawValue)")
                            .font(WorkspaceChrome.Typography.caption)
                            .foregroundStyle(.secondary)
                        if let name = node.name, !name.isEmpty {
                            Text("名称：\(name)")
                                .font(WorkspaceChrome.Typography.caption)
                                .foregroundStyle(.secondary)
                        }

                        TextField(
                            "fill",
                            text: Binding(
                                get: { previewDeviceState.inspectorFill },
                                set: { previewDeviceState.inspectorFill = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(previewDeviceState.interactionMode == .play)
                        .onSubmit { commitInspectorFill() }
                        .onChange(of: previewDeviceState.inspectorFill) { _, _ in
                            guard !previewDeviceState.isInspectorSyncing else { return }
                            commitInspectorFill()
                        }

                        if node.type == .text {
                            TextField(
                                "text",
                                text: Binding(
                                    get: { previewDeviceState.inspectorText },
                                    set: { previewDeviceState.inspectorText = $0 }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .disabled(previewDeviceState.interactionMode == .play)
                            .onSubmit { commitInspectorText() }
                            .onChange(of: previewDeviceState.inspectorText) { _, _ in
                                guard !previewDeviceState.isInspectorSyncing else { return }
                                commitInspectorText()
                            }
                        }

                        HStack(spacing: 8) {
                            inspectorNumberField("x", value: $previewDeviceState.inspectorX) {
                                commitInspectorGeometry()
                            }
                            inspectorNumberField("y", value: $previewDeviceState.inspectorY) {
                                commitInspectorGeometry()
                            }
                        }
                        HStack(spacing: 8) {
                            inspectorNumberField("width", value: $previewDeviceState.inspectorWidth) {
                                commitInspectorGeometry()
                            }
                            inspectorNumberField("height", value: $previewDeviceState.inspectorHeight) {
                                commitInspectorGeometry()
                            }
                        }
                        HStack(spacing: 8) {
                            inspectorNumberField("opacity", value: $previewDeviceState.inspectorOpacity) {
                                commitInspectorStyle()
                            }
                            inspectorNumberField("strokeWidth", value: $previewDeviceState.inspectorStrokeWidth) {
                                commitInspectorStyle()
                            }
                        }
                        TextField(
                            "stroke",
                            text: Binding(
                                get: { previewDeviceState.inspectorStroke },
                                set: { previewDeviceState.inspectorStroke = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(previewDeviceState.interactionMode == .play)
                        .onSubmit { commitInspectorStyle() }
                        .onChange(of: previewDeviceState.inspectorStroke) { _, _ in
                            guard !previewDeviceState.isInspectorSyncing else { return }
                            commitInspectorStyle()
                        }

                        if node.type == .text {
                            inspectorNumberField("fontSize", value: $previewDeviceState.inspectorFontSize) {
                                commitInspectorTypography()
                            }
                        }

                        if node.type == .rect {
                            inspectorNumberField("cornerRadius", value: $previewDeviceState.inspectorCornerRadius) {
                                commitInspectorCornerRadius()
                            }
                        }

                        HStack(spacing: 8) {
                            TextField(
                                "hoverFill",
                                text: Binding(
                                    get: { previewDeviceState.inspectorHoverFill },
                                    set: { previewDeviceState.inspectorHoverFill = $0 }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .disabled(previewDeviceState.interactionMode == .play)
                            .onSubmit { commitInspectorInteraction() }
                            .onChange(of: previewDeviceState.inspectorHoverFill) { _, _ in
                                guard !previewDeviceState.isInspectorSyncing else { return }
                                commitInspectorInteraction()
                            }

                            TextField(
                                "pressFill",
                                text: Binding(
                                    get: { previewDeviceState.inspectorPressFill },
                                    set: { previewDeviceState.inspectorPressFill = $0 }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .disabled(previewDeviceState.interactionMode == .play)
                            .onSubmit { commitInspectorInteraction() }
                            .onChange(of: previewDeviceState.inspectorPressFill) { _, _ in
                                guard !previewDeviceState.isInspectorSyncing else { return }
                                commitInspectorInteraction()
                            }
                        }

                        inspectorNumberField(
                            "transitionMs",
                            value: $previewDeviceState.inspectorTransitionMs
                        ) {
                            commitInspectorInteraction()
                        }

                        TextField(
                            "linkURL",
                            text: Binding(
                                get: { previewDeviceState.inspectorLinkURL },
                                set: { previewDeviceState.inspectorLinkURL = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(previewDeviceState.interactionMode == .play)
                        .onSubmit { commitInspectorInteraction() }
                        .onChange(of: previewDeviceState.inspectorLinkURL) { _, _ in
                            guard !previewDeviceState.isInspectorSyncing else { return }
                            commitInspectorInteraction()
                        }

                        TextField(
                            "linkPageID",
                            text: Binding(
                                get: { previewDeviceState.inspectorLinkPageID },
                                set: { previewDeviceState.inspectorLinkPageID = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(previewDeviceState.interactionMode == .play)
                        .onSubmit { commitInspectorInteraction() }
                        .onChange(of: previewDeviceState.inspectorLinkPageID) { _, _ in
                            guard !previewDeviceState.isInspectorSyncing else { return }
                            commitInspectorInteraction()
                        }

                        Button("清除选中") {
                            clearDesignNodeSelection()
                        }
                        .buttonStyle(.borderless)
                        .font(WorkspaceChrome.Typography.caption)
                    }
                }
                .padding(WorkspaceChrome.Spacing.md)
            }
        } else {
            WorkspaceEmptyState(
                systemImage: "cursorarrow.click",
                title: L10n.tr("workspace.preview.inspector.empty")
            )
        }
    }

    private func utilityGroupBinding(_ group: PreviewUtilityGroup) -> Binding<Bool> {
        Binding(
            get: {
                previewDeviceState.expandedUtilityGroups.contains(group)
            },
            set: { isExpanded in
                var groups = previewDeviceState.expandedUtilityGroups
                if isExpanded {
                    groups.insert(group)
                } else {
                    groups.remove(group)
                }
                previewDeviceState.expandedUtilityGroups = groups
            }
        )
    }

    private func inspectorNumberField(
        _ label: String,
        value: Binding<String>,
        onCommit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            TextField(label, text: value)
                .textFieldStyle(.roundedBorder)
                .disabled(previewDeviceState.interactionMode == .play)
                .onSubmit(onCommit)
                .onChange(of: value.wrappedValue) { _, _ in
                    guard !previewDeviceState.isInspectorSyncing else { return }
                    onCommit()
                }
        }
    }

    private func resolveCanvasNodeID(_ nodeID: UUID) -> UUID {
        guard let design = store.designForSelectedPage() else { return nodeID }
        return DesignComponentResolver.editableSourceNodeID(
            forPresentationNodeID: nodeID,
            in: design,
            device: previewDevice,
            library: store.projectComponentLibrary
        ) ?? nodeID
    }

    private func selectDesignNode(_ nodeID: UUID) {
        selectDesignNodes([nodeID])
    }

    private func selectDesignNodes(_ nodeIDs: [UUID]) {
        let resolved = nodeIDs.map(resolveCanvasNodeID)
        var unique: [UUID] = []
        var seen = Set<UUID>()
        for id in resolved where seen.insert(id).inserted {
            unique.append(id)
        }
        previewDeviceState.selectedDesignNodeIDs = unique
        previewDeviceState.selectedDesignNodeID = unique.last
        store.setCanvasSelectedNodeID(unique.last)
        if let primary = unique.last {
            syncInspectorFields(from: store.designNode(id: primary))
        } else {
            syncInspectorFields(from: nil)
        }
    }

    private func clearDesignNodeSelection() {
        previewDeviceState.selectedDesignNodeID = nil
        previewDeviceState.selectedDesignNodeIDs = []
        store.setCanvasSelectedNodeID(nil)
        previewDeviceState.isInspectorSyncing = true
        previewDeviceState.inspectorFill = ""
        previewDeviceState.inspectorText = ""
        previewDeviceState.inspectorX = ""
        previewDeviceState.inspectorY = ""
        previewDeviceState.inspectorWidth = ""
        previewDeviceState.inspectorHeight = ""
        previewDeviceState.inspectorOpacity = ""
        previewDeviceState.inspectorStroke = ""
        previewDeviceState.inspectorStrokeWidth = ""
        previewDeviceState.inspectorFontSize = ""
        previewDeviceState.inspectorCornerRadius = ""
        previewDeviceState.inspectorHoverFill = ""
        previewDeviceState.inspectorPressFill = ""
        previewDeviceState.inspectorTransitionMs = ""
        previewDeviceState.inspectorLinkURL = ""
        previewDeviceState.inspectorLinkPageID = ""
        previewDeviceState.isInspectorSyncing = false
    }

    private func groupSelectedNodes(_ ids: Set<UUID>) {
        guard previewDeviceState.interactionMode == .edit else { return }
        let resolved = Set(ids.map(resolveCanvasNodeID))
        if let groupID = store.groupDesignNodes(ids: resolved) {
            selectDesignNodes([groupID])
        }
    }

    private func ungroupSelectedNode(_ id: UUID) {
        guard previewDeviceState.interactionMode == .edit else { return }
        let resolved = resolveCanvasNodeID(id)
        if store.ungroupDesignNode(id: resolved) {
            clearDesignNodeSelection()
        }
    }

    private func deleteSelectedNodes(_ ids: Set<UUID>) {
        guard previewDeviceState.interactionMode == .edit else { return }
        let resolved = Set(ids.map(resolveCanvasNodeID))
        if store.deleteDesignNodes(ids: resolved) {
            clearDesignNodeSelection()
        }
    }

    private func copySelectedNodesJSON(_ ids: Set<UUID>) {
        let resolved = ids.map(resolveCanvasNodeID)
        let nodes = resolved.compactMap { store.designNode(id: $0) }
        guard !nodes.isEmpty else { return }
        let encoder = JSONEncoder.projectEncoder
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data: Data?
        if nodes.count == 1 {
            data = try? encoder.encode(nodes[0])
        } else {
            data = try? encoder.encode(nodes)
        }
        guard let data, let json = String(data: data, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(json, forType: .string)
    }

    private func syncInspectorFields(from node: DesignNode?) {
        previewDeviceState.isInspectorSyncing = true
        if let node {
            previewDeviceState.inspectorFill = node.fill ?? ""
            previewDeviceState.inspectorText = node.text ?? ""
            previewDeviceState.inspectorX = formattedInspectorNumber(node.x)
            previewDeviceState.inspectorY = formattedInspectorNumber(node.y)
            previewDeviceState.inspectorWidth = formattedInspectorNumber(node.width)
            previewDeviceState.inspectorHeight = formattedInspectorNumber(node.height)
            previewDeviceState.inspectorOpacity = node.opacity.map(formattedInspectorNumber) ?? ""
            previewDeviceState.inspectorStroke = node.stroke ?? ""
            previewDeviceState.inspectorStrokeWidth = node.strokeWidth.map(formattedInspectorNumber) ?? ""
            previewDeviceState.inspectorFontSize = node.fontSize.map(formattedInspectorNumber) ?? ""
            previewDeviceState.inspectorCornerRadius = node.cornerRadius.map(formattedInspectorNumber) ?? ""
            previewDeviceState.inspectorHoverFill = node.hoverFill ?? ""
            previewDeviceState.inspectorPressFill = node.pressFill ?? ""
            previewDeviceState.inspectorTransitionMs = node.transitionMs.map(formattedInspectorNumber) ?? ""
            previewDeviceState.inspectorLinkURL = node.linkURL ?? ""
            previewDeviceState.inspectorLinkPageID = node.linkPageID?.uuidString ?? ""
        } else {
            previewDeviceState.inspectorFill = ""
            previewDeviceState.inspectorText = ""
            previewDeviceState.inspectorX = ""
            previewDeviceState.inspectorY = ""
            previewDeviceState.inspectorWidth = ""
            previewDeviceState.inspectorHeight = ""
            previewDeviceState.inspectorOpacity = ""
            previewDeviceState.inspectorStroke = ""
            previewDeviceState.inspectorStrokeWidth = ""
            previewDeviceState.inspectorFontSize = ""
            previewDeviceState.inspectorCornerRadius = ""
            previewDeviceState.inspectorHoverFill = ""
            previewDeviceState.inspectorPressFill = ""
            previewDeviceState.inspectorTransitionMs = ""
            previewDeviceState.inspectorLinkURL = ""
            previewDeviceState.inspectorLinkPageID = ""
        }
        previewDeviceState.isInspectorSyncing = false
    }

    private func formattedInspectorNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }

    private func commitInspectorFill() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let fill = previewDeviceState.inspectorFill.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID, coalesceKey: .fill(nodeID: nodeID)) { node in
            node.fill = fill.isEmpty ? nil : fill
        }
    }

    private func commitInspectorText() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        store.updateDesignNode(id: nodeID, coalesceKey: .text(nodeID: nodeID)) { node in
            node.text = previewDeviceState.inspectorText
        }
    }

    private func commitInspectorGeometry() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID,
              let x = Double(previewDeviceState.inspectorX),
              let y = Double(previewDeviceState.inspectorY),
              let width = Double(previewDeviceState.inspectorWidth),
              let height = Double(previewDeviceState.inspectorHeight)
        else {
            return
        }
        store.updateDesignNode(id: nodeID, coalesceKey: .geometry(nodeID: nodeID)) { node in
            node.x = x
            node.y = y
            node.width = width
            node.height = height
        }
    }

    private func commitInspectorStyle() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let stroke = previewDeviceState.inspectorStroke.trimmingCharacters(in: .whitespacesAndNewlines)
        let opacityRaw = previewDeviceState.inspectorOpacity.trimmingCharacters(in: .whitespacesAndNewlines)
        let strokeWidthRaw = previewDeviceState.inspectorStrokeWidth.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID, coalesceKey: .style(nodeID: nodeID)) { node in
            node.stroke = stroke.isEmpty ? nil : stroke
            if opacityRaw.isEmpty {
                node.opacity = nil
            } else if let opacity = Double(opacityRaw) {
                node.opacity = min(max(opacity, 0), 1)
            }
            if strokeWidthRaw.isEmpty {
                node.strokeWidth = nil
            } else if let strokeWidth = Double(strokeWidthRaw) {
                node.strokeWidth = max(strokeWidth, 0)
            }
        }
    }

    private func commitInspectorTypography() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let raw = previewDeviceState.inspectorFontSize.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID, coalesceKey: .typography(nodeID: nodeID)) { node in
            if raw.isEmpty {
                node.fontSize = nil
            } else if let value = Double(raw), value > 0 {
                node.fontSize = value
            }
        }
    }

    private func commitInspectorCornerRadius() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let raw = previewDeviceState.inspectorCornerRadius.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID, coalesceKey: .cornerRadius(nodeID: nodeID)) { node in
            if raw.isEmpty {
                node.cornerRadius = nil
            } else if let value = Double(raw), value >= 0 {
                node.cornerRadius = value
            }
        }
    }

    private func commitInspectorInteraction() {
        guard previewDeviceState.interactionMode == .edit,
              let nodeID = previewDeviceState.selectedDesignNodeID else { return }
        let hover = previewDeviceState.inspectorHoverFill.trimmingCharacters(in: .whitespacesAndNewlines)
        let press = previewDeviceState.inspectorPressFill.trimmingCharacters(in: .whitespacesAndNewlines)
        let transitionRaw = previewDeviceState.inspectorTransitionMs.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkURL = previewDeviceState.inspectorLinkURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkPageRaw = previewDeviceState.inspectorLinkPageID.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateDesignNode(id: nodeID, coalesceKey: .interaction(nodeID: nodeID)) { node in
            node.hoverFill = hover.isEmpty ? nil : hover
            node.pressFill = press.isEmpty ? nil : press
            if transitionRaw.isEmpty {
                node.transitionMs = nil
            } else if let ms = Double(transitionRaw), ms >= 0 {
                node.transitionMs = ms
            }
            node.linkURL = linkURL.isEmpty ? nil : linkURL
            if linkPageRaw.isEmpty {
                node.linkPageID = nil
            } else if let id = UUID(uuidString: linkPageRaw) {
                node.linkPageID = id
            }
        }
    }

    private func handleMoveNode(id: UUID, x: Double, y: Double) {
        let resolved = resolveCanvasNodeID(id)
        store.updateDesignNode(id: resolved, coalesceKey: nil) { node in
            node.x = x
            node.y = y
        }
        if previewDeviceState.selectedDesignNodeID == resolved {
            previewDeviceState.isInspectorSyncing = true
            previewDeviceState.inspectorX = formattedInspectorNumber(x)
            previewDeviceState.inspectorY = formattedInspectorNumber(y)
            previewDeviceState.isInspectorSyncing = false
        }
    }

    @ViewBuilder
    private func tokensSection(_ design: DesignDocument) -> some View {
        InspectorSection(
            title: "设计令牌（\(design.tokens.count)）",
            isExpanded: utilityGroupBinding(.colorTokens)
        ) {
            if design.tokens.isEmpty {
                Text("暂无令牌。可用 $accent 等形式引用颜色。")
                    .font(WorkspaceChrome.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.tokens) { token in
                    HStack(spacing: WorkspaceChrome.Spacing.xs) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(tokenSwatchColor(token.color))
                            .frame(width: 14, height: 14)
                        Text("$\(token.name)")
                            .font(WorkspaceChrome.Typography.caption.monospaced())
                        Text(token.color)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button(role: .destructive) {
                            store.deleteDesignToken(tokenID: token.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除令牌")
                    }
                }
            }
            Button("添加颜色令牌…") {
                previewDeviceState.tokenNameDraft = ""
                previewDeviceState.tokenColorDraft = "#2563EB"
                previewDeviceState.isAddTokenPresented = true
            }
            .buttonStyle(.borderless)
            .font(WorkspaceChrome.Typography.caption)
        }
    }

    @ViewBuilder
    private func numberTokensSection(_ design: DesignDocument) -> some View {
        InspectorSection(
            title: "数字令牌（\(design.numberTokens.count)）",
            isExpanded: utilityGroupBinding(.numberTokens)
        ) {
            if design.numberTokens.isEmpty {
                Text("暂无数字令牌。可用 $space.md 等形式引用尺寸。")
                    .font(WorkspaceChrome.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.numberTokens) { token in
                    HStack(spacing: WorkspaceChrome.Spacing.xs) {
                        Text("$\(token.name)")
                            .font(WorkspaceChrome.Typography.caption.monospaced())
                        Text(token.value.formatted())
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button(role: .destructive) {
                            store.deleteDesignNumberToken(tokenID: token.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除数字令牌")
                    }
                }
            }
            Button("添加数字令牌…") {
                previewDeviceState.numberTokenNameDraft = ""
                previewDeviceState.numberTokenValueDraft = "16"
                previewDeviceState.isAddNumberTokenPresented = true
            }
            .buttonStyle(.borderless)
            .font(WorkspaceChrome.Typography.caption)
        }
    }

    @ViewBuilder
    private func componentsSection(_ design: DesignDocument) -> some View {
        InspectorSection(
            title: "设计组件（\(design.components.count)）",
            isExpanded: utilityGroupBinding(.components)
        ) {
            if design.components.isEmpty {
                Text("暂无组件。可添加 PrimaryButton 示例，再插入实例。")
                    .font(WorkspaceChrome.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(design.components) { component in
                    VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xxs) {
                        HStack(spacing: WorkspaceChrome.Spacing.xs) {
                            Image(systemName: "square.on.square")
                                .font(WorkspaceChrome.Typography.caption)
                            Text(component.name)
                                .font(WorkspaceChrome.Typography.caption.monospaced())
                            if !component.variants.isEmpty {
                                Text("+\(component.variants.count)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Menu {
                                Button("默认") {
                                    store.insertDesignComponentInstance(componentID: component.id)
                                }
                                ForEach(component.variants) { variant in
                                    Button(variant.name) {
                                        store.insertDesignComponentInstance(
                                            componentID: component.id,
                                            variantID: variant.id
                                        )
                                    }
                                }
                            } label: {
                                Text("插入")
                            }
                            .menuStyle(.borderlessButton)
                            .help("在画布根下插入实例或变体")
                            Button {
                                store.publishDesignComponentToLibrary(componentID: component.id)
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderless)
                            .help("发布到项目组件库")
                            Button(role: .destructive) {
                                store.deleteDesignComponent(componentID: component.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("删除组件定义")
                        }
                        ForEach(component.variants) { variant in
                            Text("· \(variant.name)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 22)
                        }
                    }
                }
            }
            Button("添加 PrimaryButton 示例组件") {
                store.ensureSamplePrimaryButtonComponent()
            }
            .buttonStyle(.borderless)
            .font(WorkspaceChrome.Typography.caption)
        }
    }

    @ViewBuilder
    private func projectLibrarySection() -> some View {
        InspectorSection(
            title: "项目组件库（\(store.sortedProjectComponents.count)）",
            isExpanded: utilityGroupBinding(.projectLibrary)
        ) {
            if store.sortedProjectComponents.isEmpty {
                Text("项目库为空。可将本页组件发布到库，供其他设计页引用。")
                    .font(WorkspaceChrome.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.sortedProjectComponents) { component in
                    VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xxs) {
                        HStack(spacing: WorkspaceChrome.Spacing.xs) {
                            Image(systemName: "shippingbox")
                                .font(WorkspaceChrome.Typography.caption)
                            Text(component.name)
                                .font(WorkspaceChrome.Typography.caption.monospaced())
                            if !component.variants.isEmpty {
                                Text("+\(component.variants.count)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Menu {
                                Button("默认") {
                                    store.insertDesignComponentInstance(componentID: component.id)
                                }
                                ForEach(component.variants) { variant in
                                    Button(variant.name) {
                                        store.insertDesignComponentInstance(
                                            componentID: component.id,
                                            variantID: variant.id
                                        )
                                    }
                                }
                            } label: {
                                Text("插入")
                            }
                            .menuStyle(.borderlessButton)
                            .help("插入项目库组件实例")
                            Button(role: .destructive) {
                                store.deleteProjectComponent(componentID: component.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("从项目库删除")
                        }
                    }
                }
            }
        }
    }

    private func deviceChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let size = previewDevice.size
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr(
                "design.device.frameLabel",
                deviceTitle(previewDevice),
                Int(size.width),
                Int(size.height)
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15))
                )
        }
    }

    private func deviceTitle(_ device: DesignPreviewDevice) -> String {
        switch device {
        case .phone:
            return L10n.tr("design.device.phone")
        case .tablet:
            return L10n.tr("design.device.tablet")
        case .desktop:
            return L10n.tr("design.device.desktop")
        }
    }

    private func errorState(_ issue: ProjectIssue) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(L10n.tr("design.error", designIssueMessage(issue)))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.tr("design.createSample")) {
                store.createSampleDesignForSelectedPage()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private func designIssueMessage(_ issue: ProjectIssue) -> String {
        switch issue {
        case .missingDocument:
            return L10n.tr("design.error.missingDocument")
        case .decodeFailed(let message):
            return message
        case .validationFailed(let error):
            return String(describing: error)
        }
    }

    private func exportDesignReviewPack() {
        guard let startPageID = store.selectedPageID,
              let pages = store.reachableDesignExportPages()
        else { return }

        guard let rendererJS = DesignWebView.loadRendererJavaScript() else {
            presentExportError(L10n.tr("design.export.error.rendererMissing"))
            return
        }

        let defaultName = reviewPackDefaultName()
        let title = reviewPackTitle()

        switch ProjectFilePanels.pickReviewPackExportLocation(defaultName: defaultName) {
        case .failure(.cancelled):
            return
        case .success(let packageURL):
            do {
                try DesignReviewExporter.export(
                    title: title,
                    startPageID: startPageID,
                    pages: pages,
                    device: previewDevice,
                    toPackageDirectory: packageURL,
                    rendererJavaScript: rendererJS,
                    library: store.projectComponentLibrary
                )
                let indexURL = packageURL.appendingPathComponent("index.html")
                NSWorkspace.shared.activateFileViewerSelecting([indexURL])
            } catch let error as DesignReviewExportError {
                presentExportError(reviewExportErrorMessage(error))
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func reviewPackDefaultName() -> String {
        let pageTitle = store.selectedPageTitle ?? "design-review"
        let sanitized = pageTitle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        return sanitized.isEmpty ? "design-review" : sanitized
    }

    private func reviewPackTitle() -> String {
        let project = store.projectTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let page = store.selectedPageTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if project.isEmpty {
            return page.isEmpty ? "Design Review" : page
        }
        if page.isEmpty || page == project {
            return project
        }
        return "\(project) — \(page)"
    }

    private func reviewExportErrorMessage(_ error: DesignReviewExportError) -> String {
        switch error {
        case .outputExists:
            return L10n.tr("design.reviewExport.error.outputExists")
        case .encodingFailed:
            return L10n.tr("design.export.error.encodingFailed")
        case .writeFailed:
            return L10n.tr("design.export.error.writeFailed")
        }
    }

    private func exportGeneratedSwiftUI() {
        guard let design = store.designForSelectedPage() else { return }

        let defaultName = sanitizedExportBaseName(design.name)
        switch ProjectFilePanels.pickGeneratedSourceSaveLocation(
            defaultName: defaultName,
            fileExtension: "swift"
        ) {
        case .failure(.cancelled):
            return
        case .success(let url):
            let source = DesignSwiftUIGenerator.generate(
                document: design,
                device: previewDevice,
                library: store.projectComponentLibrary
            )
            do {
                try source.write(to: url, atomically: true, encoding: .utf8)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func exportGeneratedReact() {
        guard let design = store.designForSelectedPage() else { return }

        let defaultName = sanitizedExportBaseName(design.name)
        switch ProjectFilePanels.pickGeneratedSourceSaveLocation(
            defaultName: defaultName,
            fileExtension: "tsx"
        ) {
        case .failure(.cancelled):
            return
        case .success(let url):
            let source = DesignReactGenerator.generate(
                document: design,
                device: previewDevice,
                library: store.projectComponentLibrary
            )
            do {
                try source.write(to: url, atomically: true, encoding: .utf8)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func sanitizedExportBaseName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = trimmed.map { char -> Character in
            char.isLetter || char.isNumber || char == "-" || char == "_" ? char : "-"
        }
        let base = String(allowed).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return base.isEmpty ? "GeneratedScreen" : base
    }

    private func exportDesignHTML() {
        guard let startPageID = store.selectedPageID,
              let pages = store.reachableDesignExportPages()
        else { return }

        guard let rendererJS = DesignWebView.loadRendererJavaScript() else {
            presentExportError(L10n.tr("design.export.error.rendererMissing"))
            return
        }

        switch ProjectFilePanels.pickExportDirectory() {
        case .failure(.cancelled):
            return
        case .success(let directory):
            do {
                try DesignHTMLExporter.exportSite(
                    startPageID: startPageID,
                    pages: pages,
                    device: previewDevice,
                    toDirectory: directory,
                    rendererJavaScript: rendererJS,
                    library: store.projectComponentLibrary
                )
                let indexURL = directory.appendingPathComponent("index.html")
                NSWorkspace.shared.activateFileViewerSelecting([indexURL])
            } catch let error as DesignHTMLExportError {
                presentExportError(exportErrorMessage(error))
            } catch {
                presentExportError(String(describing: error))
            }
        case .failure:
            return
        }
    }

    private func exportErrorMessage(_ error: DesignHTMLExportError) -> String {
        switch error {
        case .directoryMissing:
            return L10n.tr("design.export.error.directoryMissing")
        case .outputExists:
            return L10n.tr("design.export.error.outputExists")
        case .encodingFailed:
            return L10n.tr("design.export.error.encodingFailed")
        case .writeFailed:
            return L10n.tr("design.export.error.writeFailed")
        }
    }

    private func presentExportError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = L10n.tr("design.export.error.title")
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func tokenSwatchColor(_ hex: String) -> Color {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6, let int = UInt64(value, radix: 16) else {
            return Color.gray.opacity(0.3)
        }
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        return Color(red: r, green: g, blue: b)
    }
}
