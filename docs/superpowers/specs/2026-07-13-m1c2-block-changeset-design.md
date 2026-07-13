# M1C-2 块级 ChangeSet 设计

## 1. 目标

在 M1C-1 真实对话之上，让 AI 通过 OpenAI **function calling** 提出针对**当前页**的块级 `BlockChangeSet`；客户端校验后在对话中展示「变更卡片」，用户确认后经现有 `BlockCommands` 应用（可撤销），忽略则不改文档。

完整 Design/画板愿景保留，但本轮只交付 **M1C-2**。删除/移动/类型转换与 M1D 画板属于后续。

## 2. 已确认决策

- 范围：块级 ChangeSet；操作限于 **插入段落/标题** 与 **更新块 plain**。
- 预览：对话内变更卡片；**应用** / **忽略**。
- Provider：OpenAI 兼容 **tools**（`propose_block_changeset`）。
- 上下文：当前页标题 + 块摘要（id、类型、plain），有总长度上限；不上传其他页。
- 应用：预检全部通过后再执行；走 `BlockCommands`（可 undo）。
- 技术：Core 模型 + Validator + Applier；App 扩展 Provider tools 与 Chat 卡片 UI。
- `insert` 的 `afterBlockID == nil` → 追加到页末（根级）。

## 3. 用户体验

### 3.1 发送与上下文

- 已配置 Key 且已选中页：请求可带 tools；上下文含页标题与块摘要（超限截断并在 system/上下文中注明）。
- 未选页：提示先选页，不发起变更类请求（或仅允许纯聊天——本轮：**未选页时不附带块摘要、且不注册变更 tool**，仅普通聊天）。
- 缺 Key：沿用 M1C-1 引导设置。

### 3.2 变更卡片

- Tool 成功且校验通过：消息流出现卡片，列出每条操作摘要（如「插入段落：…」「更新块：旧→新」截断预览）。
- 按钮：**应用**、**忽略**。
- 应用成功：卡片状态「已应用」；编辑器可见变更；⌘Z 可撤销（若栈支持）。
- 忽略：状态「已忽略」，不写文档。
- 校验失败 / JSON 非法：助手错误说明，无应用按钮。
- 用户切换选中页或关闭项目：未应用卡片 **禁用应用** 并提示页已切换（不静默写错页）。

### 3.3 与普通回复

- 模型可不调用 tool，仅返回文本（保留 M1C-1 行为）。
- 本轮 tool 路径可采用「完成一轮 tool 调用」的请求模式（若与纯文本流式并存有复杂度，允许变更请求走非流式 tools 完成，文本仍可流式——实现计划中二选一写死：**变更会话使用 tools 非流式 completion；普通聊天保持流式**）。

## 4. 数据模型

```swift
public struct BlockChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var operations: [BlockChangeOperation]
}

public enum BlockChangeOperation: Equatable, Sendable, Codable {
    case insertParagraph(afterBlockID: UUID?, plain: String)
    case insertHeading(level: Int, afterBlockID: UUID?, plain: String) // 1...3
    case updateBlockPlain(blockID: UUID, plain: String)
}

public enum ChangeSetValidationError: Error, Equatable, Sendable {
    case emptyOperations
    case pageMismatch
    case unknownBlockID(UUID)
    case unsupportedHeadingLevel(Int)
    case emptyPlain
}
```

### 4.1 校验

- `operations` 非空。
- `pageID ==` 当前选中页。
- 所有引用的 block id 存在于该页文档（深度优先集合）。
- heading `level ∈ {1,2,3}`。
- 所有 plain 去空白后非空。

### 4.2 应用

- 预检通过后，按顺序：
  - `insertParagraph` / `insertHeading` → `BlockCommands.insertBlock`（类型与 RichText.plain）
  - `updateBlockPlain` → `BlockCommands.updateBlockContent`（保留块类型，只换 plain RichText）
- 任一步失败：停止，向用户报告；不自动回滚已成功步骤（用户可用 undo）。优先通过预检避免此路径。

### 4.3 Tool 契约

- 名称：`propose_block_changeset`
- 参数：与 `BlockChangeSet` JSON 同形（`pageID` 字符串 UUID，`operations` 带 `type` 判别字段）。
- 解码失败 → 校验错误路径。

### 4.4 上下文摘要

```swift
struct PageContextSummary {
    var pageID: UUID
    var title: String
    var blocks: [(id: UUID, kind: String, plain: String)]
}
```

- 总字符上限固定为 **10_000**（标题+所有块 plain 累计）；超出则截断靠后块并标记 truncated。

### 4.5 Schema

- 无 `.notdiy` schema 变更。

## 5. 架构

| 单元 | 职责 |
|------|------|
| `BlockChangeSet` / `BlockChangeOperation` | Core 模型 |
| `ChangeSetValidator` | 纯校验 |
| `ChangeSetApplier` | 映射 BlockCommands |
| `PageContextBuilder` | 从 PageDocument 生成摘要 |
| `OpenAICompatibleProvider` | tools 请求 + tool_calls 解析 |
| `AIChatStore` | 待应用状态、应用/忽略 |
| `ChangeSetCard`（UI） | 对话内卡片 |
| `ProjectWorkspaceStore` | 提供选中页文档与命令入口 |

数据流：发送 → tools completion → decode/validate → pending card → apply/dismiss。

## 6. 错误处理

- 缺 Key / 无配置：M1C-1 行为。
- Tool 参数非法、校验失败：可见错误，不改文档。
- 应用时 pageID ≠ 当前选中：拒绝。
- 网络/HTTP 错误：保留草稿与既有对话。
- 日志不得含 API Key；ChangeSet 可记入调试但不含密钥。

## 7. 验收

### 7.1 自动检查

- decode 合法/非法 JSON
- 校验用例：空 ops、page 不匹配、未知 block、空 plain、非法 heading
- 合法 ChangeSet 应用到 sample 状态后内容正确；undo 还原
- PageContextBuilder 截断行为

### 7.2 UI 验收

- 卡片应用/忽略；切页禁用
- 普通聊天仍可用
- 中英文 L10n；`swift build`、`NotionDIYModelChecks`、`check-app-launch.sh`

## 8. 非目标

- 删除、移动、缩进、类型转换、批量跨页
- Design JSON / WKWebView（M1D）
- 自动应用无确认
- Anthropic 专有 tools 形态（仅 OpenAI 兼容）

## 9. 后续

- M1D：Design JSON + 画板
- 扩展 ChangeSet 操作面
- 流式 tool 参数（若需要）
