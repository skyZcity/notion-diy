import NotionDIYCore
import SwiftUI

struct FormatBarState: Equatable {
    var blockID: UUID
    var selectionStart: Int
    var selectionEnd: Int
    var activeMarks: Set<TextMarkType>
    var anchorMidX: CGFloat
    var anchorMinY: CGFloat
}

/// Floating mark toggles for the current non-empty rich-text selection.
struct FormatBar: View {
    let state: FormatBarState
    let onToggle: (TextMarkType) -> Void

    var body: some View {
        HStack(spacing: 2) {
            formatButton(
                type: .bold,
                systemImage: "bold",
                label: L10n.tr("editor.formatBold")
            )
            formatButton(
                type: .italic,
                systemImage: "italic",
                label: L10n.tr("editor.formatItalic")
            )
            formatButton(
                type: .code,
                systemImage: "chevron.left.forwardslash.chevron.right",
                label: L10n.tr("editor.formatCode")
            )
            formatButton(
                type: .link,
                systemImage: "link",
                label: L10n.tr("editor.formatLink")
            )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("editor.formatBar"))
    }

    private func formatButton(type: TextMarkType, systemImage: String, label: String) -> some View {
        let isActive = state.activeMarks.contains(type)
        return Button {
            onToggle(type)
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? Color.accentColor : .primary)
                .frame(width: 28, height: 28)
                .background(
                    isActive ? Color.accentColor.opacity(0.14) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
