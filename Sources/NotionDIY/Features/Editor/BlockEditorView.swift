import NotionDIYCore
import SwiftUI
import UniformTypeIdentifiers

private struct BlockRowFrameKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private struct EditorOverlaySizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

/// Focused undo/redo actions so the app Edit menu can target the block editor.
struct BlockEditorCommandActions {
    var undo: () -> Void
    var redo: () -> Void
}

private struct BlockEditorCommandActionsKey: FocusedValueKey {
    typealias Value = BlockEditorCommandActions
}

extension FocusedValues {
    var blockEditorCommands: BlockEditorCommandActions? {
        get { self[BlockEditorCommandActionsKey.self] }
        set { self[BlockEditorCommandActionsKey.self] = newValue }
    }
}

/// Central editable block list for the selected page, with slash menu overlay.
struct BlockEditorView: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @StateObject private var controller = BlockEditorController()

    var body: some View {
        Group {
            if store.selectedPageIsDatabase {
                GlassPanel {
                    DatabaseTableView(store: store)
                }
            } else if let pageID = store.selectedPageID, let issue = store.selectedPageIssue {
                BlockStructurePreview(
                    pageID: pageID,
                    pageTitle: store.selectedPageTitle,
                    document: nil,
                    issue: issue
                )
            } else {
                GlassPanel {
                    Group {
                        if let document = store.selectedPageDocument {
                            editorContent(for: document)
                        } else if store.selectedPageID != nil {
                            emptyHint(L10n.tr("editor.noDocument"))
                        } else {
                            emptyHint(L10n.tr("editor.selectPage"))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .focusedSceneValue(
            \.blockEditorCommands,
            BlockEditorCommandActions(
                undo: { controller.undo() },
                redo: { controller.redo() }
            )
        )
        .onAppear {
            controller.store = store
            applyPendingSearchFocus()
        }
        .onChange(of: store.selectedPageID) { _, _ in
            controller.flushDraft(for: controller.focusedBlockID)
            controller.cancelSlash()
            controller.cancelMention()
            controller.cancelDrag()
            controller.cancelLinkEditor()
            controller.formatBar = nil
            controller.focusedBlockID = nil
            controller.draftText = [:]
            controller.draftRichText = [:]
            controller.typingMarks = [:]
            controller.store = store
            applyPendingSearchFocus()
        }
        .onChange(of: store.pendingFocusBlockID) { _, _ in
            applyPendingSearchFocus()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if store.selectedPageIssue != nil {
            return "问题页面诊断"
        }
        if let title = store.selectedPageTitle {
            return "块编辑器：\(title)"
        }
        return "块编辑器"
    }

    @ViewBuilder
    private func editorContent(for document: PageDocument) -> some View {
        let rows = Self.flattenedRows(from: document.blocks)
        let draggingSubtree: Set<UUID> = {
            guard let id = controller.draggingBlockID else { return [] }
            return Self.descendantIDs(of: id, in: document.blocks)
        }()

        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 14) {
                header

                BlockEditorBlockList(
                    rows: rows,
                    documentBlocks: document.blocks,
                    controller: controller,
                    store: store,
                    draggingSubtree: draggingSubtree,
                    onCreateFirst: createFirstParagraph
                )
            }

            if let slash = controller.slash {
                slashOverlay(anchorBlockID: slash.blockID, rows: rows)
            } else if let mention = controller.mention {
                mentionOverlay(anchorBlockID: mention.blockID, rows: rows)
            }
        }
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: EditorOverlaySizeKey.self, value: geo.size)
            }
            .allowsHitTesting(false)
        }
        .onPreferenceChange(EditorOverlaySizeKey.self) { controller.overlayContainerSize = $0 }
        .overlay(alignment: .topLeading) {
            if let linkEditor = controller.linkEditor {
                linkEditorOverlay(linkEditor, containerSize: controller.overlayContainerSize)
            } else if let formatBar = controller.formatBar {
                formatBarOverlay(formatBar, containerSize: controller.overlayContainerSize)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.selectedPageTitle ?? "页面")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Text(L10n.tr("editor.subtitle"))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.bottom, 4)
    }

    private func emptyHint(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("editor.subtitle"))
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func slashOverlay(anchorBlockID: UUID, rows: [FlattenedEditorBlock]) -> some View {
        let items = controller.filteredSlashItems
        let selectedIndex = controller.slash?.selectedIndex ?? 0
        let topOffset = overlayTopOffset(for: anchorBlockID, rows: rows)
        let leading = overlayLeading(for: anchorBlockID)

        SlashCommandMenu(
            items: items,
            selectedIndex: selectedIndex,
            onSelect: { index in
                if var slash = controller.slash {
                    slash.selectedIndex = index
                    controller.slash = slash
                }
                controller.confirmSlashSelection()
            }
        )
        .padding(.leading, leading)
        .padding(.top, topOffset)
        .transition(.opacity.combined(with: .move(edge: .top)))
        .zIndex(10)
    }

    @ViewBuilder
    private func mentionOverlay(anchorBlockID: UUID, rows: [FlattenedEditorBlock]) -> some View {
        let items = controller.filteredMentionPages
        let selectedIndex = controller.mention?.selectedIndex ?? 0
        let topOffset = overlayTopOffset(for: anchorBlockID, rows: rows)
        let leading = overlayLeading(for: anchorBlockID)

        MentionMenu(
            items: items,
            selectedIndex: selectedIndex,
            onSelect: { index in
                if var mention = controller.mention {
                    mention.selectedIndex = index
                    controller.mention = mention
                }
                controller.confirmMentionSelection()
            }
        )
        .padding(.leading, leading)
        .padding(.top, topOffset)
        .transition(.opacity.combined(with: .move(edge: .top)))
        .zIndex(10)
    }

    private func overlayTopOffset(for blockID: UUID, rows: [FlattenedEditorBlock]) -> CGFloat {
        if let frame = controller.rowFrames[blockID] {
            return max(0, frame.maxY + 4)
        }
        if let frame = controller.textFieldFrameByBlockID[blockID] {
            return max(0, frame.maxY + 4)
        }
        let anchorIndex = rows.firstIndex(where: { $0.id == blockID }) ?? 0
        return CGFloat(anchorIndex) * 44 + 56
    }

    private func overlayLeading(for blockID: UUID) -> CGFloat {
        if let frame = controller.textFieldFrameByBlockID[blockID] {
            return max(24, frame.minX)
        }
        if let frame = controller.rowFrames[blockID] {
            return max(24, frame.minX + 28)
        }
        return 48
    }

    private func formatBarOverlay(_ state: FormatBarState, containerSize: CGSize) -> some View {
        let barWidth: CGFloat = 140
        let x = clampedOverlayX(
            midX: state.anchorMidX,
            width: barWidth,
            containerWidth: containerSize.width
        )
        let y = max(12, state.anchorMinY - 44)

        return FormatBar(state: state) { type in
            controller.toggleMark(type)
        }
        .position(x: x, y: y)
        .zIndex(20)
    }

    private func linkEditorOverlay(_ state: LinkEditorState, containerSize: CGSize) -> some View {
        let panelWidth: CGFloat = 320
        let x = clampedOverlayX(
            midX: state.anchorMidX,
            width: panelWidth,
            containerWidth: containerSize.width
        )
        let y = max(12, state.anchorMinY - 8)

        return LinkEditorPopover(
            state: state,
            onDraftChange: { controller.updateLinkDraft($0) },
            onApply: { controller.applyLinkEdit() },
            onRemove: { controller.removeLinkEdit() },
            onCancel: { controller.cancelLinkEditor() }
        )
        .position(x: x, y: y + 72)
        .zIndex(30)
    }

    private func clampedOverlayX(midX: CGFloat, width: CGFloat, containerWidth: CGFloat) -> CGFloat {
        let half = width / 2
        let padding: CGFloat = 12
        let minX = padding + half
        let maxX = max(minX, containerWidth - padding - half)
        return min(max(midX, minX), maxX)
    }

    private func applyPendingSearchFocus() {
        guard let id = store.pendingFocusBlockID else { return }
        guard let document = store.selectedPageDocument,
              Self.findBlock(id: id, in: document.blocks) != nil
        else {
            return
        }
        _ = store.consumePendingFocusBlockID()
        controller.focusBlockFromSearch(id)
    }

    private func createFirstParagraph() {
        guard let pageID = store.selectedPageID else { return }
        let newID = UUID()
        let now = Date()
        let block = Block(
            id: newID,
            content: .paragraph(text: .plain("")),
            createdAt: now,
            updatedAt: now
        )
        let result = store.applyBlockCommand { state in
            BlockCommands.insertBlock(
                pageID: pageID,
                block: block,
                parentID: nil,
                position: 0,
                now: now,
                in: &state
            )
        }
        if result.succeeded {
            controller.focusedBlockID = newID
            controller.draftText[newID] = ""
        }
    }

    private static func flattenedRows(from blocks: [Block], depth: Int = 0) -> [FlattenedEditorBlock] {
        blocks.flatMap { block in
            [FlattenedEditorBlock(block: block, depth: depth)]
                + flattenedRows(from: block.children, depth: depth + 1)
        }
    }

    private static func descendantIDs(of blockID: UUID, in blocks: [Block]) -> Set<UUID> {
        guard let block = findBlock(id: blockID, in: blocks) else { return [] }
        return Set(collectSubtreeIDs(from: block))
    }

    private static func collectSubtreeIDs(from block: Block) -> [UUID] {
        [block.id] + block.children.flatMap { collectSubtreeIDs(from: $0) }
    }

    private static func findBlock(id: UUID, in blocks: [Block]) -> Block? {
        for block in blocks {
            if block.id == id { return block }
            if let nested = findBlock(id: id, in: block.children) { return nested }
        }
        return nil
    }
}

private struct BlockEditorBlockList: View {
    let rows: [FlattenedEditorBlock]
    let documentBlocks: [Block]
    @ObservedObject var controller: BlockEditorController
    let store: ProjectWorkspaceStore
    let draggingSubtree: Set<UUID>
    let onCreateFirst: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if rows.isEmpty {
                        emptyPageState
                    }

                    ForEach(rows) { row in
                        BlockEditorRow(
                            block: row.block,
                            depth: row.depth,
                            controller: controller,
                            store: store,
                            isInDraggingSubtree: draggingSubtree.contains(row.block.id)
                        )
                        .id(row.block.id)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: BlockRowFrameKey.self,
                                    value: [row.block.id: geo.frame(in: .named("blockEditor"))]
                                )
                            }
                        )
                    }

                    BacklinksSection(
                        refs: store.backlinksForSelectedPage,
                        titleForPage: { id in
                            store.pageTitle(for: id) ?? L10n.tr("editor.mentionBroken")
                        },
                        onSelect: { store.selectPage($0) }
                    )
                    .padding(.top, rows.isEmpty ? 4 : 16)
                }
                .coordinateSpace(name: "blockEditor")
                .onPreferenceChange(BlockRowFrameKey.self) { controller.rowFrames = $0 }
                .onDrop(
                    of: [UTType.text, UTType.plainText, UTType.utf8PlainText],
                    delegate: BlockEditorDropDelegate(
                        rows: rows,
                        documentBlocks: documentBlocks,
                        controller: controller
                    )
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 80)
            }
            .background(WorkspaceChrome.contentBackground)
            .onAppear {
                scrollToSearchBlock(controller.searchScrollBlockID, proxy: proxy)
            }
            .onChange(of: controller.searchScrollBlockID) { _, blockID in
                scrollToSearchBlock(blockID, proxy: proxy)
            }
        }
    }

    private func scrollToSearchBlock(_ blockID: UUID?, proxy: ScrollViewProxy) {
        guard let blockID else { return }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.2)) {
                proxy.scrollTo(blockID, anchor: .center)
            }
            controller.searchScrollBlockID = nil
        }
    }

    private var emptyPageState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("editor.empty"))
                .font(.callout)
                .foregroundStyle(.secondary)

            Button(L10n.tr("editor.createFirst"), action: onCreateFirst)
                .buttonStyle(.borderedProminent)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onCreateFirst)
    }
}

struct FlattenedEditorBlock: Identifiable {
    let block: Block
    let depth: Int
    var id: UUID { block.id }
}
