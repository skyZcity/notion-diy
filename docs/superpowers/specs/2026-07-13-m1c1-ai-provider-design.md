# M1C-1 AI Provider 与真实对话设计

## 1. 目标

打通 OpenAI 兼容 Chat Completions：API Key 存 Keychain，Base URL / 模型存用户偏好；独立「AI 设置」窗口配置；右侧 AI 对话真实流式回复并支持取消。本轮**不**修改页面块、不产出 ChangeSet、不涉及 Design JSON。

完整 M1「生成画板」愿景保留，但本轮只交付 **M1C-1**。块级 ChangeSet（M1C-2）与画板预览（M1D）属于后续。

## 2. 已确认决策

- 范围：M1C-1（真实流式聊天），不做块/设计变更。
- Provider：仅 OpenAI 兼容（官方或自定义 Base URL）。
- 凭据：API Key → Keychain；Base URL、Model → UserDefaults/AppStorage。
- 设置入口：独立「AI 设置」窗口（菜单打开）。
- 输出：流式 + 可取消；取消后保留已收到文本。
- 上下文：当前页标题 + 近期对话消息；不上传页面正文。
- 技术：Core `AIProvider` 协议 + App 层 `OpenAICompatibleProvider` / Keychain / Settings / `AIChatStore`。

## 3. 用户体验

### 3.1 AI 设置

- 菜单项打开独立窗口（如「NotionDIY → AI 设置…」）。
- 字段：Base URL、Model、API Key（安全输入框）。
- 保存：Key 写入 Keychain；其余写入偏好。提供「清除密钥」。
- 说明文案：密钥不进入项目包与日志。
- 默认：Base URL `https://api.openai.com/v1`；Model `gpt-4o-mini`（可改）。

### 3.2 对话面板

- 已配置 Key：发送后流式追加助手气泡；发送中显示「停止」，可取消。
- 未配置 / 缺 Key：不发起请求；提示并提供打开设置入口。
- 上下文提示：展示当前页标题（与现有 hint 一致）；实际请求仅带标题 + 对话轮次。
- 错误：401 / 网络 / 超时显示为横幅或助手错误气泡；保留用户草稿，可重试。
- 取消：停止流；保留已流式写入的助手文本（可标「已中断」或保持原样）。

### 3.3 不做的交互

- 不预览/应用块变更；不勾选上传正文；无多 Provider 切换 UI（仅一套 OpenAI 兼容配置）。

## 4. 数据模型与协议

```swift
public protocol AIProvider: Sendable {
    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error>
}

public struct AIChatMessage: Equatable, Sendable {
    public enum Role: Equatable, Sendable { case system, user, assistant }
    public var role: Role
    public var content: String
}

public enum AIStreamEvent: Equatable, Sendable {
    case delta(String)
    case finished
}

public struct AIProviderConfiguration: Equatable, Sendable {
    public var baseURL: URL
    public var model: String
}

public enum AIProviderError: Error, Equatable {
    case missingAPIKey
    case invalidConfiguration
    case httpStatus(Int, body: String?)
    case decoding
    case cancelled
    // transport 用包装或单独 non-Equatable 路径；ModelChecks 用上面可枚举 case
}
```

### 4.1 HTTP

- `POST {baseURL}/chat/completions`，JSON body 含 `model`、`messages`、`stream: true`。
- Header：`Authorization: Bearer <apiKey>`，`Content-Type: application/json`。
- 解析 SSE：`data:` 行；JSON 中 `choices[].delta.content`；`data: [DONE]` → `.finished`。
- 非法行跳过或记 decoding 错误（策略：单行坏 JSON 可跳过，连续失败再失败——本轮采用**坏 chunk 跳过，流正常结束仍 `.finished`**；整响应非 2xx 则 `httpStatus`）。

### 4.2 消息构建

- 可选短 system：本地笔记助手 +「当前页标题：…」（无页则省略标题句）。
- 追加近期 user/assistant 轮次（设合理上限，如最近 N 条或总字符上限）。
- 再追加当前 user 消息。

### 4.3 凭据存储

- Keychain：固定 service（应用标识）；account 如 `openai-compatible-api-key`。
- 偏好：`ai.baseURL`、`ai.model` 字符串。
- **禁止**写入 `.notdiy`、日志、崩溃附件。

### 4.4 Schema

- 无项目包 schema 变更。

## 5. 架构

| 单元 | 职责 |
|------|------|
| `AIProvider` / 消息类型 | Core 协议与纯数据 |
| `MockAIProvider` | ModelChecks 流式/错误 |
| `OpenAICompatibleSSEParser` | SSE 行 → `AIStreamEvent`（可放 Core 或 App，优先可测纯函数放 Core） |
| `OpenAICompatibleProvider` | URLSession 流式请求 |
| `KeychainAPIKeyStore` | 读写/删除 API Key |
| `AIProviderSettingsStore` | Base URL / Model 偏好 |
| `AISettingsView` + Window | 设置 UI |
| `AIChatStore` | 发送、流式更新、取消、错误态 |
| `AIChatPanel` | 绑定停止按钮与错误展示 |
| App 菜单 | 打开 AI 设置 |

数据流：用户发送 → 读设置+Key → `streamChat` → delta 更新气泡 → finished / 错误 / 取消。

## 6. 错误处理

- `missingAPIKey` / 空配置：UI 引导设置，不打网。
- `httpStatus(401, …)`：提示密钥或权限无效。
- `cancelled`：非致命；保留部分回复。
- `transport` / 超时：可重试文案。
- 任何错误路径不得把 Key 写入日志。

## 7. 验收

### 7.1 自动检查

- Mock：流式拼接完整文本；取消后状态正确；缺 Key 不调用 Provider。
- SSE fixture：多 delta + DONE；坏行跳过；非 SSE 错误路径。
- （可选）配置默认 URL/model 解析。

### 7.2 UI 验收

- 保存设置后对话可用；清除 Key 后拒绝发送并提示。
- 流式显示与停止。
- 错误可见、草稿保留。
- 桌面与窄窗；中英文 L10n。
- `swift build`、`swift run NotionDIYModelChecks`、`Scripts/check-app-launch.sh`。

## 8. 非目标

- 块级 / 设计级 ChangeSet 与预览应用
- Anthropic 或其他非 OpenAI 兼容协议
- 上传页面正文或整库上下文
- 云同步密钥、账号登录
- Design JSON / WKWebView（M1D）

## 9. 后续

- M1C-2：结构化块 ChangeSet（校验、预览、确认、撤销）
- M1D：Design JSON + 画板预览
- 可选：多 Provider 配置档、上下文勾选上传正文
