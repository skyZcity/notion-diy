import AppKit
import Combine
import Foundation
import NotionDIYCore

struct SlashMenuState: Equatable {
    var blockID: UUID
    var filter: String
    var selectedIndex: Int
}

/// Interprets focus, draft text, slash menu, and key actions for the block editor.
/// Persisted mutations go through `ProjectWorkspaceStore`; drafts debounce at 300ms.
@MainActor
final class BlockEditorController: ObservableObject {
    private static let textCommitNanoseconds: UInt64 = 300_000_000

    @Published var focusedBlockID: UUID?
    @Published var draftText: [UUID: String] = [:]
    @Published var draftRichText: [UUID: RichText] = [:]
    @Published var slash: SlashMenuState?
    @Published var draggingBlockID: UUID?
    @Published var dropProposal: BlockDropProposal?
    var rowFrames: [UUID: CGRect] = [:]

    weak var store: ProjectWorkspaceStore?
    private var textCommitTask: Task<Void, Never>?
    private var abandonDragTask: Task<Void, Never>?
    private var selectionByBlockID: [UUID: NSRange] = [:]

    var filteredSlashItems: [SlashCatalogItem] {
        guard let slash else { return [] }
        return SlashCatalog.filtered(
            query: slash.filter,
            languageCode: AppLanguageStore.shared.resolvedLanguageCode
        )
    }

    func richText(for block: Block) -> RichText {
        if let draft = draftRichText[block.id] {
            return draft
        }
        return block.content.richText ?? .plain(Self.plainText(from: block.content))
    }

    func text(for block: Block) -> String {
        if let draft = draftText[block.id] {
            return draft
        }
        return richText(for: block).plain
    }

    func setRichText(_ rich: RichText, for blockID: UUID) {
        draftRichText[blockID] = rich
        draftText[blockID] = rich.plain
        focusedBlockID = blockID
        scheduleTextCommit(for: blockID)
    }

    func setText(_ text: String, for blockID: UUID) {
        draftText[blockID] = text
        draftRichText.removeValue(forKey: blockID)
        focusedBlockID = blockID
        scheduleTextCommit(for: blockID)
    }

    func updateSelection(_ range: NSRange, for blockID: UUID) {
        selectionByBlockID[blockID] = range
    }

    func selectionRange(for blockID: UUID) -> NSRange {
        selectionByBlockID[blockID] ?? NSRange(location: 0, length: 0)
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
        let rich = richText(for: block)
        let updated = RichTextEditing.toggle(
            rich,
            type: type,
            start: range.location,
            end: range.location + range.length
        )
        setRichText(updated, for: blockID)
    }

    /// Opens link editing for the current selection. Task 5 wires the popover UI.
    func requestLinkEdit() {
        guard let blockID = focusedBlockID,
              let block = findBlock(id: blockID),
              block.content.supportsInlineRichText
        else {
            return
        }
        _ = (blockID, selectionRange(for: blockID), richText(for: block))
    }

    func flushDraft(for blockID: UUID?) {
        textCommitTask?.cancel()
        textCommitTask = nil
        guard let blockID else { return }

        if let rich = draftRichText.removeValue(forKey: blockID) {
            draftText.removeValue(forKey: blockID)
            guard let store else { return }
            if let block = findBlock(id: blockID),
               block.content.richText == rich
            {
                return
            }
            store.updateBlockRichText(blockID, richText: rich)
            return
        }

        guard let text = draftText.removeValue(forKey: blockID) else { return }

        guard let store else { return }
        if let block = findBlock(id: blockID),
           Self.plainText(from: block.content) == text
        {
            return
        }
        store.updateBlockText(blockID, text: text)
    }

    func handleReturn(blockID: UUID) {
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
                draftText[newID] = ""
            }
        default:
            if let newID = store.insertParagraph(after: blockID) {
                focusedBlockID = newID
                draftText[newID] = ""
            }
        }
    }

    func handleBackspace(blockID: UUID, cursorAtStart: Bool, isEmpty: Bool) {
        guard cursorAtStart || isEmpty else { return }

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
        draftText.removeValue(forKey: blockID)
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
        let rawRich = draftRichText[blockID]
            ?? findBlock(id: blockID).map { $0.content.richText ?? .plain(Self.plainText(from: $0.content)) }
            ?? .plain("")
        let rawText = rawRich.plain
        let shouldConvert = isSlashOnlyContent(rawText, filter: slash.filter)
        let preservedRichText = stripSlashFromRichText(rawRich, filter: slash.filter)

        textCommitTask?.cancel()
        textCommitTask = nil
        draftText.removeValue(forKey: blockID)
        draftRichText.removeValue(forKey: blockID)
        self.slash = nil

        if shouldConvert {
            let pageID = store.selectedPageID
            guard let pageID else { return }
            store.applyBlockCommand { state in
                BlockCommands.convertBlockType(
                    pageID: pageID,
                    blockID: blockID,
                    kind: kind,
                    preservedRichText: preservedRichText,
                    in: &state
                )
            }
            focusedBlockID = blockID
            return
        }

        guard let pageID = store.selectedPageID,
              let document = store.selectedPageDocument,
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
            focusedBlockID = newID
            draftText[newID] = ""
        }
    }

    func cancelSlash() {
        slash = nil
    }

    func beginDrag(blockID: UUID) {
        cancelSlash()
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
        store?.undoBlockChange()
    }

    // MARK: - Private

    private func scheduleTextCommit(for blockID: UUID) {
        textCommitTask?.cancel()
        textCommitTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.textCommitNanoseconds)
            guard !Task.isCancelled else { return }
            self?.flushDraft(for: blockID)
        }
    }

    private func insertSibling(after block: Block) -> UUID? {
        guard let store,
              let pageID = store.selectedPageID,
              let document = store.selectedPageDocument,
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
        guard let document = store?.selectedPageDocument else { return nil }
        return Self.findBlock(id: id, in: document.blocks)
    }

    private func previousBlockID(before blockID: UUID) -> UUID? {
        guard let blocks = store?.selectedPageDocument?.flattenedBlocks else { return nil }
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
                    href: mark.href
                )
            )
        }
        return RichTextEditing.normalize(RichText(plain: strippedPlain, marks: marks))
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
