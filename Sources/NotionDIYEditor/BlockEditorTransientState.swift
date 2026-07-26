import Foundation
import NotionDIYCore

public struct BlockEditorDraftKey: Hashable, Sendable {
    public let pageID: UUID
    public let blockID: UUID

    public init(pageID: UUID, blockID: UUID) {
        self.pageID = pageID
        self.blockID = blockID
    }
}

/// Unsaved block text keyed by its originating page and block.
///
/// A draft is removed only after the caller confirms that the write reached
/// the project state. This keeps a failed or temporarily unresolvable write
/// available for a later retry.
public struct BlockEditorDraftBuffer: Equatable, Sendable {
    private enum Value: Equatable, Sendable {
        case text(String)
        case richText(RichText)

        var richText: RichText {
            switch self {
            case .text(let text):
                return .plain(text)
            case .richText(let richText):
                return richText
            }
        }
    }

    private var values: [BlockEditorDraftKey: Value] = [:]

    public init() {}

    public mutating func setText(
        _ text: String,
        pageID: UUID,
        blockID: UUID
    ) {
        values[BlockEditorDraftKey(pageID: pageID, blockID: blockID)] = .text(text)
    }

    public mutating func setRichText(
        _ richText: RichText,
        pageID: UUID,
        blockID: UUID
    ) {
        values[BlockEditorDraftKey(pageID: pageID, blockID: blockID)] = .richText(richText)
    }

    public func text(pageID: UUID, blockID: UUID) -> String? {
        values[BlockEditorDraftKey(pageID: pageID, blockID: blockID)]?.richText.plain
    }

    public func richText(pageID: UUID, blockID: UUID) -> RichText? {
        values[BlockEditorDraftKey(pageID: pageID, blockID: blockID)]?.richText
    }

    public func hasDraft(pageID: UUID, blockID: UUID) -> Bool {
        values[BlockEditorDraftKey(pageID: pageID, blockID: blockID)] != nil
    }

    public var keys: [BlockEditorDraftKey] {
        Array(values.keys)
    }

    public mutating func remove(pageID: UUID, blockID: UUID) {
        values.removeValue(
            forKey: BlockEditorDraftKey(pageID: pageID, blockID: blockID)
        )
    }

    @discardableResult
    public mutating func flush(
        pageID: UUID,
        blockID: UUID,
        write: (_ pageID: UUID, _ blockID: UUID, _ richText: RichText) -> Bool
    ) -> Bool {
        let key = BlockEditorDraftKey(pageID: pageID, blockID: blockID)
        guard let value = values[key] else { return true }
        guard write(pageID, blockID, value.richText) else { return false }
        values.removeValue(forKey: key)
        return true
    }

    @discardableResult
    public mutating func flushAll(
        write: (_ pageID: UUID, _ blockID: UUID, _ richText: RichText) -> Bool
    ) -> Bool {
        var allSucceeded = true
        for key in keys {
            if !flush(pageID: key.pageID, blockID: key.blockID, write: write) {
                allSucceeded = false
            }
        }
        return allSucceeded
    }
}

/// Stable, per-page editor presentation state that outlives SwiftUI/AppKit
/// view reconstruction. Scroll offset is ordinary model state rather than a
/// published property so bounds notifications do not invalidate the workspace.
public struct BlockEditorRestorationState: Equatable, Sendable {
    private struct PageState: Equatable, Sendable {
        var focusedBlockID: UUID?
        var selectionByBlockID: [UUID: NSRange] = [:]
        var scrollOffset: CGPoint = .zero
    }

    private var pages: [UUID: PageState] = [:]

    public init() {}

    public func focusedBlockID(pageID: UUID) -> UUID? {
        pages[pageID]?.focusedBlockID
    }

    public mutating func setFocusedBlockID(_ blockID: UUID?, pageID: UUID) {
        var page = pages[pageID] ?? PageState()
        page.focusedBlockID = blockID
        pages[pageID] = page
    }

    public func selection(blockID: UUID, pageID: UUID) -> NSRange {
        pages[pageID]?.selectionByBlockID[blockID] ?? NSRange()
    }

    public mutating func setSelection(
        _ selection: NSRange,
        blockID: UUID,
        pageID: UUID
    ) {
        var page = pages[pageID] ?? PageState()
        page.selectionByBlockID[blockID] = selection
        pages[pageID] = page
    }

    public func scrollOffset(pageID: UUID) -> CGPoint {
        pages[pageID]?.scrollOffset ?? .zero
    }

    public mutating func setScrollOffset(_ offset: CGPoint, pageID: UUID) {
        var page = pages[pageID] ?? PageState()
        page.scrollOffset = offset
        pages[pageID] = page
    }
}

public struct BlockEditorScrollObservationToken: Equatable, Sendable {
    public let pageID: UUID
    fileprivate let generation: UInt64
}

/// Rejects bounds notifications queued by a previously bound editor page.
public struct BlockEditorScrollObservationGate: Equatable, Sendable {
    private var generation: UInt64 = 0
    private var currentToken: BlockEditorScrollObservationToken?

    public init() {}

    public mutating func bind(pageID: UUID) -> BlockEditorScrollObservationToken {
        generation &+= 1
        let token = BlockEditorScrollObservationToken(
            pageID: pageID,
            generation: generation
        )
        currentToken = token
        return token
    }

    public mutating func invalidate() {
        generation &+= 1
        currentToken = nil
    }

    public func accepts(_ token: BlockEditorScrollObservationToken) -> Bool {
        currentToken == token
    }
}

/// Allows saved-offset restoration once per page/scroll-view attachment.
///
/// A search navigation consumes that attachment without restoring, so clearing
/// the search request on a later representable update cannot replay an older
/// saved offset over the search jump.
public struct BlockEditorScrollRestoreGate: Equatable, Sendable {
    private struct Attachment: Equatable, Sendable {
        let pageID: UUID
        let id: UInt64
    }

    private var currentAttachment: Attachment?

    public init() {}

    public mutating func shouldRestore(
        pageID: UUID,
        attachmentID: UInt64,
        searchNavigationActive: Bool
    ) -> Bool {
        let attachment = Attachment(pageID: pageID, id: attachmentID)
        guard currentAttachment != attachment else { return false }
        currentAttachment = attachment
        return !searchNavigationActive
    }
}
