import AppKit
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
    @Published private(set) var pendingDesignHTMLChangeSets: [UUID: PendingDesignHTMLChangeSet] = [:]

    @Published private(set) var exchangeLogs: [UUID: AIExchangeLog] = [:]

    private let settings: AIProviderSettingsStore
    private let provider: any AIProvider
    private weak var workspace: ProjectWorkspaceStore?
    private var streamTask: Task<Void, Never>?
    private var lastUserDesignPrompt: String = ""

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
            guard pending.status == .pending || pending.status == .blockedPageMismatch else { continue }
            let cardPageID = pending.changeSet?.pageID ?? pending.requestedPageID
            if cardPageID == selectedPageID {
                if pending.status == .blockedPageMismatch {
                    pendingDesignChangeSets[messageID]?.status = .pending
                }
            } else if pending.status == .pending {
                pendingDesignChangeSets[messageID]?.status = .blockedPageMismatch
            }
        }
    }

    func syncPendingDesignHTMLChangeSetStatuses(selectedPageID: UUID?) {
        for (messageID, pending) in pendingDesignHTMLChangeSets {
            guard pending.status == .pending else { continue }
            if pending.changeSet.pageID != selectedPageID {
                pendingDesignHTMLChangeSets[messageID]?.status = .blockedPageMismatch
            }
        }
    }

    var activeDesignProposalForSelectedPage: DesignChangeSet? {
        guard let selectedPageID = workspace?.selectedPageID else { return nil }
        for message in messages.reversed() {
            guard let pending = pendingDesignChangeSets[message.id],
                  pending.status == .pending,
                  let changeSet = pending.changeSet,
                  changeSet.pageID == selectedPageID
            else { continue }
            return changeSet
        }
        return nil
    }

    var activeHTMLProposalForSelectedPage: DesignHTMLChangeSet? {
        guard let selectedPageID = workspace?.selectedPageID else { return nil }
        for message in messages.reversed() {
            guard let pending = pendingDesignHTMLChangeSets[message.id],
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
        beginSend(
            pageTitle: pageTitle,
            userText: trimmed,
            dualDesignCompare: false
        )
    }

    /// Asks the model for both `propose_design_document` and `propose_design_html` so the preview can compare them.
    func sendDualDesignCompare(pageTitle: String?) {
        guard !isSending else { return }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let userText: String
        if trimmed.isEmpty {
            if let title = workspace?.selectedPageTitle, !title.isEmpty {
                userText = L10n.tr("ai.dualDesign.defaultPromptWithTitle", title)
            } else {
                userText = L10n.tr("ai.dualDesign.defaultPrompt")
            }
        } else {
            userText = trimmed
        }
        beginSend(
            pageTitle: pageTitle,
            userText: userText,
            dualDesignCompare: true
        )
    }

    private func beginSend(
        pageTitle: String?,
        userText: String,
        dualDesignCompare: Bool
    ) {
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
            sendExchange(
                pageTitle: pageTitle,
                pageContext: pageContext,
                userText: userText,
                configuration: configuration,
                apiKey: apiKey,
                dualDesignCompare: dualDesignCompare
            )
        } else if dualDesignCompare {
            lastError = L10n.tr("ai.dualDesign.needPage")
        } else {
            sendExchange(
                pageTitle: pageTitle,
                pageContext: nil,
                userText: userText,
                configuration: configuration,
                apiKey: apiKey,
                dualDesignCompare: false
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
              let changeSet = pending.changeSet,
              let workspace
        else {
            return
        }
        guard workspace.selectedPageID == changeSet.pageID else {
            pending.status = .blockedPageMismatch
            pendingDesignChangeSets[messageID] = pending
            return
        }
        guard workspace.applyDesignChangeSet(changeSet) else { return }
        pending.status = .applied
        pendingDesignChangeSets[messageID] = pending
    }

    func dismissPendingDesignChangeSet(messageID: UUID) {
        guard var pending = pendingDesignChangeSets[messageID] else { return }
        guard pending.status == .pending || pending.status == .blockedPageMismatch else { return }
        pending.status = .dismissed
        pendingDesignChangeSets[messageID] = pending
    }

    func applyPendingDesignHTMLChangeSet(messageID: UUID) {
        guard var pending = pendingDesignHTMLChangeSets[messageID],
              pending.status == .pending,
              let workspace
        else {
            return
        }
        guard workspace.selectedPageID == pending.changeSet.pageID else {
            pending.status = .blockedPageMismatch
            pendingDesignHTMLChangeSets[messageID] = pending
            return
        }
        guard workspace.applyDesignHTMLChangeSet(pending.changeSet) else { return }
        pending.status = .applied
        pendingDesignHTMLChangeSets[messageID] = pending
    }

    func dismissPendingDesignHTMLChangeSet(messageID: UUID) {
        guard var pending = pendingDesignHTMLChangeSets[messageID] else { return }
        guard pending.status == .pending || pending.status == .blockedPageMismatch else { return }
        pending.status = .dismissed
        pendingDesignHTMLChangeSets[messageID] = pending
    }

    func retryRejectedDesign(messageID: UUID) {
        guard let pending = pendingDesignChangeSets[messageID],
              pending.status == .pending,
              pending.outcome.disposition == .rejected,
              !pending.originalPrompt.isEmpty,
              let workspace
        else { return }
        guard !isSending else { return }
        guard workspace.selectedPageID == pending.requestedPageID else { return }
        guard let pageContext = workspace.selectedPageContext() else { return }
        guard let apiKey = settings.loadAPIKey(), !apiKey.isEmpty else {
            needsSettings = true
            return
        }
        guard settings.configuration != nil else {
            needsSettings = true
            return
        }
        pendingDesignChangeSets[messageID]?.status = .dismissed
        beginSend(
            pageTitle: pageContext.title,
            userText: pending.originalPrompt,
            dualDesignCompare: false
        )
    }

    func requestHTMLForRejectedDesign(messageID: UUID) {
        guard let pending = pendingDesignChangeSets[messageID],
              pending.status == .pending,
              pending.outcome.disposition == .rejected,
              !pending.originalPrompt.isEmpty,
              let workspace
        else { return }
        guard !isSending else { return }
        guard workspace.selectedPageID == pending.requestedPageID else { return }
        guard let pageContext = workspace.selectedPageContext() else { return }
        guard settings.configuration != nil,
              settings.loadAPIKey()?.isEmpty == false
        else {
            needsSettings = true
            return
        }
        pendingDesignChangeSets[messageID]?.status = .dismissed
        requestHTMLDesignFallback(userText: pending.originalPrompt, pageContext: pageContext)
    }

    private func sendExchange(
        pageTitle: String?,
        pageContext: (pageID: UUID, title: String, blocks: [Block])?,
        userText: String,
        configuration: AIProviderConfiguration,
        apiKey: String,
        dualDesignCompare: Bool = false
    ) {
        isSending = true
        messages.append(ChatMessage(role: .user, body: userText))
        draft = ""
        lastUserDesignPrompt = userText
        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, body: ""))

        let history = providerHistory(excludingAssistantID: assistantID)
        let payload: [AIChatMessage]
        let mode: AIExchangeLog.Mode
        let tools: [AIToolDefinition]?

        if let pageContext {
            let requestMode = AIDesignRequestPolicy.mode(
                userText: userText,
                pageDesignKind: workspace?.selectedPageDesignKind() ?? .none,
                dualDesignCompare: dualDesignCompare
            )
            payload = buildToolsPayload(
                pageContext: pageContext,
                history: history,
                userText: userText,
                requestMode: requestMode
            )
            mode = .toolsStream
            tools = AIDesignRequestPolicy.tools(for: requestMode)
        } else {
            payload = AIChatMessageBuilder.build(
                pageTitle: pageTitle,
                history: history,
                userText: userText
            )
            mode = .streamChat
            tools = nil
        }

        let requestBodyJSON = Self.serializeRequestBody(
            messages: payload,
            configuration: configuration,
            tools: tools
        )
        let sessionLog = AIStreamSessionLog(requestBodyJSON: requestBodyJSON)
        exchangeLogs[assistantID] = AIExchangeLog(
            model: configuration.model,
            mode: mode,
            requestBodyJSON: requestBodyJSON
        )
        AIExchangeConsoleLog.logExchangeStarted(
            exchangeID: assistantID,
            model: configuration.model,
            mode: mode,
            requestBodyJSON: requestBodyJSON
        )

        streamTask = Task { @MainActor in
            var toolAccumulator = ToolCallStreamAccumulator()
            var finishInfo = StreamFinishInfo()

            do {
                for try await event in provider.streamChat(
                    messages: payload,
                    configuration: configuration,
                    apiKey: apiKey,
                    tools: tools,
                    sessionLog: sessionLog
                ) {
                    try Task.checkCancellation()
                    switch event {
                    case .contentDelta(let chunk):
                        if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                            messages[idx].body += chunk
                        }
                    case .toolCallDelta(let delta):
                        toolAccumulator.apply(delta)
                    case .finished(let info):
                        finishInfo = info
                    }
                }

                let toolCalls = toolAccumulator.buildToolCalls()
                if let pageContext, !toolCalls.isEmpty {
                    handleToolCalls(
                        toolCalls,
                        assistantID: assistantID,
                        pageContext: pageContext
                    )
                }

                finalizeExchangeLog(
                    assistantID: assistantID,
                    sessionLog: sessionLog,
                    finishInfo: finishInfo,
                    assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                )
            } catch is CancellationError {
                sessionLog.setErrorSummary("cancelled")
                finalizeExchangeLog(
                    assistantID: assistantID,
                    sessionLog: sessionLog,
                    finishInfo: finishInfo,
                    assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                )
            } catch let error as AIProviderError {
                if case .cancelled = error {
                    sessionLog.setErrorSummary("cancelled")
                    finalizeExchangeLog(
                        assistantID: assistantID,
                        sessionLog: sessionLog,
                        finishInfo: finishInfo,
                        assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                    )
                } else {
                    lastError = Self.userFacingError(error)
                    if case .missingAPIKey = error { needsSettings = true }
                    if case .invalidConfiguration = error { needsSettings = true }
                    if case .httpStatus(401, _) = error { needsSettings = true }
                    if case .httpStatus(let code, let body) = error {
                        sessionLog.setHTTPStatus(code)
                        if let body, !body.isEmpty {
                            sessionLog.appendRawText(body)
                        }
                        sessionLog.setErrorSummary("HTTP \(code)")
                    }
                    removeEmptyAssistantMessage(id: assistantID)
                    if messages.contains(where: { $0.id == assistantID }) {
                        finalizeExchangeLog(
                            assistantID: assistantID,
                            sessionLog: sessionLog,
                            finishInfo: finishInfo,
                            assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                        )
                    } else {
                        exchangeLogs.removeValue(forKey: assistantID)
                    }
                }
            } catch {
                lastError = L10n.tr("ai.error.network")
                sessionLog.setErrorSummary(error.localizedDescription)
                removeEmptyAssistantMessage(id: assistantID)
                if messages.contains(where: { $0.id == assistantID }) {
                    finalizeExchangeLog(
                        assistantID: assistantID,
                        sessionLog: sessionLog,
                        finishInfo: finishInfo,
                        assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                    )
                } else {
                    exchangeLogs.removeValue(forKey: assistantID)
                }
            }
            isSending = false
            streamTask = nil
        }
    }

    private func finalizeExchangeLog(
        assistantID: UUID,
        sessionLog: AIStreamSessionLog,
        finishInfo: StreamFinishInfo,
        assembledResponseJSON: String?
    ) {
        guard var log = exchangeLogs[assistantID] else { return }
        let snapshot = sessionLog.snapshot()
        log.finishedAt = .now
        log.rawSSEResponse = snapshot.rawSSEResponse
        log.httpStatus = snapshot.httpStatus
        log.errorSummary = snapshot.errorSummary
        log.tokenUsage = finishInfo.usage
        log.assembledResponseJSON = assembledResponseJSON
        exchangeLogs[assistantID] = log
        AIExchangeConsoleLog.logExchangeFinished(
            exchangeID: assistantID,
            log: log,
            assembledResponseJSON: assembledResponseJSON
        )
    }

    private static func serializeRequestBody(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        tools: [AIToolDefinition]?
    ) -> String {
        var body: [String: Any] = [
            "model": configuration.model,
            "stream": true,
            "messages": messages.map { ["role": $0.role.rawValue, "content": $0.content] }
        ]
        if let tools, !tools.isEmpty {
            body["tools"] = tools.map { tool in
                let parameters: Any
                if let schemaData = tool.parametersJSONSchema.data(using: .utf8),
                   let schemaObject = try? JSONSerialization.jsonObject(with: schemaData) {
                    parameters = schemaObject
                } else {
                    parameters = [String: Any]()
                }
                return [
                    "type": "function",
                    "function": [
                        "name": tool.name,
                        "description": tool.description,
                        "parameters": parameters
                    ] as [String: Any]
                ] as [String: Any]
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8)
        else { return "{}" }
        return json
    }

    private func handleToolCalls(
        _ calls: [AIToolCall],
        assistantID: UUID,
        pageContext: (pageID: UUID, title: String, blocks: [Block])
    ) {
        var blockSuccess = false
        var designSuccess = false
        var htmlSuccess = false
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
            } else if call.name == AIToolDefinition.proposeDesignHTML.name {
                switch processDesignHTMLToolCall(call, pageContext: pageContext, allocateMessageID: allocateCardMessageID) {
                case .success:
                    htmlSuccess = true
                case .failure(let message):
                    lastErrorMessage = message
                }
            }
        }

        guard blockSuccess || designSuccess || htmlSuccess else {
            setAssistantError(
                assistantID,
                lastErrorMessage ?? L10n.tr("ai.changeset.error.noTool")
            )
            return
        }

        for message in messages where message.role == .assistant {
            let hasBlock = pendingChangeSets[message.id] != nil
            let hasDesign = pendingDesignChangeSets[message.id] != nil
            let hasHTML = pendingDesignHTMLChangeSets[message.id] != nil
            guard hasBlock || hasDesign || hasHTML else { continue }
            guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { continue }

            let body: String
            if hasDesign && hasHTML && !hasBlock {
                body = L10n.tr("ai.dualDesign.proposed")
            } else if blockSuccess && (designSuccess || htmlSuccess) {
                body = message.id == assistantID
                    ? L10n.tr("ai.designChangeset.proposedBoth")
                    : ""
            } else if hasHTML && !hasBlock && !hasDesign {
                body = L10n.tr("ai.designHTML.proposed")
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

    private func requestHTMLDesignFallback(
        userText: String,
        pageContext: (pageID: UUID, title: String, blocks: [Block])
    ) {
        guard let configuration = settings.configuration,
              let apiKey = settings.loadAPIKey(),
              !apiKey.isEmpty
        else {
            needsSettings = true
            return
        }

        isSending = true
        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, body: ""))

        let system = """
        The previous propose_design_document JSON failed to parse. \
        Call propose_design_html only with pageID \(pageContext.pageID.uuidString), \
        a short name, and a complete standalone HTML/CSS mockup for the user's request. \
        Do not call propose_design_document.
        """
        let payload: [AIChatMessage] = [
            AIChatMessage(role: .system, content: system),
            AIChatMessage(role: .user, content: userText)
        ]
        let tools = AIDesignRequestPolicy.tools(for: .rejectedHTMLFallback)
        let requestBodyJSON = Self.serializeRequestBody(
            messages: payload,
            configuration: configuration,
            tools: tools
        )
        let sessionLog = AIStreamSessionLog(requestBodyJSON: requestBodyJSON)
        exchangeLogs[assistantID] = AIExchangeLog(
            model: configuration.model,
            mode: .toolsStream,
            requestBodyJSON: requestBodyJSON
        )
        AIExchangeConsoleLog.logExchangeStarted(
            exchangeID: assistantID,
            model: configuration.model,
            mode: .toolsStream,
            requestBodyJSON: requestBodyJSON
        )

        streamTask = Task { @MainActor in
            var toolAccumulator = ToolCallStreamAccumulator()
            var finishInfo = StreamFinishInfo()
            do {
                for try await event in provider.streamChat(
                    messages: payload,
                    configuration: configuration,
                    apiKey: apiKey,
                    tools: tools,
                    sessionLog: sessionLog
                ) {
                    try Task.checkCancellation()
                    switch event {
                    case .contentDelta(let chunk):
                        if let idx = messages.firstIndex(where: { $0.id == assistantID }) {
                            messages[idx].body += chunk
                        }
                    case .toolCallDelta(let delta):
                        toolAccumulator.apply(delta)
                    case .finished(let info):
                        finishInfo = info
                    }
                }

                let toolCalls = toolAccumulator.buildToolCalls()
                if !toolCalls.isEmpty {
                    handleToolCalls(
                        toolCalls,
                        assistantID: assistantID,
                        pageContext: pageContext
                    )
                } else {
                    setAssistantError(assistantID, L10n.tr("ai.changeset.error.noTool"))
                }
                finalizeExchangeLog(
                    assistantID: assistantID,
                    sessionLog: sessionLog,
                    finishInfo: finishInfo,
                    assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                )
            } catch {
                if !Task.isCancelled {
                    setAssistantError(assistantID, error.localizedDescription)
                }
                finalizeExchangeLog(
                    assistantID: assistantID,
                    sessionLog: sessionLog,
                    finishInfo: finishInfo,
                    assembledResponseJSON: toolAccumulator.assembledResponseJSON()
                )
            }
            isSending = false
            streamTask = nil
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
        let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: call.argumentsJSON)

        if outcome.disposition == .rejected {
            let messageID = allocateMessageID()
            let wasEmpty = workspace?.designForSelectedPage() == nil
            pendingDesignChangeSets[messageID] = PendingDesignChangeSet(
                id: messageID,
                outcome: outcome,
                status: .pending,
                wasEmpty: wasEmpty,
                originalPrompt: lastUserDesignPrompt,
                requestedPageID: pageContext.pageID
            )
            return .success
        }

        guard let changeSet = outcome.changeSet else {
            let summary = outcome.diagnostics
                .map { "\($0.path): \($0.message)" }
                .joined(separator: " ")
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: AIToolDefinition.proposeDesignDocument.name,
                detail: summary
            )
            return .failure(L10n.tr("ai.designChangeset.error.decode"))
        }

        switch DesignChangeSetValidator.validate(
            changeSet,
            selectedPageID: pageContext.pageID
        ) {
        case .success:
            let messageID = allocateMessageID()
            let wasEmpty = workspace?.designForSelectedPage() == nil
            pendingDesignChangeSets[messageID] = PendingDesignChangeSet(
                id: messageID,
                outcome: outcome,
                status: .pending,
                wasEmpty: wasEmpty,
                originalPrompt: lastUserDesignPrompt,
                requestedPageID: pageContext.pageID
            )
            return .success
        case .failure(let error):
            let message = Self.designValidationErrorMessage(error)
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: AIToolDefinition.proposeDesignDocument.name,
                detail: message
            )
            return .failure(message)
        }
    }

    private func processDesignHTMLToolCall(
        _ call: AIToolCall,
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        allocateMessageID: () -> UUID
    ) -> ToolCallProcessResult {
        do {
            let changeSet = try DesignHTMLChangeSetDecoding.decode(fromArgumentsJSON: call.argumentsJSON)
            guard changeSet.pageID == pageContext.pageID else {
                return .failure(L10n.tr("ai.designChangeset.error.pageMismatch"))
            }
            let messageID = allocateMessageID()
            pendingDesignHTMLChangeSets[messageID] = PendingDesignHTMLChangeSet(
                id: messageID,
                changeSet: changeSet,
                status: .pending
            )
            return .success
        } catch let error as DesignChangeSetDecodeError {
            let detail = error.localizedDescription
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: AIToolDefinition.proposeDesignHTML.name,
                detail: detail
            )
            return .failure(L10n.tr("ai.designHTML.error.decodeDetail", detail))
        } catch {
            AIExchangeConsoleLog.logToolDecodeFailure(
                toolName: AIToolDefinition.proposeDesignHTML.name,
                detail: error.localizedDescription
            )
            return .failure(L10n.tr("ai.designHTML.error.decode"))
        }
    }

    private static func structuredDesignIRGuidance(pageID: String) -> String {
        " Call propose_design_document with editable Design IR v1 for pageID \(pageID)." +
        " node.kind must be frame, text, rect, or instance; approximate arcs/circles/pies as rect with cornerRadius." +
        " Every node needs kind; any node with visible copy must use kind text with a text string and typography.* (fontSize, fontWeight, textAlign, fontFamily)." +
        " Use kind instance only with instance.component matching a components[].key; optional instance.variant matches a variant key from that component's variants[].key; otherwise use frame or rect." +
        " Use readable unique keys, flat nodes. Do not generate UUIDs or schemaVersion."
    }

    private func buildToolsPayload(
        pageContext: (pageID: UUID, title: String, blocks: [Block]),
        history: [AIChatMessage],
        userText: String,
        requestMode: AIDesignRequestMode
    ) -> [AIChatMessage] {
        let built = DesignContextBuilder.build(
            pageID: pageContext.pageID,
            title: pageContext.title,
            blocks: pageContext.blocks,
            design: workspace?.designForSelectedPage()
        )
        let pageIDString = pageContext.pageID.uuidString
        var system = AIChatMessageBuilder.defaultSystemPrompt
        system += " Current page title: \(pageContext.title)."
        switch requestMode {
        case .dualComparison:
            system += " The user wants a side-by-side JSON vs HTML design comparison."
            system += " You MUST call BOTH tools in this turn:"
            system += " 1)\(Self.structuredDesignIRGuidance(pageID: pageIDString));"
            system += " 2) propose_design_html with standalone HTML/CSS for pageID \(pageIDString) and the same visual intent."
            system += " Keep layout, copy, and colors aligned so the previews can be compared."
            system += " Do not call propose_block_changeset."
            system += " Do not reply with text only — emit both tool calls."
        case .standard:
            system += " When the user asks to edit page blocks, call propose_block_changeset with a ChangeSet for pageID \(pageIDString)."
            system += " When the user asks to edit the design canvas,\(Self.structuredDesignIRGuidance(pageID: pageIDString))"
            system += " Prefer propose_design_document so the design stays editable in the inspector."
            system += " Do not generate HTML unless the user explicitly requests an HTML preview."
            system += " For general questions, reply with text only."
        case .explicitHTML:
            system += " When the user asks to edit page blocks, call propose_block_changeset with a ChangeSet for pageID \(pageIDString)."
            system += " The user explicitly requested an HTML preview."
            system += " For design work, you MUST call propose_design_html with standalone HTML/CSS for pageID \(pageIDString)."
            system += " Do not call propose_design_document."
            system += " For general questions, reply with text only."
        case .existingHTML:
            system += " When the user asks to edit page blocks, call propose_block_changeset with a ChangeSet for pageID \(pageIDString)."
            system += " The current page already uses an HTML design. Prefer propose_design_html with standalone HTML/CSS for pageID \(pageIDString)."
            system += " Only if the user explicitly asks to convert back to structured JSON:\(Self.structuredDesignIRGuidance(pageID: pageIDString))"
            system += " For general questions, reply with text only."
        case .rejectedHTMLFallback:
            system += " The previous structured design was rejected."
            system += " You MUST call propose_design_html with standalone HTML/CSS for pageID \(pageIDString)."
            system += " Do not call propose_design_document or propose_block_changeset."
        }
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

@MainActor
final class AIChatScrollState: ObservableObject {
    @Published var contentOffset: CGPoint = .zero
}

struct AIChatPanel: View {
    @ObservedObject var store: AIChatStore
    var pageTitle: String?
    var selectedPageID: UUID?
    @ObservedObject var scrollState: AIChatScrollState

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.messages) { message in
                            VStack(alignment: .leading, spacing: 8) {
                                let isStreaming = store.isSending
                                    && message.id == store.messages.last(where: { $0.role == .assistant })?.id
                                if !message.body.isEmpty || (message.role == .assistant && isStreaming) {
                                    MessageBubble(
                                        message: message,
                                        showsStreamingCursor: isStreaming && message.role == .assistant
                                    )
                                }
                                if let log = store.exchangeLogs[message.id] {
                                    AIExchangeLogView(log: log)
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
                                        onDismiss: { store.dismissPendingDesignChangeSet(messageID: message.id) },
                                        onRetry: pendingDesign.outcome.disposition == .rejected
                                            ? { store.retryRejectedDesign(messageID: message.id) }
                                            : nil,
                                        onUseHTML: pendingDesign.outcome.disposition == .rejected
                                            ? { store.requestHTMLForRejectedDesign(messageID: message.id) }
                                            : nil
                                    )
                                }
                                if let pendingHTML = store.pendingDesignHTMLChangeSets[message.id] {
                                    DesignHTMLChangeSetCardView(
                                        pending: pendingHTML,
                                        selectedPageID: selectedPageID,
                                        onApply: { store.applyPendingDesignHTMLChangeSet(messageID: message.id) },
                                        onDismiss: { store.dismissPendingDesignHTMLChangeSet(messageID: message.id) }
                                    )
                                }
                            }
                            .id(message.id)
                        }
                    }
                    .padding(WorkspaceChrome.spacingM)

                    AIChatScrollOffsetTracker(state: scrollState)
                        .frame(width: 0, height: 0)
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
                .onChange(of: store.pendingDesignHTMLChangeSets.count) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
            }

            if let lastError = store.lastError {
                errorBanner(lastError)
            }

            Divider()

            AIComposerBar(store: store, pageTitle: pageTitle)
        }
        .onChange(of: selectedPageID) { _, newValue in
            store.syncPendingChangeSetStatuses(selectedPageID: newValue)
            store.syncPendingDesignChangeSetStatuses(selectedPageID: newValue)
            store.syncPendingDesignHTMLChangeSetStatuses(selectedPageID: newValue)
        }
        .onAppear {
            store.syncPendingChangeSetStatuses(selectedPageID: selectedPageID)
            store.syncPendingDesignChangeSetStatuses(selectedPageID: selectedPageID)
            store.syncPendingDesignHTMLChangeSetStatuses(selectedPageID: selectedPageID)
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
        PaneHeader(
            title: L10n.tr("ai.title"),
            subtitle: contextHint
        ) {
            EmptyView()
        }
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
            StatusBanner(message: message, tone: .destructive)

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
    }
}

private struct AIComposerBar: View {
    @ObservedObject var store: AIChatStore
    var pageTitle: String?
    @FocusState private var isFocused: Bool

    private var trimmedDraft: String {
        store.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        !trimmedDraft.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ComposerSurface(isFocused: isFocused) {
                HStack(alignment: .bottom, spacing: 10) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $store.draft)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .focused($isFocused)
                            .frame(minHeight: 44, maxHeight: 132)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 6)

                        if trimmedDraft.isEmpty {
                            Text(L10n.tr("ai.placeholder"))
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 12)
                                .allowsHitTesting(false)
                        }
                    }

                    if store.isSending {
                        stopButton
                    } else {
                        HStack(spacing: 8) {
                            dualDesignButton
                            sendButton
                        }
                    }
                }
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)

            Text(L10n.tr("ai.composer.hint"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.leading, 4)
        }
        .padding(.horizontal, WorkspaceChrome.spacingM)
        .padding(.vertical, WorkspaceChrome.spacingS)
        .background(WorkspaceChrome.sidebarBackground)
    }

    private var sendButton: some View {
        Button {
            store.send(pageTitle: pageTitle)
        } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(canSend ? Color.white : Color.secondary.opacity(0.8))
                .frame(width: 30, height: 30)
                .background {
                    Circle()
                        .fill(canSend ? Color.accentColor : WorkspaceChrome.secondaryFill)
                }
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .keyboardShortcut(.return, modifiers: [.command])
        .help(L10n.tr("ai.composer.hint"))
        .accessibilityLabel(L10n.tr("ai.generate"))
    }

    private var dualDesignButton: some View {
        Button {
            store.sendDualDesignCompare(pageTitle: pageTitle)
        } label: {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background {
                    Circle()
                        .fill(WorkspaceChrome.secondaryFill)
                }
        }
        .buttonStyle(.plain)
        .help(L10n.tr("ai.dualDesign.help"))
        .accessibilityLabel(L10n.tr("ai.dualDesign.button"))
    }

    private var stopButton: some View {
        Button {
            store.cancel()
        } label: {
            Image(systemName: "stop.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background {
                    Circle()
                        .fill(Color.red.opacity(0.88))
                }
        }
        .buttonStyle(.plain)
        .help(L10n.tr("ai.stop"))
        .accessibilityLabel(L10n.tr("ai.stop"))
    }
}

private struct MessageBubble: View {
    var message: ChatMessage
    var showsStreamingCursor: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message.body)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if showsStreamingCursor {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text("▍")
                        .foregroundStyle(Color.accentColor)
                        .opacity(cursorOpacity(at: context.date))
                }
            }
        }
        .font(.callout)
        .foregroundStyle(message.role == .user ? .white : .primary)
        .padding(12)
        .frame(maxWidth: 260, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
        .textSelection(.enabled)
    }

    private func cursorOpacity(at date: Date) -> Double {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.0)
        return phase < 0.5 ? 1 : 0.2
    }

    private var background: Color {
        message.role == .user ? Color.accentColor : WorkspaceChrome.secondaryFill
    }
}

private struct AIExchangeLogView: View {
    let log: AIExchangeLog

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                metaGrid

                LogTextBlock(
                    title: L10n.tr("ai.log.request"),
                    text: log.requestBodyJSON
                )

                LogTextBlock(
                    title: L10n.tr("ai.log.response"),
                    text: responseText
                )
            }
            .padding(.top, 6)
        } label: {
            Text(summaryLine)
                .font(.caption)
                .foregroundStyle(summaryColor)
        }
    }

    private var summaryColor: Color {
        if log.errorSummary != nil, log.httpStatus != nil || log.errorSummary == "cancelled" {
            return log.httpStatus != nil ? .red : .secondary
        }
        return .secondary
    }

    private var summaryLine: String {
        var parts: [String] = [L10n.tr("ai.log.title")]
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        parts.append(formatter.string(from: log.startedAt))

        if log.isInProgress {
            parts.append(L10n.tr("ai.log.generating"))
            let liveMs = Int(Date().timeIntervalSince(log.startedAt) * 1000)
            parts.append(formatDuration(liveMs))
        } else if let ms = log.durationMs {
            parts.append(formatDuration(ms))
        }

        parts.append(log.model)

        if let usage = log.tokenUsage {
            parts.append(
                L10n.tr(
                    "ai.log.tokens",
                    usage.prompt,
                    usage.completion
                )
            )
        } else if let error = log.errorSummary {
            parts.append(error)
        }

        return parts.joined(separator: " · ")
    }

    private var metaGrid: some View {
        VStack(alignment: .leading, spacing: 4) {
            metaRow(L10n.tr("ai.log.time"), formattedTimestamp)
            if let ms = log.durationMs {
                metaRow(L10n.tr("ai.log.durationLabel"), formatDuration(ms))
            } else if log.isInProgress {
                let liveMs = Int(Date().timeIntervalSince(log.startedAt) * 1000)
                metaRow(L10n.tr("ai.log.durationLabel"), formatDuration(liveMs))
            }
            metaRow(L10n.tr("ai.log.modelLabel"), log.model)
            if let usage = log.tokenUsage {
                metaRow(
                    L10n.tr("ai.log.tokenLabel"),
                    L10n.tr("ai.log.tokens", usage.prompt, usage.completion)
                )
            }
            if let error = log.errorSummary {
                HStack(alignment: .top, spacing: 8) {
                    Text(L10n.tr("ai.log.errorLabel"))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .leading)
                    Text(error)
                        .foregroundStyle(.red)
                }
            }
        }
        .font(.caption)
    }

    private func metaRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
            Text(value)
        }
    }

    private var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter.string(from: log.startedAt)
    }

    private var responseText: String {
        if log.isInProgress, log.rawSSEResponse.isEmpty, log.assembledResponseJSON == nil {
            return L10n.tr("ai.log.streaming")
        }
        if !log.rawSSEResponse.isEmpty {
            return log.rawSSEResponse
        }
        return log.assembledResponseJSON ?? ""
    }

    private func formatDuration(_ ms: Int) -> String {
        if ms < 1000 {
            return "\(ms)ms"
        }
        return String(format: "%.1fs", Double(ms) / 1000)
    }
}

private struct LogTextBlock: View {
    private static let displayCharacterLimit = 24_000

    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                Spacer()
                Button(L10n.tr("ai.log.copy")) {
                    copyToPasteboard(text)
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }

            WorkspaceScrollView(.vertical) {
                Text(displayText)
                    .font(.system(.caption2, design: .monospaced))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(WorkspaceChrome.secondaryFill.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(WorkspaceChrome.separator.opacity(0.5), lineWidth: 1)
            }
        }
    }

    private var displayText: String {
        if text.isEmpty { return "—" }
        guard text.count > Self.displayCharacterLimit else { return text }
        let omitted = text.count - Self.displayCharacterLimit
        return String(text.prefix(Self.displayCharacterLimit))
            + "\n\n…"
            + L10n.tr("ai.log.truncated", omitted)
    }

    private func copyToPasteboard(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

private struct AIChatScrollOffsetTracker: NSViewRepresentable {
    @ObservedObject var state: AIChatScrollState

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state)
    }

    func makeNSView(context: Context) -> NSView {
        let marker = NSView(frame: .zero)
        context.coordinator.scheduleAttachment(from: marker)
        return marker
    }

    func updateNSView(_ marker: NSView, context: Context) {
        context.coordinator.update(state: state)
        context.coordinator.scheduleAttachment(from: marker)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator {
        private var state: AIChatScrollState
        private weak var scrollView: NSScrollView?
        private var boundsObserver: NSObjectProtocol?
        private var attachmentGeneration = 0
        private var isActive = false

        init(state: AIChatScrollState) {
            self.state = state
        }

        func update(state: AIChatScrollState) {
            self.state = state
        }

        func scheduleAttachment(from marker: NSView) {
            attachmentGeneration &+= 1
            let generation = attachmentGeneration
            isActive = true
            DispatchQueue.main.async { [weak self, weak marker] in
                guard let self,
                      self.isActive,
                      self.attachmentGeneration == generation,
                      let marker
                else {
                    return
                }
                self.attach(from: marker)
            }
        }

        func detach() {
            attachmentGeneration &+= 1
            isActive = false
            removeBoundsObserver()
        }

        private func removeBoundsObserver() {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            boundsObserver = nil
            scrollView = nil
        }

        private func attach(from marker: NSView) {
            var ancestor: NSView? = marker
            while let current = ancestor {
                if let scrollView = current as? NSScrollView {
                    attach(to: scrollView)
                    return
                }
                ancestor = current.superview
            }
        }

        private func attach(to nextScrollView: NSScrollView) {
            guard scrollView !== nextScrollView else {
                restoreOffset()
                return
            }

            removeBoundsObserver()
            scrollView = nextScrollView
            nextScrollView.contentView.postsBoundsChangedNotifications = true
            restoreOffset()
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: nextScrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.captureOffset()
                }
            }
        }

        private func captureOffset() {
            guard let scrollView else { return }
            let offset = scrollView.contentView.bounds.origin
            guard state.contentOffset != offset else { return }
            state.contentOffset = offset
        }

        private func restoreOffset() {
            guard let scrollView, scrollView.contentView.bounds.origin != state.contentOffset else {
                return
            }
            scrollView.contentView.scroll(to: state.contentOffset)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }
}
