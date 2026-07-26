import AppKit
import NotionDIYCore
import NotionDIYEditor
import SwiftUI

/// Single editable block row with type badge, optional task checkbox, and key handling.
struct BlockEditorRow: View {
    let block: Block
    let depth: Int
    @ObservedObject var controller: BlockEditorController
    let store: ProjectWorkspaceStore
    let isInDraggingSubtree: Bool

    @FocusState private var isFocused: Bool

    private var isSelected: Bool {
        controller.focusedBlockID == block.id
    }

    private var supportsInlineRichText: Bool {
        block.content.supportsInlineRichText
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { controller.text(for: block) },
            set: { handleTextEdit($0) }
        )
    }

    private var showsDropIndicator: Bool {
        controller.dropProposal?.indicatorRowID == block.id
    }

    private var indicatorAlignment: Alignment {
        controller.dropProposal?.indicatorSlot == .upperHalf ? .top : .bottom
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if case .designAnnotation = block.content {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color.red)
                    .frame(width: 3)
                    .padding(.vertical, 4)
            }

            BlockDragHandle(blockID: block.id, controller: controller)

            if showsTypeBadge {
                Text(typeLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isAnnotation ? Color.red : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        isAnnotation ? Color.red.opacity(0.12) : WorkspaceChrome.secondaryFill,
                        in: Capsule()
                    )
                    .padding(.top, 6)
            } else if let marker = listMarker {
                Text(marker)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 16, alignment: .center)
                    .padding(.top, 5)
                    .accessibilityHidden(true)
            }

            if case .task(_, let isCompleted) = block.content {
                Button {
                    controller.flushDraft(for: block.id)
                    store.toggleTask(block.id)
                } label: {
                    Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.body)
                        .foregroundStyle(isCompleted ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 5)
                .accessibilityLabel(typeLabel)
            }

            VStack(alignment: .leading, spacing: 6) {
                if case .prototypeReference(let designDocumentID, let isResolved) = block.content {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(designDocumentID.uuidString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        if !isResolved {
                            Label(L10n.tr("editor.prototypeUnresolved"), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                } else {
                    BlockTextInput(
                        text: textBinding,
                        richText: supportsInlineRichText ? controller.richText(for: block) : nil,
                        mentionLiveTitles: supportsInlineRichText
                            ? mentionLiveTitles(for: controller.richText(for: block))
                            : [:],
                        isRichText: supportsInlineRichText,
                        isMultiline: usesMultilineEditor,
                        usesMonospacedFont: usesMonospacedFont,
                        textStyle: editorTextStyle,
                        minHeight: textMinHeight,
                        isFocused: isFocused,
                        selectionRange: controller.selectionRange(for: block.id),
                        textFocusRestoreGeneration: controller.textFocusRestoreGeneration,
                        onRichTextChange: supportsInlineRichText ? { handleRichTextEdit($0) } : nil,
                        onSelectionChange: { controller.updateSelection($0, for: block.id) },
                        onSelectionAnchorChange: supportsInlineRichText
                            ? { controller.updateRawSelectionAnchor($0, for: block.id) }
                            : nil,
                        typingMarks: supportsInlineRichText
                            ? controller.typingMarks(for: block.id)
                            : [],
                        onToggleMark: supportsInlineRichText
                            ? { type in
                                controller.toggleMark(type)
                                return true
                            }
                            : nil,
                        onLinkShortcut: supportsInlineRichText
                            ? {
                                controller.requestLinkEdit()
                                return true
                            }
                            : nil,
                        onMentionClick: supportsInlineRichText
                            ? { pageID in
                                guard store.isActivePage(pageID) else { return }
                                store.selectPage(pageID)
                            }
                            : nil,
                        onReturn: {
                            controller.handleReturn(blockID: block.id)
                            return true
                        },
                        onBackspaceAtStart: {
                            let text = controller.text(for: block)
                            let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            controller.handleBackspace(
                                blockID: block.id,
                                cursorAtStart: true,
                                isEmpty: isEmpty
                            )
                            return true
                        },
                        onTab: { shift in
                            controller.handleTab(blockID: block.id, shift: shift)
                            return true
                        },
                        onEscape: {
                            if controller.linkEditor != nil {
                                controller.cancelLinkEditor()
                                return true
                            }
                            if controller.mention != nil {
                                controller.cancelMention()
                                return true
                            }
                            guard controller.slash != nil else { return false }
                            controller.cancelSlash()
                            return true
                        },
                        onMoveMenu: { delta in
                            if controller.mention != nil {
                                moveMentionSelection(by: delta)
                                return true
                            }
                            guard controller.slash != nil else { return false }
                            moveSlashSelection(by: delta)
                            return true
                        }
                    )
                    .focused($isFocused)
                    .frame(minHeight: textMinHeight)
                    .frame(maxHeight: textMaxHeight)

                    if case let .designAnnotation(_, targetNodeID) = block.content {
                        HStack(spacing: 8) {
                            if let targetNodeID {
                                Text(targetNodeID.uuidString.prefix(8) + "…")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Button(L10n.tr("editor.annotation.linkSelected")) {
                                store.linkFocusedAnnotationToSelectedCanvasNode(block.id)
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                            .disabled(store.canvasSelectedNodeID == nil)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            controller.updateTextFieldFrame(
                                geo.frame(in: .named("blockEditor")),
                                for: block.id
                            )
                        }
                        .onChange(of: geo.frame(in: .named("blockEditor"))) { _, frame in
                            controller.updateTextFieldFrame(frame, for: block.id)
                        }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .padding(.leading, CGFloat(depth) * CGFloat(BlockDropResolver.indentWidthPoints))
        .opacity(isInDraggingSubtree ? 0.35 : 1)
        .overlay(alignment: indicatorAlignment) {
            if showsDropIndicator {
                let proposal = controller.dropProposal
                let targetDepth = proposal?.indentDepth ?? depth
                let relative = CGFloat(targetDepth - depth) * CGFloat(BlockDropResolver.indentWidthPoints)
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(height: 2)
                    .offset(x: relative)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? WorkspaceChrome.rowSelected : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            controller.focusedBlockID = block.id
            isFocused = true
        }
        .onAppear {
            isFocused = controller.focusedBlockID == block.id
        }
        .onChange(of: controller.focusedBlockID) { _, newValue in
            isFocused = (newValue == block.id)
            if newValue == block.id {
                store.syncAnnotationHighlights(focusedBlockID: block.id)
            }
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                controller.focusedBlockID = block.id
                store.syncAnnotationHighlights(focusedBlockID: block.id)
            } else if controller.focusedBlockID == block.id {
                controller.flushDraft(for: block.id)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(typeLabel)")
    }

    private var isAnnotation: Bool {
        if case .designAnnotation = block.content { return true }
        return false
    }

    /// Keep chrome badges only for special / less obvious block types.
    private var showsTypeBadge: Bool {
        switch block.content {
        case .code, .designTask, .designAnnotation, .prototypeReference, .quote:
            return true
        default:
            return false
        }
    }

    private var listMarker: String? {
        switch block.content {
        case .bulletedListItem:
            return "•"
        case .numberedListItem:
            return "·"
        default:
            return nil
        }
    }

    private var usesMonospacedFont: Bool {
        if case .code = block.content { return true }
        return false
    }

    private var usesMultilineEditor: Bool {
        switch block.content {
        case .code, .quote, .designTask, .designAnnotation:
            return true
        default:
            // Paragraphs/headings wrap; keep vertical scroll available so long lines stay visible.
            return true
        }
    }

    private var editorTextStyle: BlockEditorTextStyle {
        switch block.content {
        case .heading(.one, _):
            return .heading1
        case .heading(.two, _):
            return .heading2
        case .heading(.three, _):
            return .heading3
        case .code:
            return .code
        case .quote:
            return .quote
        default:
            return .body
        }
    }

    private var textMinHeight: CGFloat {
        switch block.content {
        case .code:
            return 88
        case .quote, .designTask, .designAnnotation:
            return 56
        case .heading(.one, _):
            return 36
        default:
            return 28
        }
    }

    private var textMaxHeight: CGFloat {
        switch block.content {
        case .code:
            return 280
        case .quote, .designTask, .designAnnotation:
            return 200
        default:
            return 160
        }
    }

    private func mentionLiveTitles(for rich: RichText) -> [UUID: String] {
        var titles: [UUID: String] = [:]
        for mark in rich.marks where mark.type == .mention {
            guard let pageID = mark.pageID,
                  store.isActivePage(pageID),
                  let title = store.pageTitle(for: pageID)
            else { continue }
            titles[pageID] = title
        }
        return titles
    }

    private var typeLabel: String {
        switch block.content {
        case .paragraph:
            return L10n.tr("block.paragraph")
        case .heading(.one, _):
            return L10n.tr("block.heading1")
        case .heading(.two, _):
            return L10n.tr("block.heading2")
        case .heading(.three, _):
            return L10n.tr("block.heading3")
        case .bulletedListItem:
            return L10n.tr("block.bulleted")
        case .numberedListItem:
            return L10n.tr("block.numbered")
        case .task:
            return L10n.tr("block.task")
        case .quote:
            return L10n.tr("block.quote")
        case .code:
            return L10n.tr("block.code")
        case .designTask:
            return L10n.tr("block.designTask")
        case .designAnnotation:
            return L10n.tr("block.designAnnotation")
        case .prototypeReference:
            return L10n.tr("block.prototypeReference")
        }
    }

    private func handleTextEdit(_ newText: String) {
        let previous = controller.text(for: block)
        controller.setText(newText, for: block.id)
        handleSlashAfterEdit(previous: previous, newText: newText)
    }

    private func handleRichTextEdit(_ rich: RichText) {
        let previous = controller.text(for: block)
        controller.setRichText(rich, for: block.id)
        handleMentionAfterEdit(rich: rich)
        handleSlashAfterEdit(previous: previous, newText: rich.plain)
    }

    private func handleMentionAfterEdit(rich: RichText) {
        guard supportsInlineRichText else { return }

        let cursor = controller.selectionRange(for: block.id).location
        let nsPlain = rich.plain as NSString
        let atScalar = UInt16("@".utf16.first!)

        if let mention = controller.mention, mention.blockID == block.id {
            let atLocation = mention.atUTF16Location
            if atLocation >= nsPlain.length || nsPlain.character(at: atLocation) != atScalar {
                controller.cancelMention()
                return
            }
            if cursor <= atLocation {
                controller.cancelMention()
                return
            }
            let filterStart = atLocation + 1
            let filterLength = cursor - filterStart
            guard filterLength >= 0 else {
                controller.cancelMention()
                return
            }
            let filter = nsPlain.substring(with: NSRange(location: filterStart, length: filterLength))
            if filter.contains(where: { $0.isWhitespace || $0 == "@" }) {
                controller.cancelMention()
                return
            }
            controller.updateMentionFilter(filter)
            return
        }

        guard cursor > 0 else { return }
        let atIndex = cursor - 1
        guard nsPlain.character(at: atIndex) == atScalar else { return }
        guard !isInsideMentionMark(in: rich, at: atIndex) else { return }
        controller.beginMention(blockID: block.id, atUTF16Location: atIndex)
        if cursor > atIndex + 1 {
            let filter = nsPlain.substring(
                with: NSRange(location: atIndex + 1, length: cursor - atIndex - 1)
            )
            controller.updateMentionFilter(filter)
        }
    }

    private func isInsideMentionMark(in rich: RichText, at location: Int) -> Bool {
        rich.marks.contains { mark in
            mark.type == .mention && location >= mark.start && location < mark.end
        }
    }

    private func handleSlashAfterEdit(previous: String, newText: String) {
        if controller.mention?.blockID == block.id {
            return
        }

        if controller.slash?.blockID == block.id {
            if newText.hasPrefix("/") {
                controller.updateSlashFilter(String(newText.dropFirst()))
            } else {
                controller.cancelSlash()
            }
            return
        }

        let shouldBeginSlash =
            newText == "/"
            || (previous.isEmpty && newText.hasPrefix("/"))
            || (newText.hasPrefix("/") && previous == String(newText.dropFirst()))

        if shouldBeginSlash {
            controller.beginSlash(blockID: block.id)
            controller.updateSlashFilter(String(newText.dropFirst()))
        }
    }

    private func moveSlashSelection(by delta: Int) {
        guard var slash = controller.slash else { return }
        let count = controller.filteredSlashItems.count
        guard count > 0 else { return }
        let next = (slash.selectedIndex + delta + count) % count
        slash.selectedIndex = next
        controller.slash = slash
    }

    private func moveMentionSelection(by delta: Int) {
        guard var mention = controller.mention else { return }
        let count = controller.filteredMentionPages.count
        guard count > 0 else { return }
        let next = (mention.selectedIndex + delta + count) % count
        mention.selectedIndex = next
        controller.mention = mention
    }
}

// MARK: - AppKit text input

private final class BlockTextView: NSTextView {
    var onToggleMark: ((TextMarkType) -> Bool)?
    var onLinkShortcut: (() -> Bool)?
    var onMentionClick: ((UUID) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let layoutManager = layoutManager,
              let textContainer = textContainer
        else {
            super.mouseDown(with: event)
            return
        }

        let glyphIndex = layoutManager.glyphIndex(for: point, in: textContainer)
        let characterIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
        if characterIndex < textStorage?.length ?? 0,
           let pageIDString = textStorage?.attribute(
               .notionDIYMentionPageID,
               at: characterIndex,
               effectiveRange: nil
           ) as? String,
           let pageID = UUID(uuidString: pageIDString)
        {
            onMentionClick?(pageID)
            return
        }

        super.mouseDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "b":
            return onToggleMark?(.bold) ?? false
        case "i":
            return onToggleMark?(.italic) ?? false
        case "e":
            return onToggleMark?(.code) ?? false
        case "k":
            return onLinkShortcut?() ?? false
        default:
            return super.performKeyEquivalent(with: event)
        }
    }

    override func paste(_ sender: Any?) {
        guard isRichText, let string = NSPasteboard.general.string(forType: .string) else {
            super.paste(sender)
            return
        }
        insertText(string, replacementRange: selectedRange())
    }
}

/// Visual scale for block text (maps content type → AppKit font).
private enum BlockEditorTextStyle {
    case body
    case heading1
    case heading2
    case heading3
    case code
    case quote

    var font: NSFont {
        switch self {
        case .body, .quote:
            return NSFont.systemFont(ofSize: NSFont.systemFontSize + 1, weight: .regular)
        case .heading1:
            return NSFont.systemFont(ofSize: 26, weight: .bold)
        case .heading2:
            return NSFont.systemFont(ofSize: 20, weight: .semibold)
        case .heading3:
            return NSFont.systemFont(ofSize: 16, weight: .semibold)
        case .code:
            return NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        }
    }
}

/// NSTextView wrapper with optional attributed rich-text editing.
private struct BlockTextInput: NSViewRepresentable {
    @Binding var text: String
    var richText: RichText?
    var mentionLiveTitles: [UUID: String] = [:]
    var isRichText: Bool
    var isMultiline: Bool
    var usesMonospacedFont: Bool
    var textStyle: BlockEditorTextStyle = .body
    var minHeight: CGFloat
    var isFocused: Bool
    var selectionRange: NSRange
    var textFocusRestoreGeneration: Int = 0
    var onRichTextChange: ((RichText) -> Void)?
    var onSelectionChange: ((NSRange) -> Void)?
    var onSelectionAnchorChange: ((CGRect?) -> Void)?
    var typingMarks: Set<TextMarkType> = []
    var onToggleMark: ((TextMarkType) -> Bool)?
    var onLinkShortcut: (() -> Bool)?
    var onMentionClick: ((UUID) -> Void)?
    var onReturn: () -> Bool
    var onBackspaceAtStart: () -> Bool
    var onTab: (_ shift: Bool) -> Bool
    var onEscape: () -> Bool
    var onMoveMenu: (_ delta: Int) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        WorkspaceScrollbarAppearance.configure(scrollView)
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let textView = BlockTextView()
        textView.isRichText = isRichText
        textView.allowsUndo = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.font = preferredFont()
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.selectedTextBackgroundColor,
            .foregroundColor: NSColor.selectedTextColor
        ]
        textView.delegate = context.coordinator
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(
            width: scrollView.contentSize.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.minSize = NSSize(width: 0, height: minHeight)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.onToggleMark = onToggleMark
        textView.onLinkShortcut = onLinkShortcut
        textView.onMentionClick = onMentionClick

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.performModelUpdate {
            applyContent(to: textView)
            restoreSelection(in: textView)
        }
        context.coordinator.lastTextFocusRestoreGeneration = textFocusRestoreGeneration
        context.coordinator.recordRenderedPresentation(
            isRichText: isRichText,
            baseFont: preferredFont(),
            mentionLiveTitles: mentionLiveTitles
        )
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? BlockTextView else { return }
        let baseFont = preferredFont()
        textView.isRichText = isRichText
        if !isRichText {
            context.coordinator.performModelUpdate {
                if textView.font != baseFont {
                    textView.font = baseFont
                }
            }
        }
        textView.onToggleMark = onToggleMark
        textView.onLinkShortcut = onLinkShortcut
        textView.onMentionClick = onMentionClick
        context.coordinator.performModelUpdate {
            applyBaseColors(to: textView)
        }

        let isEditing = textView.window?.firstResponder === textView
        // While the user is typing, do not replace the whole storage — that hides IME/input.
        if !isEditing {
            if isRichText {
                guard let richText else { return }
                let presentationChanged = context.coordinator.renderedPresentationDiffers(
                    isRichText: true,
                    baseFont: baseFont,
                    mentionLiveTitles: mentionLiveTitles
                )
                if presentationChanged || !RichTextCodec.semanticallyMatches(
                    textView.attributedString(),
                    target: richText
                ) {
                    let selected = textView.selectedRanges
                    context.coordinator.performModelUpdate {
                        textView.textStorage?.setAttributedString(
                            RichTextCodec.attributedString(
                                from: richText,
                                baseFont: baseFont,
                                liveTitles: mentionLiveTitles
                            )
                        )
                        textView.selectedRanges = selected
                    }
                    context.coordinator.recordRenderedPresentation(
                        isRichText: true,
                        baseFont: baseFont,
                        mentionLiveTitles: mentionLiveTitles
                    )
                }
            } else if textView.string != text {
                let selected = textView.selectedRanges
                context.coordinator.performModelUpdate {
                    textView.string = text
                    textView.selectedRanges = selected
                }
                context.coordinator.recordRenderedPresentation(
                    isRichText: false,
                    baseFont: baseFont,
                    mentionLiveTitles: [:]
                )
            }
        }

        if isRichText {
            applyTypingAttributes(to: textView)
        }

        if isFocused, textView.window?.firstResponder !== textView {
            textView.window?.makeFirstResponder(textView)
        }

        if textFocusRestoreGeneration != context.coordinator.lastTextFocusRestoreGeneration {
            context.coordinator.lastTextFocusRestoreGeneration = textFocusRestoreGeneration
            context.coordinator.performModelUpdate {
                restoreSelection(in: textView)
            }
            if isFocused {
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let textView = nsView.documentView as? NSTextView,
              let container = textView.textContainer,
              let layoutManager = textView.layoutManager
        else {
            return CGSize(width: proposal.width ?? 0, height: minHeight)
        }
        let width = max(proposal.width ?? nsView.bounds.width, 40)
        container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        let height = max(
            minHeight,
            ceil(used.height + textView.textContainerInset.height * 2 + 2)
        )
        return CGSize(width: width, height: height)
    }

    private func applyBaseColors(to textView: NSTextView) {
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        if let storage = textView.textStorage, storage.length > 0 {
            let full = NSRange(location: 0, length: storage.length)
            storage.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
                if value == nil {
                    storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: range)
                }
            }
        }
    }

    private func applyContent(to textView: NSTextView) {
        if isRichText, let richText {
            textView.textStorage?.setAttributedString(
                RichTextCodec.attributedString(
                    from: richText,
                    baseFont: preferredFont(),
                    liveTitles: mentionLiveTitles
                )
            )
        } else {
            textView.string = text
        }
        applyBaseColors(to: textView)
    }

    private func preferredFont() -> NSFont {
        if usesMonospacedFont {
            return BlockEditorTextStyle.code.font
        }
        return textStyle.font
    }

    private func applyTypingAttributes(to textView: NSTextView) {
        guard isRichText, isFocused, textView.selectedRange().length == 0 else { return }
        textView.typingAttributes = RichTextCodec.typingAttributes(
            for: typingMarks,
            baseFont: preferredFont()
        )
    }

    private func restoreSelection(in textView: NSTextView) {
        let textLength = (textView.string as NSString).length
        let location = min(max(0, selectionRange.location), textLength)
        let availableLength = textLength - location
        let length = min(max(0, selectionRange.length), availableLength)
        let clamped = NSRange(location: location, length: length)
        guard textView.selectedRange() != clamped else { return }
        textView.setSelectedRange(clamped)
    }

    private func reportSelectionAnchor(from textView: NSTextView) {
        guard textView.selectedRange().length > 0 else {
            onSelectionAnchorChange?(nil)
            return
        }
        var actualRange = NSRange()
        let screenRect = textView.firstRect(
            forCharacterRange: textView.selectedRange(),
            actualRange: &actualRange
        )
        guard let window = textView.window,
              let scrollView = textView.enclosingScrollView
        else {
            onSelectionAnchorChange?(nil)
            return
        }
        let windowRect = window.convertFromScreen(screenRect)
        let inScrollView = scrollView.convert(windowRect, from: nil)
        let scrollHeight = scrollView.bounds.height
        let topLeadingRect = CGRect(
            x: inScrollView.origin.x,
            y: scrollHeight - inScrollView.origin.y - inScrollView.height,
            width: inScrollView.width,
            height: inScrollView.height
        )
        onSelectionAnchorChange?(topLeadingRect)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: BlockTextInput
        weak var textView: NSTextView?
        var lastTextFocusRestoreGeneration = 0
        private(set) var isApplyingModelUpdate = false
        private var renderedIsRichText: Bool?
        private var renderedBaseFont: NSFont?
        private var renderedMentionLiveTitles: [UUID: String] = [:]

        init(parent: BlockTextInput) {
            self.parent = parent
        }

        func performModelUpdate(_ update: () -> Void) {
            guard !isApplyingModelUpdate else {
                update()
                return
            }
            isApplyingModelUpdate = true
            defer { isApplyingModelUpdate = false }
            update()
        }

        func renderedPresentationDiffers(
            isRichText: Bool,
            baseFont: NSFont,
            mentionLiveTitles: [UUID: String]
        ) -> Bool {
            renderedIsRichText != isRichText
                || renderedBaseFont != baseFont
                || renderedMentionLiveTitles != mentionLiveTitles
        }

        func recordRenderedPresentation(
            isRichText: Bool,
            baseFont: NSFont,
            mentionLiveTitles: [UUID: String]
        ) {
            renderedIsRichText = isRichText
            renderedBaseFont = baseFont
            renderedMentionLiveTitles = mentionLiveTitles
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingModelUpdate, let textView else { return }
            parent.applyBaseColors(to: textView)
            parent.onSelectionChange?(textView.selectedRange())
            if parent.isRichText {
                let rich = RichTextCodec.richText(from: textView.attributedString(), preferSnapshots: true)
                parent.onRichTextChange?(rich)
            } else {
                parent.text = textView.string
            }
            textView.scrollRangeToVisible(textView.selectedRange())
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplyingModelUpdate, let textView else { return }
            parent.onSelectionChange?(textView.selectedRange())
            parent.reportSelectionAnchor(from: textView)
            parent.applyTypingAttributes(to: textView)
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                return parent.onReturn()
            case #selector(NSResponder.insertTab(_:)):
                return parent.onTab(false)
            case #selector(NSResponder.insertBacktab(_:)):
                return parent.onTab(true)
            case #selector(NSResponder.deleteBackward(_:)):
                if textView.selectedRange().location == 0,
                   textView.selectedRange().length == 0
                {
                    return parent.onBackspaceAtStart()
                }
                return false
            case #selector(NSResponder.cancelOperation(_:)):
                return parent.onEscape()
            case #selector(NSResponder.moveUp(_:)):
                return parent.onMoveMenu(-1)
            case #selector(NSResponder.moveDown(_:)):
                return parent.onMoveMenu(1)
            default:
                return false
            }
        }
    }
}
