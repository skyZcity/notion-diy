import Foundation

public enum ChangeSetApplier {
    public static func apply(
        _ changeSet: BlockChangeSet,
        in state: inout ProjectState,
        now: Date = Date()
    ) -> CommandResult {
        guard let document = state.pageDocuments[changeSet.pageID] else {
            return .failure(.targetNotFound)
        }

        guard case .success = ChangeSetValidator.validate(
            changeSet,
            selectedPageID: changeSet.pageID,
            document: document
        ) else {
            return .failure(.targetNotFound)
        }

        for operation in changeSet.operations {
            let result: CommandResult
            switch operation {
            case .insertParagraph(let afterBlockID, let plain):
                result = insertBlock(
                    pageID: changeSet.pageID,
                    content: .paragraph(text: .plain(plain)),
                    afterBlockID: afterBlockID,
                    now: now,
                    in: &state
                )
            case .insertHeading(let level, let afterBlockID, let plain):
                guard let headingLevel = HeadingLevel(rawValue: level) else {
                    return .failure(.targetNotFound)
                }
                result = insertBlock(
                    pageID: changeSet.pageID,
                    content: .heading(level: headingLevel, text: .plain(plain)),
                    afterBlockID: afterBlockID,
                    now: now,
                    in: &state
                )
            case .updateBlockPlain(let blockID, let plain):
                result = updatePlain(
                    pageID: changeSet.pageID,
                    blockID: blockID,
                    plain: plain,
                    now: now,
                    in: &state
                )
            }

            if result.isFailure {
                return result
            }
        }

        return .success(dirtyManifest: false, dirtyPageIDs: [changeSet.pageID])
    }

    private static func insertBlock(
        pageID: UUID,
        content: BlockContent,
        afterBlockID: UUID?,
        now: Date,
        in state: inout ProjectState
    ) -> CommandResult {
        guard let document = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }

        let (parentID, position): (UUID?, Int)
        if let afterBlockID {
            guard let location = locate(afterBlockID, in: document.blocks) else {
                return .failure(.targetNotFound)
            }
            parentID = location.parentID
            position = location.index + 1
        } else {
            parentID = nil
            position = document.blocks.count
        }

        let block = Block(
            id: UUID(),
            content: content,
            createdAt: now,
            updatedAt: now
        )

        return BlockCommands.insertBlock(
            pageID: pageID,
            block: block,
            parentID: parentID,
            position: position,
            now: now,
            in: &state
        )
    }

    private static func updatePlain(
        pageID: UUID,
        blockID: UUID,
        plain: String,
        now: Date,
        in state: inout ProjectState
    ) -> CommandResult {
        guard let document = state.pageDocuments[pageID],
              let existing = findBlock(id: blockID, in: document.blocks)
        else {
            return .failure(.targetNotFound)
        }

        let content = contentKeepingType(existing.content, plain: plain)
        return BlockCommands.updateBlockContent(
            pageID: pageID,
            blockID: blockID,
            content: content,
            now: now,
            in: &state
        )
    }

    private static func contentKeepingType(_ content: BlockContent, plain: String) -> BlockContent {
        let richText = RichText.plain(plain)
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
            return .code(language: language, text: plain)
        case .designTask:
            return .designTask(prompt: plain)
        case .designAnnotation(_, let targetNodeID):
            return .designAnnotation(text: plain, targetNodeID: targetNodeID)
        case .prototypeReference(let designDocumentID, let isResolved):
            return .prototypeReference(
                designDocumentID: designDocumentID,
                isResolved: isResolved
            )
        }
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
