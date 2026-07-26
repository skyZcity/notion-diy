# M1C-3 AI 对话打磨 — 设计

## 目标

提升 AI 聊天面板的可用性与可观测性：每条 assistant 回复可查看请求/响应日志；工具路径与普通对话均支持流式输出；输入框改为系统原生样式。

## 决策摘要

| 项 | 选择 |
|----|------|
| 日志内容 | **C**：摘要（时间、耗时、模型、token/错误）+ 原始请求体与 SSE 响应，可复制 |
| 流式范围 | **B**：工具路径也流式——先逐字输出说明文字，完整 tool JSON 到位后再显示 ChangeSet 卡片 |
| 日志展示 | **A**：assistant 气泡下方内联 DisclosureGroup，不离开聊天区 |
| 输入框 | **C**：系统原生 `TextEditor` 外观，移除自定义圆角填充背景 |
| 日志持久化 | 仅当前会话内存；不写项目包（与现有 `ChatMessage` 一致） |
| API Key | 日志不记录 `Authorization` 头；request body 不含密钥 |

## 数据模型

### `AIExchangeLog`（`NotionDIYCore`）

```swift
struct AIExchangeLog: Equatable, Sendable {
    enum Mode: String, Sendable { case streamChat, toolsStream }

    var startedAt: Date
    var finishedAt: Date?
    var model: String
    var mode: Mode
    var durationMs: Int? { /* finishedAt - startedAt */ }
    var tokenUsage: TokenUsage?   // prompt / completion / total
    var httpStatus: Int?
    var errorSummary: String?

    var requestBodyJSON: String     // POST body（已序列化）
    var rawSSEResponse: String      // 原始 SSE 行拼接（\n 分隔）
    var assembledResponseJSON: String?  // 工具路径最终拼装的 message（可选）
}

struct TokenUsage: Equatable, Sendable {
    var prompt: Int
    var completion: Int
    var total: Int
}
```

### 存储

- `AIChatStore` 维护 `exchangeLogs: [UUID: AIExchangeLog]`，key 为 **assistant 消息 ID**
- user 消息、欢迎语无日志条目
- 流式进行中：log 实时更新 `rawSSEResponse`；UI 摘要显示「生成中…」

## Provider 层

### 协议扩展

`streamChat` 增加可选 `tools` 参数；普通对话与工具对话共用流式入口：

```swift
func streamChat(
    messages: [AIChatMessage],
    configuration: AIProviderConfiguration,
    apiKey: String,
    tools: [AIToolDefinition]? = nil
) -> AsyncThrowingStream<AIStreamEvent, Error>
```

`AIStreamEvent` 扩展：

```swift
enum AIStreamEvent: Equatable, Sendable {
    case contentDelta(String)
    case toolCallDelta(ToolCallStreamDelta)
    case finished(StreamFinishInfo)
}
```

- `ToolCallStreamDelta`：`index`、`id?`、`name?`、`argumentsFragment?`
- `StreamFinishInfo`：`finishReason?`、`usage: TokenUsage?`

`completeWithTools` 保留以兼容 Mock/测试，但 `AIChatStore` 生产路径改为 `streamChat(..., tools:)`。

### SSE 解析（`OpenAICompatibleSSEParser`）

| SSE 字段 | 事件 |
|----------|------|
| `choices[0].delta.content` | `.contentDelta` |
| `choices[0].delta.tool_calls[]` | `.toolCallDelta` |
| 顶层 `usage` | 写入 `StreamFinishInfo` |
| `data: [DONE]` | `.finished` |

新增 `ToolCallStreamAccumulator`：按 `index` 累积 `function.arguments` 片段，流结束后产出 `[AIToolCall]`。

### 原始日志采集

`OpenAICompatibleProvider.streamChat`：

1. 序列化 request body → `requestBodyJSON`
2. 每行 SSE 追加到 `rawSSEResponse`
3. 结束或出错时回填 `httpStatus`、`errorSummary`、`tokenUsage`

日志对象由 `AIChatStore` 创建，通过 in-out 参数或回调传给 Provider，Provider 不依赖 UI Store。

## Store 流程

### `sendStreaming`（无页面上下文）

1. 追加 user 消息 + 空 assistant 占位
2. 创建 `AIExchangeLog(mode: .streamChat)`
3. `streamChat(messages, tools: nil)`
4. `.contentDelta` → 追加 `assistant.body`
5. `.finished` → 完成 log
6. 错误/取消 → 更新 `errorSummary`，保留已流式文字

### `sendWithTools`（已选页面）

1. 同上，但 `mode: .toolsStream`，`tools: [.proposeBlockChangeSet, .proposeDesignDocument]`
2. `.contentDelta` → 追加说明文字（用户可见流式）
3. `.toolCallDelta` → Accumulator 静默累积（不向气泡输出 JSON）
4. `.finished`：
   - 有完整 `tool_calls` → 调用现有 `handleToolCalls()` → ChangeSet 卡片显示在文字下方
   - 无 `tool_calls` → 保持纯文本回复
5. 完成 log

### 错误与取消

| 情况 | 行为 |
|------|------|
| 用户点「停止」 | 保留已流式文字；`errorSummary = "cancelled"` |
| HTTP 4xx/5xx | `lastError` + log 记 status 与响应体前 500 字符 |
| tool JSON 解码失败 | 现有错误文案；log 保留原始 SSE |

## UI

### 消息行

- `MessageBubble`：保持现有样式；流式时末尾显示闪烁光标 `▍`（`isSending` 且为最后一条 assistant）
- `AIExchangeLogView`：assistant 气泡下方
  - 折叠：`日志 · 14:32 · 1.2s · gpt-4o-mini · 1,240→86 tok`
  - 展开：元数据网格 + 「请求」「响应 (SSE)」等宽可滚动块 + 「复制」按钮
- ChangeSet / DesignChangeSet 卡片：在文字与日志下方，布局不变

### 输入区（composer）

- 移除 `WorkspaceChrome.contentBackground` 圆角背景
- `TextEditor` 使用系统默认背景与边框
- composer 顶部 `Divider()` 与消息区分隔
- placeholder、发送/停止按钮布局不变

### 本地化

新增 key（`L10n` 中英）：

- `ai.log.title` — 日志
- `ai.log.generating` — 生成中…
- `ai.log.request` / `ai.log.response` — 请求 / 响应 (SSE)
- `ai.log.copy` — 复制
- `ai.log.duration` — 耗时 %@
- `ai.log.tokens` — 输入 %d / 输出 %d
- `ai.log.error` — 错误 %@

## 文件归属

| 区域 | 路径 |
|------|------|
| 日志模型 | `Sources/NotionDIYCore/Domain/AIExchangeLog.swift` |
| SSE / 累积器 | `Sources/NotionDIYCore/Domain/OpenAICompatibleSSEParser.swift`（扩展）、`ToolCallStreamAccumulator.swift` |
| Provider | `Sources/NotionDIY/Features/AI/OpenAICompatibleProvider.swift` |
| Store | `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`（`AIChatStore`） |
| UI | `AIChatPanel.swift`（`AIExchangeLogView`、`LogTextBlock`） |
| 测试 | `Tests/NotionDIYModelChecks/AIProviderChecks.swift` |

## 范围与非目标

**范围内**

- 统一流式 Provider + 工具调用累积
- 每条 API 交互的 inline 日志
- 原生输入框样式
- ModelChecks：SSE 工具分片、Accumulator、日志 redaction

**非目标**

- 聊天记录或日志持久化到 `.notdiy`
- 日志导出到文件
- 工具路径二次非流式请求
- AI 设置面板改版
- `renderer.js` 变更

## 验收

1. 未选页面：对话流式输出，assistant 消息可展开日志，含 request JSON 与 SSE 原文
2. 已选页面：说明文字先流式出现，完成后 ChangeSet 卡片出现在下方；日志 mode 为 `toolsStream`
3. 流式进行中：摘要显示「生成中…」，结束后更新耗时与 token
4. HTTP 错误：摘要红色，展开可见错误响应体
5. 输入框：系统原生边框，无自定义玻璃/大圆角底
6. `swift build` 与 `swift run NotionDIYModelChecks` 通过

## 参考预览

交互原型：`.tmp/ai-chat-polish-preview.html`（静态 HTML，非产品代码）
