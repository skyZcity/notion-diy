import NotionDIYCore
import SwiftUI

/// Single editable block row with type badge, optional task checkbox, and key handling.
struct BlockEditorRow: View {
    let block: Block
    let depth: Int
    @ObservedObject var controller: BlockEditorController
    let store: ProjectWorkspaceStore

    @FocusState private var isFocused: Bool

    private var isSelected: Bool {
        controller.focusedBlockID == block.id
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { controller.text(for: block) },
            set: { handleTextEdit($0) }
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(typeLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.07), in: Capsule())
                .padding(.top, 4)

            if case .task(_, let isCompleted) = block.content {
                Button {
                    controller.flushDraft(for: block.id)
                    store.toggleTask(block.id)
                } label: {
                    Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isCompleted ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                .accessibilityLabel(typeLabel)
            }

            VStack(alignment: .leading, spacing: 4) {
                if usesMultilineEditor {
                    TextEditor(text: textBinding)
                        .font(editorFont)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: multilineMinHeight, maxHeight: 160)
                        .focused($isFocused)
                } else if case .prototypeReference(let designDocumentID, let isResolved) = block.content {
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
                    TextField(typeLabel, text: textBinding, axis: .vertical)
                        .font(editorFont)
                        .textFieldStyle(.plain)
                        .lineLimit(1...6)
                        .focused($isFocused)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .padding(.leading, CGFloat(depth) * 18)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor.opacity(0.45) : Color.clear,
                    lineWidth: 1
                )
        }
        .contentShape(Rectangle())
        .onTapGesture {
            controller.focusedBlockID = block.id
            isFocused = true
        }
        .onChange(of: controller.focusedBlockID) { _, newValue in
            isFocused = (newValue == block.id)
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                controller.focusedBlockID = block.id
            } else if controller.focusedBlockID == block.id {
                controller.flushDraft(for: block.id)
            }
        }
        .onKeyPress(keys: [.return, .tab, .delete, .escape, .upArrow, .downArrow]) { press in
            handleKeyPress(press)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(typeLabel)")
    }

    private var usesMultilineEditor: Bool {
        switch block.content {
        case .code, .quote, .designTask:
            return true
        default:
            return false
        }
    }

    private var multilineMinHeight: CGFloat {
        switch block.content {
        case .code:
            return 72
        default:
            return 48
        }
    }

    private var editorFont: Font {
        switch block.content {
        case .heading(.one, _):
            return .title2.weight(.semibold)
        case .heading(.two, _):
            return .title3.weight(.semibold)
        case .heading(.three, _):
            return .headline
        case .code:
            return .body.monospaced()
        default:
            return .body
        }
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
        case .prototypeReference:
            return L10n.tr("block.prototypeReference")
        }
    }

    private func handleTextEdit(_ newText: String) {
        let previous = controller.text(for: block)
        controller.setText(newText, for: block.id)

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

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .return:
            if press.modifiers.contains(.shift) {
                return .ignored
            }
            controller.handleReturn(blockID: block.id)
            return .handled

        case .tab:
            controller.handleTab(blockID: block.id, shift: press.modifiers.contains(.shift))
            return .handled

        case .delete:
            let text = controller.text(for: block)
            let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if isEmpty {
                controller.handleBackspace(blockID: block.id, cursorAtStart: true, isEmpty: true)
                return .handled
            }
            // Without AppKit selection, only empty-block delete is intercepted here.
            // Merge-at-start still works when the field is empty after prior edits.
            return .ignored

        case .escape:
            if controller.slash != nil {
                controller.cancelSlash()
                return .handled
            }
            return .ignored

        case .upArrow:
            guard controller.slash != nil else { return .ignored }
            moveSlashSelection(by: -1)
            return .handled

        case .downArrow:
            guard controller.slash != nil else { return .ignored }
            moveSlashSelection(by: 1)
            return .handled

        default:
            return .ignored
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
}
