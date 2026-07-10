import NotionDIYCore
import SwiftUI

@MainActor
final class AIChatStore: ObservableObject {
    @Published private(set) var messages: [ChatMessage]
    @Published var draft: String = ""
    @Published private(set) var isSending = false

    init(welcomeMessage: String = L10n.tr("ai.welcome")) {
        self.messages = [
            ChatMessage(role: .assistant, body: welcomeMessage)
        ]
    }

    func send(pageTitle: String?) {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }

        isSending = true
        messages.append(ChatMessage(role: .user, body: trimmed))
        draft = ""

        let reply: String
        if let pageTitle, !pageTitle.isEmpty {
            reply = L10n.tr("ai.localReply", trimmed, pageTitle)
        } else {
            reply = L10n.tr("ai.localReply.noPage", trimmed)
        }

        // Keep UI responsive and mimic a short generation delay.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            messages.append(ChatMessage(role: .assistant, body: reply))
            isSending = false
        }
    }
}

struct AIChatPanel: View {
    @ObservedObject var store: AIChatStore
    var pageTitle: String?

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.messages) { message in
                            MessageBubble(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: store.messages.count) { _, _ in
                    if let lastID = store.messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }

            composer
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.tr("ai.title"), systemImage: "sparkles")
                .font(.title3.weight(.semibold))
            Text(contextHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
    }

    private var contextHint: String {
        if let pageTitle, !pageTitle.isEmpty {
            return L10n.tr("ai.hint.page", pageTitle)
        }
        return L10n.tr("ai.hint.select")
    }

    private var composer: some View {
        VStack(spacing: 10) {
            TextEditor(text: $store.draft)
                .font(.callout)
                .frame(minHeight: 64, maxHeight: 120)
                .padding(8)
                .background(
                    Color(nsColor: .textBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(alignment: .topLeading) {
                    if store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(L10n.tr("ai.placeholder"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

            HStack {
                IconPill(systemName: "wand.and.stars", label: L10n.tr("ai.generate"))
                Spacer()
                Button {
                    store.send(pageTitle: pageTitle)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(
                    store.isSending
                        || store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .keyboardShortcut(.return, modifiers: [.command])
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
            .textSelection(.enabled)
    }

    private var background: Color {
        message.role == .user ? Color.accentColor : Color.primary.opacity(0.08)
    }
}
