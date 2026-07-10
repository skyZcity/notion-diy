import NotionDIYCore
import SwiftUI

struct LinkEditorState: Equatable {
    var blockID: UUID
    var selectionStart: Int
    var selectionEnd: Int
    var draftURL: String
    var showsError: Bool
    var anchorMidX: CGFloat
    var anchorMinY: CGFloat
}

/// Inline link URL editor anchored near the current selection.
struct LinkEditorPopover: View {
    let state: LinkEditorState
    let onDraftChange: (String) -> Void
    let onApply: () -> Void
    let onRemove: () -> Void
    let onCancel: () -> Void

    @FocusState private var isURLFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L10n.tr("editor.linkPlaceholder"), text: Binding(
                get: { state.draftURL },
                set: { onDraftChange($0) }
            ))
            .textFieldStyle(.roundedBorder)
            .focused($isURLFieldFocused)
            .onSubmit(onApply)

            if state.showsError {
                Text(L10n.tr("editor.linkInvalid"))
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 8) {
                Button(L10n.tr("editor.linkApply")) {
                    onApply()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)

                Button(L10n.tr("editor.linkRemove")) {
                    onRemove()
                }
                .buttonStyle(.bordered)

                Spacer(minLength: 0)

                Button(L10n.tr("editor.linkCancel")) {
                    onCancel()
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(12)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .onAppear {
            isURLFieldFocused = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("editor.formatLink"))
    }
}
