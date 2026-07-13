# M1C-1 AI Provider & Live Chat Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** OpenAI 兼容流式对话：Keychain 存 API Key，偏好存 Base URL/Model，独立 AI 设置窗口，右侧面板真实流式回复并可取消。

**Architecture:** Core 定义 `AIProvider` / 消息 / SSE 纯解析与 `MockAIProvider`；App 实现 Keychain、偏好、`OpenAICompatibleProvider`（URLSession）、`AISettings` 窗口与改造后的 `AIChatStore`。不改页面块、无 ChangeSet。

**Tech Stack:** Swift 6、URLSession 流式、Security Keychain、SwiftUI `Window`/`openWindow`、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-13-m1c1-ai-provider-design.md`

---

## Scope

- `AIProvider` + OpenAI 兼容 SSE 流式
- Keychain API Key；UserDefaults Base URL / Model
- 独立 AI 设置窗口 + 菜单
- `AIChatStore` 真实调用：流式、取消、缺 Key 引导、错误提示
- 上下文：页标题 + 近期对话（不上正文）

不做：ChangeSet、改块、Design JSON、Anthropic、密钥进项目包。

## File Map

- Create: `Sources/NotionDIYCore/Domain/AIProvider.swift` — 协议与类型
- Create: `Sources/NotionDIYCore/Domain/OpenAICompatibleSSEParser.swift` — SSE 行解析
- Create: `Sources/NotionDIYCore/Domain/MockAIProvider.swift` — 测试用
- Create: `Sources/NotionDIYCore/Domain/AIChatMessageBuilder.swift` — 组装 messages
- Create: `Tests/NotionDIYModelChecks/AIProviderChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`
- Create: `Sources/NotionDIY/Features/AI/KeychainAPIKeyStore.swift`
- Create: `Sources/NotionDIY/Features/AI/AIProviderSettingsStore.swift`
- Create: `Sources/NotionDIY/Features/AI/OpenAICompatibleProvider.swift`
- Create: `Sources/NotionDIY/Features/AI/AISettingsView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift` — Store 接入 Provider + 停止/错误
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift` — Window + 菜单
- Modify: `Sources/NotionDIY/Localization/L10n.swift`
- Modify: `README.md`

注：现有 UI 模型 `ChatMessage`（`PrototypeModels.swift`）保留给气泡；请求用 Core `AIChatMessage`，由 Store 映射。

---

### Task 1: Core 协议、SSE 解析、Mock、消息组装

**Files:**
- Create: `Sources/NotionDIYCore/Domain/AIProvider.swift`
- Create: `Sources/NotionDIYCore/Domain/OpenAICompatibleSSEParser.swift`
- Create: `Sources/NotionDIYCore/Domain/MockAIProvider.swift`
- Create: `Sources/NotionDIYCore/Domain/AIChatMessageBuilder.swift`
- Create: `Tests/NotionDIYModelChecks/AIProviderChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

- [ ] **Step 1: 写失败检查**

```swift
// Tests/NotionDIYModelChecks/AIProviderChecks.swift
import Foundation
import NotionDIYCore

func runAIProviderChecks() throws {
    checkSSEParserEmitsDeltasAndFinished()
    checkSSEParserSkipsBadChunks()
    checkMockProviderStreamsFullText()
    checkMessageBuilderIncludesPageTitleAndRecentTurns()
    checkMessageBuilderOmitsTitleWhenNil()
}

func checkSSEParserEmitsDeltasAndFinished() {
    let lines = [
        "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}",
        "data: {\"choices\":[{\"delta\":{\"content\":\"lo\"}}]}",
        "data: [DONE]"
    ]
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line))
    }
    precondition(events == [.delta("Hel"), .delta("lo"), .finished])
}

func checkSSEParserSkipsBadChunks() {
    let lines = [
        "data: {not-json",
        "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"}}]}",
        "data: [DONE]"
    ]
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line))
    }
    precondition(events == [.delta("OK"), .finished])
}

func checkMockProviderStreamsFullText() async throws {
    let mock = MockAIProvider(deltas: ["A", "B"], delayNanoseconds: 0)
    let config = AIProviderConfiguration(
        baseURL: URL(string: "https://example.com/v1")!,
        model: "mock"
    )
    var text = ""
    for try await event in mock.streamChat(
        messages: [AIChatMessage(role: .user, content: "hi")],
        configuration: config,
        apiKey: "test"
    ) {
        switch event {
        case .delta(let chunk): text += chunk
        case .finished: break
        }
    }
    precondition(text == "AB")
}

func checkMessageBuilderIncludesPageTitleAndRecentTurns() {
    let history: [AIChatMessage] = [
        AIChatMessage(role: .user, content: "u1"),
        AIChatMessage(role: .assistant, content: "a1"),
        AIChatMessage(role: .user, content: "u2"),
        AIChatMessage(role: .assistant, content: "a2")
    ]
    let built = AIChatMessageBuilder.build(
        pageTitle: "首页",
        history: history,
        userText: "现在呢",
        maxHistoryMessages: 2
    )
    precondition(built.first?.role == .system)
    precondition(built.first?.content.contains("首页") == true)
    // system + 最近 2 条 history + user
    precondition(built.count == 4)
    precondition(built[1].content == "u2")
    precondition(built[2].content == "a2")
    precondition(built[3].role == .user && built[3].content == "现在呢")
}

func checkMessageBuilderOmitsTitleWhenNil() {
    let built = AIChatMessageBuilder.build(
        pageTitle: nil,
        history: [],
        userText: "hi",
        maxHistoryMessages: 10
    )
    precondition(built.count == 2)
    precondition(built[0].role == .system)
    precondition(built[0].content.contains("首页") == false)
    precondition(built[1].content == "hi")
}
```

在 `main.swift` 加入：

```swift
try await runAIProviderChecks()
// 若 main 仍是同步 throws：把 Mock 检查改成用 semaphore / 或提供同步 runAIProviderChecks()
// 本仓库 main 为同步 — 用以下包装：
```

若 `main.swift` 是同步 `throws`，将 `checkMockProviderStreamsFullText` 改为：

```swift
func checkMockProviderStreamsFullText() {
    let mock = MockAIProvider(deltas: ["A", "B"], delayNanoseconds: 0)
    let config = AIProviderConfiguration(
        baseURL: URL(string: "https://example.com/v1")!,
        model: "mock"
    )
    let stream = mock.streamChat(
        messages: [AIChatMessage(role: .user, content: "hi")],
        configuration: config,
        apiKey: "test"
    )
    var text = ""
    let semaphore = DispatchSemaphore(value: 0)
    var failure: Error?
    Task {
        do {
            for try await event in stream {
                if case .delta(let chunk) = event { text += chunk }
            }
        } catch {
            failure = error
        }
        semaphore.signal()
    }
    semaphore.wait()
    precondition(failure == nil)
    precondition(text == "AB")
}
```

或更简单：在 ModelChecks 里只测同步的 Parser + Builder，Mock 用内部同步收集 helper：

```swift
extension MockAIProvider {
    func collectText(...) throws -> String // 内部用同步循环若 Mock 用同步回调
}
```

**推荐简化：** `MockAIProvider` 提供同步方法仅供测试：

```swift
public func collectAllDeltasSync(...) throws -> String
```

内部直接拼接 `deltas` 数组（不真异步），ModelChecks 调用它；异步 `streamChat` 仍供 App 使用。

- [ ] **Step 2: 运行确认失败**

```bash
swift run NotionDIYModelChecks
```

Expected: 编译失败（类型不存在）。

- [ ] **Step 3: 实现 Core 类型**

```swift
// Sources/NotionDIYCore/Domain/AIProvider.swift
import Foundation

public struct AIChatMessage: Equatable, Sendable {
    public enum Role: String, Equatable, Sendable {
        case system, user, assistant
    }
    public var role: Role
    public var content: String
    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case delta(String)
    case finished
}

public struct AIProviderConfiguration: Equatable, Sendable {
    public var baseURL: URL
    public var model: String
    public init(baseURL: URL, model: String) {
        self.baseURL = baseURL
        self.model = model
    }
}

public enum AIProviderError: Error, Equatable, Sendable {
    case missingAPIKey
    case invalidConfiguration
    case httpStatus(Int, body: String?)
    case decoding
    case cancelled
    case transport(String)
}

public protocol AIProvider: Sendable {
    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error>
}
```

```swift
// OpenAICompatibleSSEParser.swift
public enum OpenAICompatibleSSEParser {
    public static func events(fromLine line: String) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return [] }
        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return [.finished] }
        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first,
              let delta = first["delta"] as? [String: Any],
              let content = delta["content"] as? String,
              !content.isEmpty
        else { return [] }
        return [.delta(content)]
    }
}
```

```swift
// MockAIProvider.swift
public struct MockAIProvider: AIProvider {
    public var deltas: [String]
    public var delayNanoseconds: UInt64
    public var errorToThrow: AIProviderError?

    public init(deltas: [String], delayNanoseconds: UInt64 = 0, errorToThrow: AIProviderError? = nil) {
        self.deltas = deltas
        self.delayNanoseconds = delayNanoseconds
        self.errorToThrow = errorToThrow
    }

    public func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            if apiKey.isEmpty {
                continuation.finish(throwing: AIProviderError.missingAPIKey)
                return
            }
            if let errorToThrow {
                continuation.finish(throwing: errorToThrow)
                return
            }
            Task {
                for d in deltas {
                    if delayNanoseconds > 0 {
                        try? await Task.sleep(nanoseconds: delayNanoseconds)
                    }
                    continuation.yield(.delta(d))
                }
                continuation.yield(.finished)
                continuation.finish()
            }
        }
    }

    public func collectAllDeltasSync(apiKey: String = "test") throws -> String {
        if apiKey.isEmpty { throw AIProviderError.missingAPIKey }
        if let errorToThrow { throw errorToThrow }
        return deltas.joined()
    }
}
```

```swift
// AIChatMessageBuilder.swift
public enum AIChatMessageBuilder {
    public static let defaultSystemPrompt =
        "You are a helpful assistant embedded in a local-first notes app on macOS. Reply concisely."

    public static func build(
        pageTitle: String?,
        history: [AIChatMessage],
        userText: String,
        maxHistoryMessages: Int = 20
    ) -> [AIChatMessage] {
        var system = defaultSystemPrompt
        if let pageTitle, !pageTitle.isEmpty {
            system += " Current page title: \(pageTitle)."
        }
        let recent: [AIChatMessage]
        if history.count > maxHistoryMessages {
            recent = Array(history.suffix(maxHistoryMessages))
        } else {
            recent = history
        }
        return [AIChatMessage(role: .system, content: system)]
            + recent
            + [AIChatMessage(role: .user, content: userText)]
    }
}
```

调整 `checkMockProviderStreamsFullText` 使用 `collectAllDeltasSync()`。

- [ ] **Step 4: 验证**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: `Model checks passed`

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIYCore/Domain/AIProvider.swift \
  Sources/NotionDIYCore/Domain/OpenAICompatibleSSEParser.swift \
  Sources/NotionDIYCore/Domain/MockAIProvider.swift \
  Sources/NotionDIYCore/Domain/AIChatMessageBuilder.swift \
  Tests/NotionDIYModelChecks/AIProviderChecks.swift \
  Tests/NotionDIYModelChecks/main.swift
git commit -m "$(cat <<'EOF'
feat(core): add AIProvider protocol, SSE parser, and mock

EOF
)"
```

---

### Task 2: Keychain + 偏好设置存储

**Files:**
- Create: `Sources/NotionDIY/Features/AI/KeychainAPIKeyStore.swift`
- Create: `Sources/NotionDIY/Features/AI/AIProviderSettingsStore.swift`

- [ ] **Step 1: Keychain 封装**

```swift
import Foundation
import Security

struct KeychainAPIKeyStore: Sendable {
    static let service = "app.notiondiy.ai"
    static let account = "openai-compatible-api-key"

    func save(_ apiKey: String) throws {
        let data = Data(apiKey.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AIProviderError.transport("keychain save \(status)")
        }
    }

    func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty
        else { return nil }
        return key
    }

    func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
```

- [ ] **Step 2: 偏好 Store**

```swift
import Foundation
import NotionDIYCore

@MainActor
final class AIProviderSettingsStore: ObservableObject {
    static let shared = AIProviderSettingsStore()

    private let defaults: UserDefaults
    private let keychain = KeychainAPIKeyStore()

    private enum Keys {
        static let baseURL = "ai.baseURL"
        static let model = "ai.model"
    }

    @Published var baseURLString: String
    @Published var model: String

    var configuration: AIProviderConfiguration? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return AIProviderConfiguration(baseURL: url, model: model.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var hasAPIKey: Bool { keychain.load() != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.baseURLString = defaults.string(forKey: Keys.baseURL) ?? "https://api.openai.com/v1"
        self.model = defaults.string(forKey: Keys.model) ?? "gpt-4o-mini"
    }

    func savePreferences() {
        defaults.set(baseURLString, forKey: Keys.baseURL)
        defaults.set(model, forKey: Keys.model)
    }

    func saveAPIKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIProviderError.missingAPIKey }
        try keychain.save(trimmed)
        objectWillChange.send()
    }

    func clearAPIKey() {
        keychain.clear()
        objectWillChange.send()
    }

    func loadAPIKey() -> String? { keychain.load() }
}
```

- [ ] **Step 3: build**

```bash
swift build
```

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/AI/KeychainAPIKeyStore.swift \
  Sources/NotionDIY/Features/AI/AIProviderSettingsStore.swift
git commit -m "$(cat <<'EOF'
feat(ai): store API key in Keychain and model prefs in UserDefaults

EOF
)"
```

---

### Task 3: OpenAICompatibleProvider（URLSession 流式）

**Files:**
- Create: `Sources/NotionDIY/Features/AI/OpenAICompatibleProvider.swift`

- [ ] **Step 1: 实现 Provider**

```swift
import Foundation
import NotionDIYCore

struct OpenAICompatibleProvider: AIProvider {
    var session: URLSession = .shared
    var timeoutInterval: TimeInterval = 120

    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            guard !apiKey.isEmpty else {
                continuation.finish(throwing: AIProviderError.missingAPIKey)
                return
            }
            let url = configuration.baseURL.appendingPathComponent("chat/completions")
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = timeoutInterval
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            // 切勿 log request headers
            let body: [String: Any] = [
                "model": configuration.model,
                "stream": true,
                "messages": messages.map { ["role": $0.role.rawValue, "content": $0.content] }
            ]
            do {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
            } catch {
                continuation.finish(throwing: AIProviderError.decoding)
                return
            }

            let task = session.dataTask(with: request) // 不够流式 — 改用 bytes
            // 使用 URLSession.bytes(for:) in Task:
            let work = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                        var errBody = ""
                        for try await line in bytes.lines { errBody += line }
                        continuation.finish(
                            throwing: AIProviderError.httpStatus(http.statusCode, body: String(errBody.prefix(500)))
                        )
                        return
                    }
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        for event in OpenAICompatibleSSEParser.events(fromLine: line) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: AIProviderError.cancelled)
                } catch let error as AIProviderError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: AIProviderError.transport(error.localizedDescription))
                }
            }
            continuation.onTermination = { @Sendable _ in
                work.cancel()
            }
        }
    }
}
```

注意：`baseURL` 已含 `/v1` 时用 `appending(path: "chat/completions")`（iOS 16+/macOS 13+）避免错误拼接；若 `appendingPathComponent` 丢末尾问题，改为：

```swift
configuration.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    + "/chat/completions"
```

再 `URL(string:)`。

- [ ] **Step 2: build**

```bash
swift build
```

- [ ] **Step 3: Commit**

```bash
git add Sources/NotionDIY/Features/AI/OpenAICompatibleProvider.swift
git commit -m "$(cat <<'EOF'
feat(ai): stream OpenAI-compatible chat completions

EOF
)"
```

---

### Task 4: AI 设置窗口 + 菜单 + L10n

**Files:**
- Create: `Sources/NotionDIY/Features/AI/AISettingsView.swift`
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

- [ ] **Step 1: L10n 键（中英）**

- `menu.aiSettings` — AI 设置… / AI Settings…
- `ai.settings.title` — AI 设置 / AI Settings
- `ai.settings.baseURL` / `ai.settings.model` / `ai.settings.apiKey`
- `ai.settings.save` / `ai.settings.clearKey` / `ai.settings.keyHint`
- `ai.settings.saved` / `ai.stop` / `ai.error.missingKey` / `ai.error.unauthorized` / `ai.error.network` / `ai.openSettings`

- [ ] **Step 2: AISettingsView**

表单绑定 `AIProviderSettingsStore.shared`：Base URL、Model、SecureField API Key；保存偏好 +（若 Key 非空）写入 Keychain；清除密钥按钮；显示是否已有 Key（不回显完整 Key，可用「已保存」占位）。

- [ ] **Step 3: App 窗口**

```swift
// NotionDIYApp
Window("AI Settings", id: "ai-settings") {
    AISettingsView()
        .environmentObject(AIProviderSettingsStore.shared)
        .environmentObject(languageStore)
}
.defaultSize(width: 420, height: 360)

// commands:
@Environment(\.openWindow) private var openWindow

Button(L10n.tr("menu.aiSettings")) {
    openWindow(id: "ai-settings")
}
```

若 `openWindow` 在 commands 不可用，用 `NSApp` 通知 / `Notification.Name.openAISettings` 由 root view `onReceive` 调 `openWindow`。

- [ ] **Step 4: build + Commit**

```bash
swift build
git add Sources/NotionDIY/Features/AI/AISettingsView.swift \
  Sources/NotionDIY/App/NotionDIYApp.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "$(cat <<'EOF'
feat(ai): add AI settings window and menu command

EOF
)"
```

---

### Task 5: AIChatStore 真实流式 + Panel + README

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Modify: `README.md`

- [ ] **Step 1: 改造 AIChatStore**

```swift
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

        let history = messages.dropLast(2).compactMap { msg -> AIChatMessage? in
            // skip welcome? include previous user/assistant only
            switch msg.role {
            case .user: return AIChatMessage(role: .user, content: msg.body)
            case .assistant where !msg.body.isEmpty: return AIChatMessage(role: .assistant, content: msg.body)
            default: return nil
            }
        }
        // Better: map all except the empty streaming assistant just appended and exclude initial welcome if desired
        let payload = AIChatMessageBuilder.build(
            pageTitle: pageTitle,
            history: Array(history),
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
                // keep partial
            } catch let error as AIProviderError {
                if case .cancelled = error { /* keep partial */ }
                else {
                    lastError = Self.userFacingError(error)
                    if case .missingAPIKey = error { needsSettings = true }
                    if case .httpStatus(401, _) = error { needsSettings = true }
                }
            } catch {
                lastError = L10n.tr("ai.error.network")
            }
            isSending = false
            streamTask = nil
        }
    }

    private static func userFacingError(_ error: AIProviderError) -> String {
        switch error {
        case .missingAPIKey, .invalidConfiguration: return L10n.tr("ai.error.missingKey")
        case .httpStatus(401, _): return L10n.tr("ai.error.unauthorized")
        case .cancelled: return ""
        default: return L10n.tr("ai.error.network")
        }
    }
}
```

确保 `ChatMessage` 有可用 `id` 初始化器且 `body` 可写（若目前 `let body`，改为 `var body` 或替换整条消息）。

- [ ] **Step 2: Panel UI**

- `isSending` 时显示「停止」按钮 → `store.cancel()`
- 显示 `lastError`；若 `needsSettings` 显示按钮打开设置（Notification 或 callback）
- 去掉本地假回复与固定 sleep

- [ ] **Step 3: 打开设置桥接**

```swift
extension Notification.Name {
    static let openAISettings = Notification.Name("NotionDIY.openAISettings")
}
// Panel button: NotificationCenter.default.post(name: .openAISettings, object: nil)
// App root onReceive → openWindow(id: "ai-settings")
```

- [ ] **Step 4: README**

- 链接 M1C-1 spec/plan
- 说明：AI 设置、Keychain、OpenAI 兼容流式对话
- 明确不做 ChangeSet / 画板（后续）

- [ ] **Step 5: 最终验证**

```bash
swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh
```

- [ ] **Step 6: Commit**

```bash
git add Sources/NotionDIY/Features/Prototype/AIChatPanel.swift \
  Sources/NotionDIY/App/NotionDIYApp.swift \
  Sources/NotionDIY/Localization/L10n.swift \
  README.md
git commit -m "$(cat <<'EOF'
feat(ai): wire live streaming chat to OpenAI-compatible provider

EOF
)"
```

---

## Spec Coverage

| Spec | Task |
|------|------|
| AIProvider / 消息类型 | 1 |
| SSE 解析 + Mock | 1 |
| 消息构建（标题+历史） | 1 |
| Keychain + 偏好 | 2 |
| OpenAI HTTP 流式 | 3 |
| 设置窗口 + 菜单 | 4 |
| ChatStore 流式/取消/错误 | 5 |
| L10n + README + launch | 4–5 |
| 非目标 ChangeSet 等 | 不实现 |

## Self-Review Notes

- UI `ChatMessage` 与 Core `AIChatMessage` 分立，避免破坏现有气泡
- `ChatMessage.body` 必须可变以支持流式追加
- 永不 log API Key / Authorization
- `maxHistoryMessages` 默认 20；欢迎语是否进入 history：Builder 前由 Store 过滤空助手与欢迎文案（实现时跳过第一条 welcome 或 `role` 过滤）
- Keychain 在无 GUI 的 CI 可能失败——ModelChecks 不测真 Keychain；仅测 Core

---
