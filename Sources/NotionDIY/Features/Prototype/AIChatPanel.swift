import NotionDIYCore
import SwiftUI

struct AIChatPanel: View {
    var messages: [ChatMessage]

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(messages) { message in
                        MessageBubble(message: message)
                    }
                }
                .padding(16)
            }

            composer
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("AI Designer", systemImage: "sparkles")
                .font(.title3.weight(.semibold))
            Text("Describe the prototype, then iterate on layout, visual language, and files.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
    }

    private var composer: some View {
        VStack(spacing: 10) {
            Text("Ask for a screen, component, or revision")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                .padding(12)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                IconPill(systemName: "wand.and.stars", label: "Generate")
                Spacer()
                Button(action: {}) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
    }
}

private struct MessageBubble: View {
    var message: ChatMessage

    var body: some View {
        Text(message.body)
            .font(.callout)
            .foregroundStyle(message.role == .user ? .white : .primary)
            .padding(12)
            .frame(maxWidth: 260, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private var background: Color {
        message.role == .user ? Color.accentColor : Color.primary.opacity(0.08)
    }
}