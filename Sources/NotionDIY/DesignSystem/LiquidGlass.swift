import SwiftUI

struct GlassPanel<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
    }

    @ViewBuilder
    private var panelBackground: some View {
        if #available(macOS 15.0, *) {
            Rectangle().fill(.regularMaterial)
        } else {
            Rectangle().fill(Color(nsColor: .windowBackgroundColor))
        }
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
            .background(Color.primary.opacity(0.07), in: Capsule())
    }
}