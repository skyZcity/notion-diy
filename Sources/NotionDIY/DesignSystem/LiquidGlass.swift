import SwiftUI

struct GlassPanel<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.spacingM
    var cornerRadius: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(WorkspaceChrome.separator.opacity(0.9), lineWidth: 1)
            }
    }

    @ViewBuilder
    private var panelBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(WorkspaceChrome.contentBackground)
        }
    }
}

/// Smaller radius card for AI / ChangeSet / empty-state groups.
struct ChromeCard<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.spacingS
    @ViewBuilder var content: Content

    var body: some View {
        GlassPanel(padding: padding, cornerRadius: 12, content: { content })
    }
}

struct IconPill: View {
    var systemName: String
    var label: String

    var body: some View {
        Label(label, systemImage: systemName)
            .font(.caption.weight(.medium))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(WorkspaceChrome.secondaryFill, in: Capsule())
    }
}
