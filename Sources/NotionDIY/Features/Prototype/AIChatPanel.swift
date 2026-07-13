import NotionDIYCore
import SwiftUI

@MainActor
final class AIChatStore: ObservableObject {
    @Published private(set) var messages: [ChatMessage]
    @Published var draft: String = ""
    @Published private(set) var isSending = false
    @Published var lastError: String?
    @Published var needsSettings = false
    @Published private(set) var pendingChangeSets: [UUID: PendingChangeSet] = [:]

    private let settings: AIProviderSettingsStore
    private let provider: any AIProvider
    private weak var workspace: ProjectWorkspaceStore?
    private var streamTask: Task<Void, Never>?

    init(
        welcomeMessage: String = L10n.tr("ai.welcome"),
        settings: AIProviderSettingsStore = .shared,
        provider: any AIProvider = OpenAICompatibleProvider(),
        workspace: ProjectWorkspaceStore? = nil
    ) {
        self.messages = [ChatMessage(role: .assistant, body: welcomeMessage)]
        self.settings = settings
        self.provider = provider
        self.workspace = workspace
    }

    func bindWorkspace(_ workspace: ProjectWorkspaceStore) {
        self.workspace = workspace
    }

    func syncPendingChangeSetStatuses(selectedPageID: UUID?) {
        for (messageID, pending) in pendingChangeSets {
            guard pending.status == .pending else { continue }
            if pending.changeSet.pageID != selectedPageID {
                pendingChangeSets[messageID]?.status = .blockedPageMismatch
            }
        }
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

        if let pageContext = workspace?.selectedPageContext() {
            sendWithTools(
                pageContext: pageContext,
                userText: trimmed,
                configuration: configuration,
                apiKey: apiKey
            )
        } else {
            sendStreaming(
                pageTitle: pageTitle,
                userText: trimmed,
                configuration: configuration,
                apiKey: apiKey
            )
        }
    }

    func applyPendingChangeSet(messageID: UUID) {
        guard var pending = pendingChangeSets[messageID],
              pending.status == .pending,
              let workspace
        else {
            return
        }
        guard workspace.selectedPageID == pending.changeSet.pageID else {
            pending.status = .blockedPageMismatch
            pendingChangeSets[messageID] = pending
            return
        }
        guard workspace.applyBlockChangeSet(pending.changeSet) else { return }
        pending.status = .applied
        pendingChangeSets[messageID] = pending
    }

    func dismissPendingChangeSet(messageID: UUID) {
        guard var pending = pendingChangeSets[messageID] else { return }
        guard pending.status == .pending || pending.status == .blockedPageMismatch else { return }
        pending.status = .dismissed
        pendingChangeSets[messageID] = pending
    }

    private func sendStreaming(
        pageTitle: String?,
        userText: String,
        configuration: AIProviderConfiguration,
        apiKey: String
    ) {
        isSending = true
        messages.append(ChatMessage(role: .user, body: userText))
        draft = ""
        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, body: ""))

        let history = providerHistory(excludingAssistantID: assistantID)
        let payload = AIChatMessageBuilder.build(
            pageTitle: pageTitle,
            history: history,
            userText: userText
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

    private func sendWithTools(
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        userText: String,
        configuration: AIProviderConfiguration,
        apiKey: String
    ) {
        isSending = true
        messages.append(ChatMessage(role: .user, body: userText))
        draft = ""
        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, body: ""))

        let history = providerHistory(excludingAssistantID: assistantID)
        let payload = buildToolsPayload(
            pageContext: pageContext,
            history: history,
            userText: userText
        )

        streamTask = Task { @MainActor in
            do {
                let result = try await provider.completeWithTools(
                    messages: payload,
                    configuration: configuration,
                    apiKey: apiKey,
                    tools: [.proposeBlockChangeSet]
                )
                try Task.checkCancellation()
                switch result {
                case .message(let text):
                    if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                        messages[idx].body = text
                    }
                case .toolCalls(let calls):
                    handleToolCalls(
                        calls,
                        assistantID: assistantID,
                        pageContext: pageContext
                    )
                }
            } catch is CancellationError {
                // keep partial state
            } catch let error as AIProviderError {
                if case .cancelled = error {
                    // keep partial state
                } else {
                    lastError = Self.userFacingError(error)
                    if case .missingAPIKey = error { needsSettings = true }
                    if case .invalidConfiguration = error { needsSettings = true }
                    if case .httpStatus(401, _) = error { needsSettings = true }
                    removeEmptyAssistantMessage(id: assistantID)
                }
            } catch {
                lastError = L10n.tr("ai.error.network")
                removeEmptyAssistantMessage(id: assistantID)
            }
            isSending = false
            streamTask = nil
        }
    }

    private func handleToolCalls(
        _ calls: [AIToolCall],
        assistantID: UUID,
        pageContext: (pageID: UUID, title: String, blocks: [Block])
    ) {
        guard let call = calls.first(where: { $0.name == AIToolDefinition.proposeBlockChangeSet.name }) else {
            if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                messages[idx].body = L10n.tr("ai.changeset.error.noTool")
            }
            return
        }

        do {
            let changeSet = try BlockChangeSetDecoding.decode(fromArgumentsJSON: call.argumentsJSON)
            guard let document = workspace?.selectedPageDocument else {
                setAssistantError(assistantID, L10n.tr("ai.changeset.error.noPage"))
                return
            }
            switch ChangeSetValidator.validate(
                changeSet,
                selectedPageID: pageContext.pageID,
                document: document
            ) {
            case .success:
                if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                    messages[idx].body = L10n.tr("ai.changeset.proposed")
                }
                pendingChangeSets[assistantID] = PendingChangeSet(
                    id: assistantID,
                    changeSet: changeSet,
                    status: .pending
                )
            case .failure(let error):
                setAssistantError(assistantID, Self.validationErrorMessage(error))
            }
        } catch {
            setAssistantError(assistantID, L10n.tr("ai.changeset.error.decode"))
        }
    }

    private func buildToolsPayload(
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        history: [AIChatMessage],
        userText: String
    ) -> [AIChatMessage] {
        let built = PageContextBuilder.build(
            pageID: pageContext.pageID,
            title: pageContext.title,
            blocks: pageContext.blocks
        )
        var system = AIChatMessageBuilder.defaultSystemPrompt
        system += " Current page title: \(pageContext.title)."
        system += " When the user asks to edit page blocks, call propose_block_changeset with a ChangeSet for pageID \(pageContext.pageID.uuidString). For general questions, reply with text only."
        system += "\n\nPage blocks (id|kind|plain):\n" + built.text
        if built.truncated {
            system += "\n\n(Additional blocks omitted — context truncated.)"
        }

        let recent: [AIChatMessage]
        if history.count > 20 {
            recent = Array(history.suffix(20))
        } else {
            recent = history
        }

        return [AIChatMessage(role: .system, content: system)]
            + recent
            + [AIChatMessage(role: .user, content: userText)]
    }

    private func setAssistantError(_ assistantID: UUID, _ message: String) {
        if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
            messages[idx].body = message
        }
    }

    private func removeEmptyAssistantMessage(id: UUID) {
        if let idx = messages.firstIndex(where: { $0.id == id }),
           messages[idx].body.isEmpty
        {
            messages.remove(at: idx)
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

    private static func validationErrorMessage(_ error: ChangeSetValidationError) -> String {
        switch error {
        case .emptyOperations:
            return L10n.tr("ai.changeset.error.empty")
        case .pageMismatch:
            return L10n.tr("ai.changeset.error.pageMismatch")
        case .unknownBlockID:
            return L10n.tr("ai.changeset.error.unknownBlock")
        case .unsupportedHeadingLevel(let level):
            return L10n.tr("ai.changeset.error.headingLevel", level)
        case .emptyPlain:
            return L10n.tr("ai.changeset.error.emptyPlain")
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
    var selectedPageID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.messages) { message in
                            VStack(alignment: .leading, spacing: 8) {
                                if !message.body.isEmpty {
                                    MessageBubble(message: message)
                                }
                                if let pending = store.pendingChangeSets[message.id] {
                                    ChangeSetCardView(
                                        pending: pending,
                                        selectedPageID: selectedPageID,
                                        onApply: { store.applyPendingChangeSet(messageID: message.id) },
                                        onDismiss: { store.dismissPendingChangeSet(messageID: message.id) }
                                    )
                                }
                            }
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
                .onChange(of: store.pendingChangeSets.count) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
            }

            if let lastError = store.lastError {
                errorBanner(lastError)
            }

            composer
        }
        .onChange(of: selectedPageID) { _, newValue in
            store.syncPendingChangeSetStatuses(selectedPageID: newValue)
        }
        .onAppear {
            store.syncPendingChangeSetStatuses(selectedPageID: selectedPageID)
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
