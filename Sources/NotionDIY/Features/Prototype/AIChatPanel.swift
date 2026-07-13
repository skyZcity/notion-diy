import NotionDIYCore
import SwiftUI

@MainActor
final class AIChatStore: ObservableObject {
    @Published private(set) var messages: [ChatMessage]
    @Published var draft: String = ""
    @Published private(set) var isSending = false
    @Published var lastError: String?
    @Published var needsSettings = false

    private let settings: AIProviderSettingsStore
    private let provider: any AIProvider
    private var streamTask: Task<Void, Never>?

    init(
        welcomeMessage: String = L10n.tr("ai.welcome"),
        settings: AIProviderSettingsStore = .shared,
        provider: any AIProvider = OpenAICompatibleProvider()
    ) {
        self.messages = [ChatMessage(role: .assistant, body: welcomeMessage)]
        self.settings = settings
        self.provider = provider
    }

    func cancel() {
        streamTask?.cancel()
        streamTask = nil
        isSending = false
    }

    func send(pageTitle: String?) {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }
        lastError = nil
        needsSettings = false

        guard let apiKey = settings.loadAPIKey(), !apiKey.isEmpty else {
            needsSettings = true
            lastError = L10n.tr("ai.error.missingKey")
            return
        }
        guard let configuration = settings.configuration else {
            needsSettings = true
            lastError = L10n.tr("ai.error.missingKey")
            return
        }

        isSending = true
        messages.append(ChatMessage(role: .user, body: trimmed))
        draft = ""
        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, body: ""))

        let history = providerHistory(excludingAssistantID: assistantID)
        let payload = AIChatMessageBuilder.build(
            pageTitle: pageTitle,
            history: history,
            userText: trimmed
        )

        streamTask = Task { @MainActor in
            do {
                for try await event in provider.streamChat(
                    messages: payload,
                    configuration: configuration,
                    apiKey: apiKey
                ) {
                    try Task.checkCancellation()
                    switch event {
                    case .delta(let chunk):
                        if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                            messages[idx].body += chunk
                        }
                    case .finished:
                        break
                    }
                }
            } catch is CancellationError {
                // keep partial assistant text
            } catch let error as AIProviderError {
                if case .cancelled = error {
                    // keep partial assistant text
                } else {
                    lastError = Self.userFacingError(error)
                    if case .missingAPIKey = error { needsSettings = true }
                    if case .invalidConfiguration = error { needsSettings = true }
                    if case .httpStatus(401, _) = error { needsSettings = true }
                }
            } catch {
                lastError = L10n.tr("ai.error.network")
            }
            isSending = false
            streamTask = nil
        }
    }

    private func providerHistory(excludingAssistantID assistantID: UUID) -> [AIChatMessage] {
        messages
            .filter { $0.id != assistantID }
            .enumerated()
            .compactMap { index, message -> AIChatMessage? in
                if index == 0, message.role == .assistant { return nil }
                switch message.role {
                case .user:
                    return AIChatMessage(role: .user, content: message.body)
                case .assistant where !message.body.isEmpty:
                    return AIChatMessage(role: .assistant, content: message.body)
                case .assistant:
                    return nil
                }
            }
    }

    private static func userFacingError(_ error: AIProviderError) -> String {
        switch error {
        case .missingAPIKey, .invalidConfiguration:
            return L10n.tr("ai.error.missingKey")
        case .httpStatus(401, _):
            return L10n.tr("ai.error.unauthorized")
        case .cancelled:
            return ""
        default:
            return L10n.tr("ai.error.network")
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
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: store.messages.last?.body) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
            }

            if let lastError = store.lastError {
                errorBanner(lastError)
            }

            composer
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        if let lastID = store.messages.last?.id {
            withAnimation {
                proxy.scrollTo(lastID, anchor: .bottom)
            }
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

    @ViewBuilder
    private func errorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)

            if store.needsSettings {
                Button(L10n.tr("ai.openSettings")) {
                    NotificationCenter.default.post(name: .openAISettings, object: nil)
                }
                .buttonStyle(.borderless)
                .font(.caption.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.red.opacity(0.08))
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
                if store.isSending {
                    Button(L10n.tr("ai.stop")) {
                        store.cancel()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        store.send(pageTitle: pageTitle)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
                }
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
