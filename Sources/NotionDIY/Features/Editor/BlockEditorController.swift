import AppKit
import Combine
import Foundation
import NotionDIYCore
import NotionDIYEditor

struct SlashMenuState: Equatable {
    var blockID: UUID
    var filter: String
    var selectedIndex: Int
}

struct MentionMenuState: Equatable {
    var blockID: UUID
    var atUTF16Location: Int
    var filter: String
    var selectedIndex: Int
}

/// Interprets focus, draft text, slash menu, and key actions for the block editor.
/// Persisted mutations go through `ProjectWorkspaceStore`; drafts debounce at 300ms.
@MainActor
final class BlockEditorController: ObservableObject {
    private static let textCommitNanoseconds: UInt64 = 300_000_000

    @Published var focusedBlockID: UUID? {
        didSet {
            guard !isActivatingPage, let activePageID else { return }
            restorationState.setFocusedBlockID(focusedBlockID, pageID: activePageID)
        }
    }
    @Published private(set) var drafts = BlockEditorDraftBuffer()
    @Published var slash: SlashMenuState?
    @Published var mention: MentionMenuState?
    @Published var draggingBlockID: UUID?
    @Published var dropProposal: BlockDropProposal?
    @Published var formatBar: FormatBarState?
    @Published var linkEditor: LinkEditorState?
    @Published var typingMarks: [UUID: Set<TextMarkType>] = [:]
    @Published private(set) var textFocusRestoreGeneration = 0
    @Published var searchScrollBlockID: UUID?
    var rowFrames: [UUID: CGRect] = [:]
    var textFieldFrameByBlockID: [UUID: CGRect] = [:]
    var overlayContainerSize: CGSize = .zero

    private(set) weak var store: ProjectWorkspaceStore?
    private var activePageID: UUID?
    private var isActivatingPage = false
    private var restorationState = BlockEditorRestorationState()
    private var textCommitTasks: [BlockEditorDraftKey: Task<Void, Never>] = [:]
    private var abandonDragTask: Task<Void, Never>?
    private var selectionAnchorByBlockID: [UUID: CGRect] = [:]
    private var rawSelectionAnchorByBlockID: [UUID: CGRect] = [:]

    var filteredSlashItems: [SlashCatalogItem] {
        guard let slash else { return [] }
        return SlashCatalog.filtered(
            query: slash.filter,
            languageCode: AppLanguageStore.shared.resolvedLanguageCode
        )
    }

    var filteredMentionPages: [MentionPageItem] {
        guard let mention, let store else { return [] }
        let query = mention.filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let pages = store.session.state.manifest.pages
        let filtered = pages.filter { page in
            query.isEmpty || page.title.localizedCaseInsensitiveContains(query)
        }
        return filtered
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
            .map { MentionPageItem(id: $0.id, title: $0.title) }
    }

    func attach(to store: ProjectWorkspaceStore) {
        self.store = store
        if activePageID == nil {
            activatePage(store.selectedPageID)
        } else if activePageID != store.selectedPageID {
            pageDidChange(to: store.selectedPageID)
        }
    }

    /// Runs from the stable workspace parent, including while the editor pane
    /// is absent from the current layout branch.
    func pageDidChange(to pageID: UUID?) {
        guard activePageID != pageID else { return }
        flushAllDrafts()
        cancelEditorTransients()
        activatePage(pageID)
    }

    /// Commits origin-keyed drafts and drops view-bound menus/drag state while
    /// retaining the current page's focus, selection, and scroll restoration.
    func editorDidDisappear() {
        flushAllDrafts()
        cancelEditorTransients()
    }

    func editorScrollOffset() -> CGPoint {
        guard let activePageID else { return .zero }
        return restorationState.scrollOffset(pageID: activePageID)
    }

    func updateEditorScrollOffset(_ offset: CGPoint) {
        guard let activePageID,
              restorationState.scrollOffset(pageID: activePageID) != offset
        else {
            return
        }
        restorationState.setScrollOffset(offset, pageID: activePageID)
    }

    func richText(for block: Block) -> RichText {
        if let activePageID,
           let draft = drafts.richText(pageID: activePageID, blockID: block.id)
        {
            return draft
        }
        return block.content.richText ?? .plain(Self.plainText(from: block.content))
    }

    func text(for block: Block) -> String {
        if let activePageID,
           let draft = drafts.text(pageID: activePageID, blockID: block.id)
        {
            return draft
        }
        return richText(for: block).plain
    }

    func setRichText(_ rich: RichText, for blockID: UUID) {
        guard let activePageID else { return }
        drafts.setRichText(rich, pageID: activePageID, blockID: blockID)
        focusedBlockID = blockID
        scheduleTextCommit(pageID: activePageID, blockID: blockID)
    }

    func setText(_ text: String, for blockID: UUID) {
        guard let activePageID else { return }
        drafts.setText(text, pageID: activePageID, blockID: blockID)
        focusedBlockID = blockID
        scheduleTextCommit(pageID: activePageID, blockID: blockID)
    }

    func updateSelection(_ range: NSRange, for blockID: UUID) {
        guard let activePageID,
              restorationState.selection(blockID: blockID, pageID: activePageID) != range
        else {
            return
        }
        restorationState.setSelection(range, blockID: blockID, pageID: activePageID)
        if range.length == 0 {
            syncTypingMarksFromCursor(for: blockID)
        }
        refreshFormatBar(for: blockID)
    }

    func updateSelectionAnchor(_ anchor: CGRect?, for blockID: UUID) {
        guard selectionAnchorByBlockID[blockID] != anchor else { return }
        if let anchor {
            selectionAnchorByBlockID[blockID] = anchor
        } else {
            selectionAnchorByBlockID.removeValue(forKey: blockID)
        }
        refreshFormatBar(for: blockID)
        refreshLinkEditorAnchor(for: blockID)
    }

    func updateRawSelectionAnchor(_ anchor: CGRect?, for blockID: UUID) {
        guard rawSelectionAnchorByBlockID[blockID] != anchor else { return }
        if let anchor {
            rawSelectionAnchorByBlockID[blockID] = anchor
        } else {
            rawSelectionAnchorByBlockID.removeValue(forKey: blockID)
        }
        reconcileSelectionAnchor(for: blockID)
    }

    func updateTextFieldFrame(_ frame: CGRect, for blockID: UUID) {
        guard textFieldFrameByBlockID[blockID] != frame else { return }
        textFieldFrameByBlockID[blockID] = frame
        reconcileSelectionAnchor(for: blockID)
    }

    func selectionRange(for blockID: UUID) -> NSRange {
        guard let activePageID else { return NSRange() }
        return restorationState.selection(blockID: blockID, pageID: activePageID)
    }

    func typingMarks(for blockID: UUID) -> Set<TextMarkType> {
        typingMarks[blockID] ?? []
    }

    func toggleMark(_ type: TextMarkType) {
        guard let blockID = focusedBlockID,
              let block = findBlock(id: blockID),
              block.content.supportsInlineRichText
        else {
            return
        }

        if type == .link {
            requestLinkEdit()
            return
        }

        let range = selectionRange(for: blockID)
        if range.length == 0 {
            var marks = typingMarks[blockID] ?? []
            if marks.contains(type) {
                marks.remove(type)
            } else {
                marks.insert(type)
            }
            typingMarks[blockID] = marks
            requestTextFocusRestore()
            return
        }

        let rich = richText(for: block)
        let updated = RichTextEditing.toggle(
            rich,
            type: type,
            start: range.location,
            end: range.location + range.length
        )
        setRichText(updated, for: blockID)
        refreshFormatBar(for: blockID)
        requestTextFocusRestore()
    }

    func requestTextFocusRestore() {
        textFocusRestoreGeneration += 1
    }

    func requestLinkEdit() {
        guard let blockID = focusedBlockID,
              let block = findBlock(id: blockID),
              block.content.supportsInlineRichText
        else {
            return
        }

        let range = selectionRange(for: blockID)
        guard range.length > 0 else { return }

        let rich = richText(for: block)
        let start = range.location
        let end = range.location + range.length
        let existingHref = linkHref(in: rich, start: start, end: end)
        let anchor = selectionAnchor(for: blockID)

        formatBar = nil
        linkEditor = LinkEditorState(
            blockID: blockID,
            selectionStart: start,
            selectionEnd: end,
            draftURL: existingHref ?? "",
            showsError: false,
            anchorMidX: anchor.midX,
            anchorMinY: anchor.minY
        )
    }

    func updateLinkDraft(_ draftURL: String) {
        guard var editor = linkEditor else { return }
        editor.draftURL = draftURL
        editor.showsError = false
        linkEditor = editor
    }

    func applyLinkEdit() {
        guard var editor = linkEditor,
              let block = findBlock(id: editor.blockID)
        else {
            return
        }

        let href = editor.draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if href.isEmpty {
            removeLinkEdit()
            return
        }
        guard RichTextEditing.isValidLinkHref(href) else {
            editor.showsError = true
            linkEditor = editor
            return
        }

        let rich = richText(for: block)
        let updated = RichTextEditing.setLink(
            rich,
            start: editor.selectionStart,
            end: editor.selectionEnd,
            href: href
        )
        setRichText(updated, for: editor.blockID)
        linkEditor = nil
        refreshFormatBar(for: editor.blockID)
        requestTextFocusRestore()
    }

    func removeLinkEdit() {
        guard let editor = linkEditor,
              let block = findBlock(id: editor.blockID)
        else {
            return
        }

        let rich = richText(for: block)
        let updated = RichTextEditing.removeLink(
            rich,
            start: editor.selectionStart,
            end: editor.selectionEnd
        )
        setRichText(updated, for: editor.blockID)
        linkEditor = nil
        refreshFormatBar(for: editor.blockID)
        requestTextFocusRestore()
    }

    func cancelLinkEditor() {
        linkEditor = nil
        if let blockID = focusedBlockID {
            refreshFormatBar(for: blockID)
        }
    }

    func flushDraft(for blockID: UUID?) {
        guard let blockID, let activePageID else { return }
        flushDraft(pageID: activePageID, blockID: blockID)
    }

    func flushAllDrafts() {
        cancelAllTextCommitTasks()
        var pending = drafts
        pending.flushAll { [weak self] pageID, blockID, richText in
            self?.commitDraft(
                pageID: pageID,
                blockID: blockID,
                richText: richText
            ) ?? false
        }
        drafts = pending
    }

    func handleReturn(blockID: UUID) {
        if mention != nil {
            confirmMentionSelection()
            return
        }
        if slash != nil {
            confirmSlashSelection()
            return
        }

        flushDraft(for: blockID)
        guard let store, let block = findBlock(id: blockID) else { return }

        let text = Self.plainText(from: block.content)
        let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        switch block.content {
        case .bulletedListItem, .numberedListItem, .task:
            if isEmpty {
                store.convertBlock(blockID, to: .paragraph)
                focusedBlockID = blockID
            } else if let newID = insertSibling(after: block) {
                focusedBlockID = newID
            }
        default:
            if let newID = store.insertParagraph(after: blockID) {
                focusedBlockID = newID
            }
        }
    }

    func handleBackspace(blockID: UUID, cursorAtStart: Bool, isEmpty: Bool) {
        guard cursorAtStart || isEmpty else { return }

        if mention != nil {
            cancelMention()
            return
        }

        if slash != nil {
            cancelSlash()
            return
        }

        flushDraft(for: blockID)
        guard let store else { return }

        let previousID = previousBlockID(before: blockID)
        if isEmpty {
            store.deleteBlock(blockID)
        } else {
            store.mergeWithPrevious(blockID)
        }
        focusedBlockID = previousID
    }

    func handleTab(blockID: UUID, shift: Bool) {
        flushDraft(for: blockID)
        if shift {
            store?.outdentBlock(blockID)
        } else {
            store?.indentBlock(blockID)
        }
        focusedBlockID = blockID
    }

    func beginSlash(blockID: UUID) {
        if mention != nil {
            cancelMention()
        }
        focusedBlockID = blockID
        slash = SlashMenuState(blockID: blockID, filter: "", selectedIndex: 0)
    }

    func updateSlashFilter(_ query: String) {
        guard var slash else { return }
        slash.filter = query
        slash.selectedIndex = 0
        self.slash = slash
    }

    func confirmSlashSelection() {
        guard let slash, let store else { return }
        let items = SlashCatalog.filtered(
            query: slash.filter,
            languageCode: AppLanguageStore.shared.resolvedLanguageCode
        )
        guard items.indices.contains(slash.selectedIndex) else {
            cancelSlash()
            return
        }

        let kind = items[slash.selectedIndex].kind
        let blockID = slash.blockID
        let pageID = activePageID
        let rawRich = pageID.flatMap {
            drafts.richText(pageID: $0, blockID: blockID)
        }
            ?? findBlock(id: blockID).map { $0.content.richText ?? .plain(Self.plainText(from: $0.content)) }
            ?? .plain("")
        let rawText = rawRich.plain
        let shouldConvert = isSlashOnlyContent(rawText, filter: slash.filter)
        let preservedRichText = stripSlashFromRichText(rawRich, filter: slash.filter)

        if let pageID {
            cancelTextCommit(pageID: pageID, blockID: blockID)
        }
        self.slash = nil

        if shouldConvert {
            guard let pageID else { return }
            let result = store.applyBlockCommand { state in
                BlockCommands.convertBlockType(
                    pageID: pageID,
                    blockID: blockID,
                    kind: kind,
                    preservedRichText: preservedRichText,
                    in: &state
                )
            }
            if result.succeeded {
                drafts.remove(pageID: pageID, blockID: blockID)
            }
            focusedBlockID = blockID
            return
        }

        guard let pageID,
              let document = store.session.state.pageDocuments[pageID],
              let location = Self.locate(blockID, in: document.blocks)
        else {
            return
        }

        let newID = UUID()
        let now = Date()
        let block = Block(
            id: newID,
            content: BlockEditorActions.content(for: kind, text: ""),
            createdAt: now,
            updatedAt: now
        )
        let result = store.applyBlockCommand { state in
            BlockCommands.insertBlock(
                pageID: pageID,
                block: block,
                parentID: location.parentID,
                position: location.index + 1,
                now: now,
                in: &state
            )
        }
        if result.succeeded {
            drafts.remove(pageID: pageID, blockID: blockID)
            focusedBlockID = newID
        }
    }

    func cancelSlash() {
        slash = nil
    }

    func beginMention(blockID: UUID, atUTF16Location: Int) {
        cancelSlash()
        focusedBlockID = blockID
        mention = MentionMenuState(
            blockID: blockID,
            atUTF16Location: atUTF16Location,
            filter: "",
            selectedIndex: 0
        )
    }

    func updateMentionFilter(_ query: String) {
        guard var mention else { return }
        mention.filter = query
        mention.selectedIndex = 0
        self.mention = mention
    }

    func confirmMentionSelection() {
        guard let mention, store != nil else { return }
        let pages = filteredMentionPages
        guard pages.indices.contains(mention.selectedIndex) else {
            return
        }

        let page = pages[mention.selectedIndex]
        let blockID = mention.blockID
        guard let block = findBlock(id: blockID) else {
            self.mention = nil
            return
        }

        let atLocation = mention.atUTF16Location
        let deleteLength = 1 + (mention.filter as NSString).length
        var rich = richText(for: block)
        rich = deleteRange(from: rich, start: atLocation, length: deleteLength)
        rich = RichTextEditing.insertMention(
            rich,
            at: atLocation,
            pageID: page.id,
            title: page.title
        )

        if let activePageID {
            cancelTextCommit(pageID: activePageID, blockID: blockID)
        }
        self.mention = nil

        setRichText(rich, for: blockID)
        updateSelection(
            NSRange(
                location: atLocation + (page.title as NSString).length,
                length: 0
            ),
            for: blockID
        )
        requestTextFocusRestore()
    }

    func cancelMention() {
        guard let mention else {
            self.mention = nil
            return
        }

        let blockID = mention.blockID
        if let block = findBlock(id: blockID) {
            let rich = richText(for: block)
            let deleteLength = 1 + (mention.filter as NSString).length
            let updated = deleteRange(from: rich, start: mention.atUTF16Location, length: deleteLength)
            setRichText(updated, for: blockID)
            updateSelection(
                NSRange(location: mention.atUTF16Location, length: 0),
                for: blockID
            )
            requestTextFocusRestore()
        }
        self.mention = nil
    }

    func beginDrag(blockID: UUID) {
        cancelSlash()
        cancelMention()
        flushDraft(for: focusedBlockID)
        flushDraft(for: blockID)
        draggingBlockID = blockID
        dropProposal = nil
    }

    func updateDropProposal(_ proposal: BlockDropProposal?) {
        dropProposal = proposal
    }

    @discardableResult
    func completeDrag() -> Bool {
        defer { cancelDrag() }
        guard let store,
              let draggingBlockID,
              let proposal = dropProposal
        else {
            return false
        }
        store.moveBlock(
            draggingBlockID,
            newParentID: proposal.newParentID,
            newPosition: proposal.newPosition
        )
        return true
    }

    func scheduleDragCancelIfAbandoned() {
        abandonDragTask?.cancel()
        abandonDragTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            if draggingBlockID != nil {
                cancelDrag()
            }
        }
    }

    func cancelPendingDragAbandon() {
        abandonDragTask?.cancel()
        abandonDragTask = nil
    }

    func cancelDrag() {
        cancelPendingDragAbandon()
        draggingBlockID = nil
        dropProposal = nil
        rowFrames = [:]
    }

    func undo() {
        flushDraft(for: focusedBlockID)
        store?.undoLastMutation()
    }

    func redo() {
        flushDraft(for: focusedBlockID)
        store?.redoBlockChange()
    }

    func focusBlockFromSearch(_ blockID: UUID) {
        guard findBlock(id: blockID) != nil else { return }
        focusedBlockID = blockID
        searchScrollBlockID = blockID
        textFocusRestoreGeneration += 1
    }

    // MARK: - Private

    private func reconcileSelectionAnchor(for blockID: UUID) {
        guard focusedBlockID == blockID else {
            selectionAnchorByBlockID.removeValue(forKey: blockID)
            return
        }
        guard let raw = rawSelectionAnchorByBlockID[blockID],
              let fieldFrame = textFieldFrameByBlockID[blockID]
        else {
            selectionAnchorByBlockID.removeValue(forKey: blockID)
            refreshFormatBar(for: blockID)
            refreshLinkEditorAnchor(for: blockID)
            return
        }

        let converted = CGRect(
            x: fieldFrame.minX + raw.midX,
            y: fieldFrame.minY + raw.minY,
            width: raw.width,
            height: raw.height
        )
        selectionAnchorByBlockID[blockID] = converted
        refreshFormatBar(for: blockID)
        refreshLinkEditorAnchor(for: blockID)
    }

    private func refreshFormatBar(for blockID: UUID) {
        guard linkEditor == nil,
              focusedBlockID == blockID,
              let block = findBlock(id: blockID),
              block.content.supportsInlineRichText
        else {
            if formatBar?.blockID == blockID {
                formatBar = nil
            }
            return
        }

        let range = selectionRange(for: blockID)
        guard range.length > 0 else {
            formatBar = nil
            return
        }

        let start = range.location
        let end = range.location + range.length
        let rich = richText(for: block)
        let anchor = selectionAnchor(for: blockID)

        formatBar = FormatBarState(
            blockID: blockID,
            selectionStart: start,
            selectionEnd: end,
            activeMarks: activeMarks(in: rich, start: start, end: end),
            anchorMidX: anchor.midX,
            anchorMinY: anchor.minY
        )
    }

    private func refreshLinkEditorAnchor(for blockID: UUID) {
        guard var editor = linkEditor, editor.blockID == blockID else { return }
        let anchor = selectionAnchor(for: blockID)
        editor.anchorMidX = anchor.midX
        editor.anchorMinY = anchor.minY
        linkEditor = editor
    }

    private func selectionAnchor(for blockID: UUID) -> CGRect {
        if let anchor = selectionAnchorByBlockID[blockID] {
            return anchor
        }
        if let row = rowFrames[blockID] {
            return CGRect(x: row.minX + 120, y: row.minY + 8, width: 0, height: 0)
        }
        return CGRect(x: 120, y: 64, width: 0, height: 0)
    }

    private func syncTypingMarksFromCursor(for blockID: UUID) {
        guard let block = findBlock(id: blockID) else { return }
        let location = selectionRange(for: blockID).location
        let rich = richText(for: block)
        let resolvedMarks = markTypesAtCursor(in: rich, location: location)
        guard typingMarks[blockID] != resolvedMarks else { return }
        typingMarks[blockID] = resolvedMarks
    }

    private func activeMarks(in rich: RichText, start: Int, end: Int) -> Set<TextMarkType> {
        guard start < end else { return [] }
        var result: Set<TextMarkType> = []
        for type in TextMarkType.allCases where type != .mention {
            let marks = rich.marks.filter { $0.type == type }
            if isRangeFullyCovered(marks: marks, start: start, end: end) {
                result.insert(type)
            }
        }
        return result
    }

    private func linkHref(in rich: RichText, start: Int, end: Int) -> String? {
        for mark in rich.marks where mark.type == .link {
            if mark.start <= start && mark.end >= end {
                return mark.href
            }
            if mark.start < end && start < mark.end {
                return mark.href
            }
        }
        return nil
    }

    private func markTypesAtCursor(in rich: RichText, location: Int) -> Set<TextMarkType> {
        var result: Set<TextMarkType> = []
        for mark in rich.marks where location >= mark.start && location < mark.end {
            result.insert(mark.type)
        }
        return result
    }

    private func isRangeFullyCovered(marks: [TextMark], start: Int, end: Int) -> Bool {
        var position = start
        let merged = mergeIntervals(marks)
        for mark in merged {
            if mark.end <= position { continue }
            if mark.start > position { return false }
            position = max(position, mark.end)
            if position >= end { return true }
        }
        return position >= end
    }

    private func mergeIntervals(_ marks: [TextMark]) -> [TextMark] {
        guard !marks.isEmpty else { return [] }
        let sorted = marks.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }
        var merged: [TextMark] = [sorted[0]]
        for mark in sorted.dropFirst() {
            var last = merged[merged.count - 1]
            if mark.start <= last.end {
                last.end = max(last.end, mark.end)
                merged[merged.count - 1] = last
            } else {
                merged.append(mark)
            }
        }
        return merged
    }

    private func scheduleTextCommit(pageID: UUID, blockID: UUID) {
        let key = BlockEditorDraftKey(pageID: pageID, blockID: blockID)
        textCommitTasks[key]?.cancel()
        textCommitTasks[key] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.textCommitNanoseconds)
            guard !Task.isCancelled else { return }
            self?.textCommitTasks[key] = nil
            self?.flushDraft(pageID: pageID, blockID: blockID)
        }
    }

    private func flushDraft(pageID: UUID, blockID: UUID) {
        cancelTextCommit(pageID: pageID, blockID: blockID)
        var pending = drafts
        pending.flush(pageID: pageID, blockID: blockID) { [weak self] pageID, blockID, richText in
            self?.commitDraft(
                pageID: pageID,
                blockID: blockID,
                richText: richText
            ) ?? false
        }
        drafts = pending
    }

    private func commitDraft(
        pageID: UUID,
        blockID: UUID,
        richText: RichText
    ) -> Bool {
        guard let store,
              let block = findBlock(id: blockID, pageID: pageID)
        else {
            return false
        }
        let stored = block.content.richText
            ?? .plain(Self.plainText(from: block.content))
        if stored == richText {
            return true
        }
        return store.updateBlockRichText(
            pageID: pageID,
            blockID: blockID,
            richText: richText
        )
    }

    private func cancelTextCommit(pageID: UUID, blockID: UUID) {
        let key = BlockEditorDraftKey(pageID: pageID, blockID: blockID)
        textCommitTasks[key]?.cancel()
        textCommitTasks[key] = nil
    }

    private func cancelAllTextCommitTasks() {
        textCommitTasks.values.forEach { $0.cancel() }
        textCommitTasks = [:]
    }

    private func activatePage(_ pageID: UUID?) {
        guard activePageID != pageID else { return }
        activePageID = pageID
        isActivatingPage = true
        focusedBlockID = pageID.flatMap {
            restorationState.focusedBlockID(pageID: $0)
        }
        isActivatingPage = false
        rowFrames = [:]
        textFieldFrameByBlockID = [:]
        selectionAnchorByBlockID = [:]
        rawSelectionAnchorByBlockID = [:]
    }

    private func cancelEditorTransients() {
        cancelPendingDragAbandon()
        slash = nil
        mention = nil
        draggingBlockID = nil
        dropProposal = nil
        formatBar = nil
        linkEditor = nil
        rowFrames = [:]
        textFieldFrameByBlockID = [:]
        selectionAnchorByBlockID = [:]
        rawSelectionAnchorByBlockID = [:]
    }

    private func insertSibling(after block: Block) -> UUID? {
        guard let store,
              let pageID = activePageID,
              let document = store.session.state.pageDocuments[pageID],
              let location = Self.locate(block.id, in: document.blocks)
        else {
            return nil
        }

        let newID = UUID()
        let now = Date()
        let content: BlockContent
        switch block.content {
        case .bulletedListItem:
            content = .bulletedListItem(text: .plain(""))
        case .numberedListItem:
            content = .numberedListItem(text: .plain(""))
        case .task:
            content = .task(text: .plain(""), isCompleted: false)
        default:
            content = .paragraph(text: .plain(""))
        }

        let inserted = Block(id: newID, content: content, createdAt: now, updatedAt: now)
        let result = store.applyBlockCommand { state in
            BlockCommands.insertBlock(
                pageID: pageID,
                block: inserted,
                parentID: location.parentID,
                position: location.index + 1,
                now: now,
                in: &state
            )
        }
        return result.succeeded ? newID : nil
    }

    private func findBlock(id: UUID) -> Block? {
        guard let activePageID else { return nil }
        return findBlock(id: id, pageID: activePageID)
    }

    private func findBlock(id: UUID, pageID: UUID) -> Block? {
        guard let document = store?.session.state.pageDocuments[pageID] else {
            return nil
        }
        return Self.findBlock(id: id, in: document.blocks)
    }

    private func previousBlockID(before blockID: UUID) -> UUID? {
        guard let activePageID,
              let blocks = store?.session.state.pageDocuments[activePageID]?.flattenedBlocks
        else {
            return nil
        }
        guard let index = blocks.firstIndex(where: { $0.id == blockID }), index > 0 else {
            return nil
        }
        return blocks[index - 1].id
    }

    private func isSlashOnlyContent(_ text: String, filter: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        if trimmed == "/" { return true }
        if trimmed == "/" + filter { return true }
        if trimmed.hasPrefix("/"), stripSlashTrigger(from: trimmed, filter: filter).isEmpty {
            return true
        }
        return false
    }

    private func stripSlashFromRichText(_ rich: RichText, filter: String) -> RichText {
        let strippedPlain = stripSlashTrigger(from: rich.plain, filter: filter)
        guard strippedPlain != rich.plain else { return rich }

        let nsPlain = rich.plain as NSString
        let startOffset = nsPlain.range(of: strippedPlain).location
        guard startOffset != NSNotFound else {
            return .plain(strippedPlain)
        }

        let strippedLength = (strippedPlain as NSString).length
        var marks: [TextMark] = []
        for mark in rich.marks {
            let newStart = mark.start - startOffset
            let newEnd = mark.end - startOffset
            if newEnd <= 0 || newStart >= strippedLength { continue }
            marks.append(
                TextMark(
                    type: mark.type,
                    start: max(0, newStart),
                    end: min(strippedLength, newEnd),
                    href: mark.href,
                    pageID: mark.pageID
                )
            )
        }
        return RichTextEditing.normalize(RichText(plain: strippedPlain, marks: marks))
    }

    private func deleteRange(from rich: RichText, start: Int, length: Int) -> RichText {
        guard length > 0 else { return rich }
        let nsPlain = rich.plain as NSString
        let clampedStart = max(0, min(start, nsPlain.length))
        let clampedEnd = max(clampedStart, min(clampedStart + length, nsPlain.length))
        let deleteLength = clampedEnd - clampedStart
        guard deleteLength > 0 else { return rich }

        let newPlain = nsPlain.replacingCharacters(
            in: NSRange(location: clampedStart, length: deleteLength),
            with: ""
        )
        var marks: [TextMark] = []
        for mark in rich.marks {
            if mark.end <= clampedStart {
                marks.append(mark)
                continue
            }
            if mark.start >= clampedEnd {
                marks.append(
                    TextMark(
                        type: mark.type,
                        start: mark.start - deleteLength,
                        end: mark.end - deleteLength,
                        href: mark.href,
                        pageID: mark.pageID
                    )
                )
                continue
            }
            let newStart = mark.start < clampedStart ? mark.start : clampedStart
            let newEnd = mark.end > clampedEnd ? mark.end - deleteLength : clampedStart
            if newEnd > newStart {
                marks.append(
                    TextMark(
                        type: mark.type,
                        start: newStart,
                        end: newEnd,
                        href: mark.href,
                        pageID: mark.pageID
                    )
                )
            }
        }
        return RichTextEditing.normalize(RichText(plain: newPlain as String, marks: marks))
    }

    private func stripSlashTrigger(from text: String, filter: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/" + filter) {
            return String(trimmed.dropFirst(1 + filter.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if trimmed.hasPrefix("/") {
            return String(trimmed.dropFirst())
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func plainText(from content: BlockContent) -> String {
        content.plainString
    }

    private struct BlockLocation {
        var parentID: UUID?
        var index: Int
    }

    private static func locate(_ blockID: UUID, in blocks: [Block]) -> BlockLocation? {
        locate(blockID, parentID: nil, in: blocks)
    }

    private static func locate(
        _ blockID: UUID,
        parentID: UUID?,
        in blocks: [Block]
    ) -> BlockLocation? {
        if let index = blocks.firstIndex(where: { $0.id == blockID }) {
            return BlockLocation(parentID: parentID, index: index)
        }
        for block in blocks {
            if let nested = locate(blockID, parentID: block.id, in: block.children) {
                return nested
            }
        }
        return nil
    }

    private static func findBlock(id: UUID, in blocks: [Block]) -> Block? {
        for block in blocks {
            if block.id == id {
                return block
            }
            if let nested = findBlock(id: id, in: block.children) {
                return nested
            }
        }
        return nil
    }
}
