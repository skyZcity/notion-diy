import Foundation

public enum BlockCommands {
    public static func insertBlock(
        pageID: UUID,
        block: Block,
        parentID: UUID?,
        position: Int,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }

        let existingIDs = Set(document.flattenedBlocks.map(\.id))
        let incomingIDs = block.depthFirstBlocks.map(\.id)
        if Set(incomingIDs).count != incomingIDs.count || incomingIDs.contains(where: existingIDs.contains) {
            return .failure(.duplicateID)
        }

        if let parentID, findBlock(id: parentID, in: document.blocks) == nil {
            return .failure(.targetNotFound)
        }

        let siblingCount = siblingCount(parentID: parentID, in: document.blocks)
        guard (0...siblingCount).contains(position) else {
            return .failure(.invalidPosition)
        }

        var inserted = block
        inserted.updatedAt = now
        document.pushUndoSnapshot()
        guard insert(&inserted, parentID: parentID, position: position, into: &document.blocks) else {
            return .failure(.targetNotFound)
        }
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func moveBlock(
        pageID: UUID,
        blockID: UUID,
        newParentID: UUID?,
        newPosition: Int,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard findBlock(id: blockID, in: document.blocks) != nil else {
            return .failure(.targetNotFound)
        }

        if let newParentID {
            guard findBlock(id: newParentID, in: document.blocks) != nil else {
                return .failure(.targetNotFound)
            }
            if newParentID == blockID || isDescendantBlock(newParentID, of: blockID, in: document.blocks) {
                return .failure(.cycleDetected)
            }
        }

        let siblingsAfterRemoval = siblingCount(parentID: newParentID, in: document.blocks)
            - (parentID(of: blockID, in: document.blocks) == newParentID ? 1 : 0)
        guard (0...siblingsAfterRemoval).contains(newPosition) else {
            return .failure(.invalidPosition)
        }

        // Transform a tree copy first so a failed insert never leaves half-applied local state.
        var workingBlocks = document.blocks
        guard let removed = removeBlock(id: blockID, from: &workingBlocks) else {
            return .failure(.targetNotFound)
        }
        var moved = removed.block
        moved.updatedAt = now
        guard insert(&moved, parentID: newParentID, position: newPosition, into: &workingBlocks) else {
            return .failure(.targetNotFound)
        }

        document.pushUndoSnapshot()
        document.blocks = workingBlocks
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func updateBlockContent(
        pageID: UUID,
        blockID: UUID,
        content: BlockContent,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard findBlock(id: blockID, in: document.blocks) != nil else {
            return .failure(.targetNotFound)
        }

        document.pushUndoSnapshot()
        guard updateContent(of: blockID, to: content, now: now, in: &document.blocks) else {
            return .failure(.targetNotFound)
        }
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func deleteBlock(
        pageID: UUID,
        blockID: UUID,
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard findBlock(id: blockID, in: document.blocks) != nil else {
            return .failure(.targetNotFound)
        }

        document.pushUndoSnapshot()
        guard removeBlock(id: blockID, from: &document.blocks) != nil else {
            return .failure(.targetNotFound)
        }
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func undoLastBlockChange(
        pageID: UUID,
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard let entry = document.undoStack.popLast() else {
            return .failure(.targetNotFound)
        }

        document.redoStack.append(PageUndoEntry(blocks: document.blocks))
        if document.redoStack.count > PageDocument.maxUndoEntries {
            document.redoStack.removeFirst(document.redoStack.count - PageDocument.maxUndoEntries)
        }
        document.blocks = entry.blocks
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func redoLastBlockChange(
        pageID: UUID,
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard let entry = document.redoStack.popLast() else {
            return .failure(.targetNotFound)
        }
        document.undoStack.append(PageUndoEntry(blocks: document.blocks))
        if document.undoStack.count > PageDocument.maxUndoEntries {
            document.undoStack.removeFirst(document.undoStack.count - PageDocument.maxUndoEntries)
        }
        document.blocks = entry.blocks
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func mergeWithPreviousBlock(
        pageID: UUID,
        blockID: UUID,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard let location = locate(blockID, in: document.blocks),
              location.index > 0
        else {
            return .failure(.targetNotFound)
        }

        let previous = location.siblings[location.index - 1]
        let current = location.siblings[location.index]
        let mergedRichText: RichText
        if previous.content.supportsInlineRichText, current.content.supportsInlineRichText,
           let left = previous.content.richText, let right = current.content.richText
        {
            mergedRichText = BlockEditorActions.mergeRichText(left, with: right)
        } else {
            let mergedText = BlockEditorActions.mergeText(
                plainText(from: previous.content),
                with: plainText(from: current.content)
            )
            mergedRichText = .plain(mergedText)
        }
        let mergedContent = replacingRichText(in: previous.content, with: mergedRichText)
        let mergedChildren = previous.children + current.children

        var workingBlocks = document.blocks
        guard removeBlock(id: blockID, from: &workingBlocks) != nil else {
            return .failure(.targetNotFound)
        }
        guard mutateBlock(id: previous.id, in: &workingBlocks, { block in
            block.content = mergedContent
            block.children = mergedChildren
            block.updatedAt = now
            return true
        }) else {
            return .failure(.targetNotFound)
        }

        document.pushUndoSnapshot()
        document.blocks = workingBlocks
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    public static func convertBlockType(
        pageID: UUID,
        blockID: UUID,
        kind: SlashBlockKind,
        preservedRichText: RichText,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard var document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        guard findBlock(id: blockID, in: document.blocks) != nil else {
            return .failure(.targetNotFound)
        }

        let richText = BlockEditorActions.kindSupportsInlineRichText(kind)
            ? preservedRichText
            : .plain(preservedRichText.plain)
        let content = BlockEditorActions.content(for: kind, richText: richText)
        document.pushUndoSnapshot()
        guard updateContent(of: blockID, to: content, now: now, in: &document.blocks) else {
            return .failure(.targetNotFound)
        }
        document.contentVersion += 1
        state.pageDocuments[pageID] = document
        return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
    }

    // MARK: - Tree helpers

    private struct BlockLocation {
        var parentID: UUID?
        var siblings: [Block]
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
            return BlockLocation(parentID: parentID, siblings: blocks, index: index)
        }
        for block in blocks {
            if let nested = locate(blockID, parentID: block.id, in: block.children) {
                return nested
            }
        }
        return nil
    }

    private static func plainText(from content: BlockContent) -> String {
        content.plainString
    }

    private static func replacingRichText(in content: BlockContent, with richText: RichText) -> BlockContent {
        switch content {
        case .paragraph:
            return .paragraph(text: richText)
        case .heading(let level, _):
            return .heading(level: level, text: richText)
        case .bulletedListItem:
            return .bulletedListItem(text: richText)
        case .numberedListItem:
            return .numberedListItem(text: richText)
        case .task(_, let isCompleted):
            return .task(text: richText, isCompleted: isCompleted)
        case .quote:
            return .quote(text: richText)
        case .code(let language, _):
            return .code(language: language, text: richText.plain)
        case .designTask:
            return .designTask(prompt: richText.plain)
        case .designAnnotation(_, let targetNodeID):
            return .designAnnotation(text: richText.plain, targetNodeID: targetNodeID)
        case .prototypeReference(let designDocumentID, let isResolved):
            return .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved)
        }
    }

    private static func siblingCount(parentID: UUID?, in blocks: [Block]) -> Int {
        if let parentID {
            return findBlock(id: parentID, in: blocks)?.children.count ?? 0
        }
        return blocks.count
    }

    private static func parentID(of blockID: UUID, in blocks: [Block]) -> UUID? {
        for block in blocks {
            if block.children.contains(where: { $0.id == blockID }) {
                return block.id
            }
            if let nested = parentID(of: blockID, in: block.children) {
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

    private static func isDescendantBlock(_ candidateID: UUID, of ancestorID: UUID, in blocks: [Block]) -> Bool {
        guard let ancestor = findBlock(id: ancestorID, in: blocks) else {
            return false
        }
        return findBlock(id: candidateID, in: ancestor.children) != nil
    }

    @discardableResult
    private static func insert(
        _ block: inout Block,
        parentID: UUID?,
        position: Int,
        into blocks: inout [Block]
    ) -> Bool {
        if let parentID {
            return mutateBlock(id: parentID, in: &blocks) { parent in
                guard (0...parent.children.count).contains(position) else {
                    return false
                }
                parent.children.insert(block, at: position)
                return true
            }
        }
        guard (0...blocks.count).contains(position) else {
            return false
        }
        blocks.insert(block, at: position)
        return true
    }

    @discardableResult
    private static func removeBlock(
        id: UUID,
        from blocks: inout [Block]
    ) -> (block: Block, parentID: UUID?, position: Int)? {
        if let index = blocks.firstIndex(where: { $0.id == id }) {
            let block = blocks.remove(at: index)
            return (block, nil, index)
        }
        for index in blocks.indices {
            if let nested = removeBlock(id: id, from: &blocks[index].children) {
                let parentID = nested.parentID ?? blocks[index].id
                return (nested.block, parentID, nested.position)
            }
        }
        return nil
    }

    @discardableResult
    private static func updateContent(
        of blockID: UUID,
        to content: BlockContent,
        now: Date,
        in blocks: inout [Block]
    ) -> Bool {
        mutateBlock(id: blockID, in: &blocks) { block in
            block.content = content
            block.updatedAt = now
            return true
        }
    }

    @discardableResult
    private static func mutateBlock(
        id: UUID,
        in blocks: inout [Block],
        _ body: (inout Block) -> Bool
    ) -> Bool {
        for index in blocks.indices {
            if blocks[index].id == id {
                return body(&blocks[index])
            }
            if mutateBlock(id: id, in: &blocks[index].children, body) {
                return true
            }
        }
        return false
    }
}
