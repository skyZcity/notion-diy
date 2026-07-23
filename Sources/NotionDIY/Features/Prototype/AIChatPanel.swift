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
    @Published private(set) var pendingDesignChangeSets: [UUID: PendingDesignChangeSet] = [:]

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

    func syncPendingDesignChangeSetStatuses(selectedPageID: UUID?) {
        for (messageID, pending) in pendingDesignChangeSets {
            guard pending.status == .pending else { continue }
            if pending.changeSet.pageID != selectedPageID {
                pendingDesignChangeSets[messageID]?.status = .blockedPageMismatch
            }
        }
    }

    var activeDesignProposalForSelectedPage: DesignChangeSet? {
        guard let selectedPageID = workspace?.selectedPageID else { return nil }
        for message in messages.reversed() {
            guard let pending = pendingDesignChangeSets[message.id],
                  pending.status == .pending,
                  pending.changeSet.pageID == selectedPageID
            else { continue }
            return pending.changeSet
        }
        return nil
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

    func applyPendingDesignChangeSet(messageID: UUID) {
        guard var pending = pendingDesignChangeSets[messageID],
              pending.status == .pending,
              let workspace
        else {
            return
        }
        guard workspace.selectedPageID == pending.changeSet.pageID else {
            pending.status = .blockedPageMismatch
            pendingDesignChangeSets[messageID] = pending
            return
        }
        guard workspace.applyDesignChangeSet(pending.changeSet) else { return }
        pending.status = .applied
        pendingDesignChangeSets[messageID] = pending
    }

    func dismissPendingDesignChangeSet(messageID: UUID) {
        guard var pending = pendingDesignChangeSets[messageID] else { return }
        guard pending.status == .pending || pending.status == .blockedPageMismatch else { return }
        pending.status = .dismissed
        pendingDesignChangeSets[messageID] = pending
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
                    tools: [.proposeBlockChangeSet, .proposeDesignDocument]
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
        var blockSuccess = false
        var designSuccess = false
        var lastErrorMessage: String?
        var primaryMessageClaimed = false

        func allocateCardMessageID() -> UUID {
            if !primaryMessageClaimed {
                primaryMessageClaimed = true
                return assistantID
            }
            let messageID = UUID()
            messages.append(ChatMessage(id: messageID, role: .assistant, body: ""))
            return messageID
        }

        for call in calls {
            if call.name == AIToolDefinition.proposeBlockChangeSet.name {
                switch processBlockToolCall(call, pageContext: pageContext, allocateMessageID: allocateCardMessageID) {
                case .success:
                    blockSuccess = true
                case .failure(let message):
                    lastErrorMessage = message
                }
            } else if call.name == AIToolDefinition.proposeDesignDocument.name {
                switch processDesignToolCall(call, pageContext: pageContext, allocateMessageID: allocateCardMessageID) {
                case .success:
                    designSuccess = true
                case .failure(let message):
                    lastErrorMessage = message
                }
            }
        }

        guard blockSuccess || designSuccess else {
            setAssistantError(
                assistantID,
                lastErrorMessage ?? L10n.tr("ai.changeset.error.noTool")
            )
            return
        }

        for message in messages where message.role == .assistant {
            let hasBlock = pendingChangeSets[message.id] != nil
            let hasDesign = pendingDesignChangeSets[message.id] != nil
            guard hasBlock || hasDesign else { continue }
            guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { continue }

            let body: String
            if blockSuccess && designSuccess {
                body = message.id == assistantID
                    ? L10n.tr("ai.designChangeset.proposedBoth")
                    : ""
            } else if hasBlock {
                body = L10n.tr("ai.changeset.proposed")
            } else {
                body = L10n.tr("ai.designChangeset.proposed")
            }
            messages[idx].body = body
        }

        if let errorMessage = lastErrorMessage {
            messages.append(ChatMessage(id: UUID(), role: .assistant, body: errorMessage))
        }
    }

    private enum ToolCallProcessResult {
        case success
        case failure(String)
    }

    private func processBlockToolCall(
        _ call: AIToolCall,
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        allocateMessageID: () -> UUID
    ) -> ToolCallProcessResult {
        do {
            let changeSet = try BlockChangeSetDecoding.decode(fromArgumentsJSON: call.argumentsJSON)
            guard let document = workspace?.selectedPageDocument else {
                return .failure(L10n.tr("ai.changeset.error.noPage"))
            }
            switch ChangeSetValidator.validate(
                changeSet,
                selectedPageID: pageContext.pageID,
                document: document
            ) {
            case .success:
                let messageID = allocateMessageID()
                pendingChangeSets[messageID] = PendingChangeSet(
                    id: messageID,
                    changeSet: changeSet,
                    status: .pending
                )
                return .success
            case .failure(let error):
                return .failure(Self.blockValidationErrorMessage(error))
            }
        } catch {
            return .failure(L10n.tr("ai.changeset.error.decode"))
        }
    }

    private func processDesignToolCall(
        _ call: AIToolCall,
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        allocateMessageID: () -> UUID
    ) -> ToolCallProcessResult {
        do {
            let changeSet = try DesignChangeSetDecoding.decode(fromArgumentsJSON: call.argumentsJSON)
            switch DesignChangeSetValidator.validate(
                changeSet,
                selectedPageID: pageContext.pageID
            ) {
            case .success:
                let messageID = allocateMessageID()
                let wasEmpty = workspace?.designForSelectedPage() == nil
                pendingDesignChangeSets[messageID] = PendingDesignChangeSet(
                    id: messageID,
                    changeSet: changeSet,
                    status: .pending,
                    wasEmpty: wasEmpty
                )
                return .success
            case .failure(let error):
                return .failure(Self.designValidationErrorMessage(error))
            }
        } catch {
            return .failure(L10n.tr("ai.designChangeset.error.decode"))
        }
    }

    private func buildToolsPayload(
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        history: [AIChatMessage],
        userText: String
    ) -> [AIChatMessage] {
        let built = DesignContextBuilder.build(
            pageID: pageContext.pageID,
            title: pageContext.title,
            blocks: pageContext.blocks,
            design: workspace?.designForSelectedPage()
        )
        var system = AIChatMessageBuilder.defaultSystemPrompt
        system += " Current page title: \(pageContext.title)."
        system += " When the user asks to edit page blocks, call propose_block_changeset with a ChangeSet for pageID \(pageContext.pageID.uuidString)."
        system += " When the user asks to edit the design canvas, call propose_design_document with a full DesignDocument for the same pageID \(pageContext.pageID.uuidString)."
        system += " For general questions, reply with text only."
        system += "\n\nPage context:\n" + built.text
        if built.truncated {
            system += "\n\n(Additional context omitted — truncated.)"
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

    private static func blockValidationErrorMessage(_ error: ChangeSetValidationError) -> String {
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

    private static func designValidationErrorMessage(_ error: DesignChangeSetValidationError) -> String {
        switch error {
        case .pageMismatch:
            return L10n.tr("ai.designChangeset.error.pageMismatch")
        case .documentPageMismatch:
            return L10n.tr("ai.designChangeset.error.documentPageMismatch")
        case .invalidDocument(let documentError):
            switch documentError {
            case .unsupportedSchemaVersion(let version):
                return L10n.tr("ai.designChangeset.error.unsupportedSchema", version)
            case .rootMustBeFrame:
                return L10n.tr("ai.designChangeset.error.rootMustBeFrame")
            case .duplicateID:
                return L10n.tr("ai.designChangeset.error.duplicateID")
            case .duplicateTokenName(let name):
                return L10n.tr("ai.designChangeset.error.duplicateTokenName", name)
            case .emptyTokenName:
                return L10n.tr("ai.designChangeset.error.emptyTokenName")
            case .emptyTokenColor:
                return L10n.tr("ai.designChangeset.error.emptyTokenColor")
            case .duplicateComponentName(let name):
                return L10n.tr("ai.designChangeset.error.duplicateComponentName", name)
            case .emptyComponentName:
                return L10n.tr("ai.designChangeset.error.emptyComponentName")
            case .componentRootMustBeFrame:
                return L10n.tr("ai.designChangeset.error.componentRootMustBeFrame")
            case .instanceMissingComponentID:
                return L10n.tr("ai.designChangeset.error.instanceMissingComponentID")
            case .unknownComponent:
                return L10n.tr("ai.designChangeset.error.unknownComponent")
            case .componentCycle:
                return L10n.tr("ai.designChangeset.error.componentCycle")
            case .emptyVariantName:
                return L10n.tr("ai.designChangeset.error.emptyVariantName")
            case .duplicateVariantName(let name):
                return L10n.tr("ai.designChangeset.error.duplicateVariantName", name)
            case .variantRootMustBeFrame:
                return L10n.tr("ai.designChangeset.error.variantRootMustBeFrame")
            case .unknownVariant:
                return L10n.tr("ai.designChangeset.error.unknownVariant")
            case .duplicateNumberTokenName(let name):
                return L10n.tr("ai.designChangeset.error.duplicateNumberTokenName", name)
            case .emptyNumberTokenName:
                return L10n.tr("ai.designChangeset.error.emptyNumberTokenName")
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
                                if let pendingDesign = store.pendingDesignChangeSets[message.id] {
                                    DesignChangeSetCardView(
                                        pending: pendingDesign,
                                        selectedPageID: selectedPageID,
                                        onApply: { store.applyPendingDesignChangeSet(messageID: message.id) },
                                        onDismiss: { store.dismissPendingDesignChangeSet(messageID: message.id) }
                                    )
                                }
                            }
                            .id(message.id)
                        }
                    }
                    .padding(WorkspaceChrome.spacingM)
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
                .onChange(of: store.pendingDesignChangeSets.count) { _, _ in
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
            store.syncPendingDesignChangeSetStatuses(selectedPageID: newValue)
        }
        .onAppear {
            store.syncPendingChangeSetStatuses(selectedPageID: selectedPageID)
            store.syncPendingDesignChangeSetStatuses(selectedPageID: selectedPageID)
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
                    WorkspaceChrome.contentBackground,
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
        message.role == .user ? Color.accentColor : WorkspaceChrome.secondaryFill
    }
}
