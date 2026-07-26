import SwiftUI

struct GlassPanel<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.Spacing.md
    var cornerRadius: CGFloat = WorkspaceChrome.Radius.panel
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        WorkspaceChrome.Stroke.separator.opacity(WorkspaceChrome.Opacity.emphasized),
                        lineWidth: WorkspaceChrome.StrokeWidth.hairline
                    )
            }
    }

    @ViewBuilder
    private var panelBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(WorkspaceChrome.Surface.elevated)
        }
    }
}

/// Smaller radius card for AI / ChangeSet / empty-state groups.
struct ChromeCard<Content: View>: View {
    var padding: CGFloat = WorkspaceChrome.Spacing.sm
    @ViewBuilder var content: Content

    var body: some View {
        GlassPanel(
            padding: padding,
            cornerRadius: WorkspaceChrome.Radius.card,
            content: { content }
        )
    }
}

struct IconPill: View {
    var systemName: String
    var label: String

    var body: some View {
        Label(label, systemImage: systemName)
            .font(WorkspaceChrome.Typography.caption.weight(.medium))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, WorkspaceChrome.Spacing.xs)
            .frame(height: WorkspaceChrome.ControlHeight.compact)
            .background(
                WorkspaceChrome.Surface.selected,
                in: RoundedRectangle(
                    cornerRadius: WorkspaceChrome.Radius.control,
                    style: .continuous
                )
            )
    }
}
