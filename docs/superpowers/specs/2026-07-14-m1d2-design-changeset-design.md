# M1D-2 AI Design ChangeSet 设计

## 1. 目标

在 M1D-1 只读 Design 预览与 M1C-2 块级 ChangeSet 之上，让 AI 通过 OpenAI 兼容 **function calling** 提出针对**当前页**的整份 `DesignDocument`；客户端校验后在对话中展示变更卡片，并在 Design 窗格**并排预览「当前 | 提案」**；用户确认后写盘、刷新预览，并支持 ⌘Z 撤销。

完整节点级 Diff / 检查器 / 多设备 / 导出愿景保留，但本轮只交付 **M1D-2**。

## 2. 已确认决策

- 粒度：**整份** `DesignDocument` 替换或新建（非节点级 patch）。
- 上下文：当前页标题 + 块摘要（M1C-2）+ **现有 Design JSON**（有则带上）。
- 确认 UX：对话卡片（应用 / 忽略）+ Design 区新旧并排；窄窗上下堆叠。
- 无设计：应用时自动新建并绑定 `page.designID`（无需先点「创建示例」）。
- Tools：与 `propose_block_changeset` **并存**；模型按意图选一个（同轮若两个都调，各自出卡片，互不自动应用）。
- 撤销：进入 **Design undo 栈**（与块分栈）；用 `lastMutationKind` 决定 ⌘Z 先弹 Design 还是块。
- 技术：Core `DesignChangeSet` + Validator + Applier；App 扩展 Provider / Chat / `DesignPreviewPane`。
- 持久化：无新 `.notdiy` schema 版本（沿用 M1D-1 designs + manifest v2）。

## 3. 用户体验

### 3.1 发送与上下文

- 已配置 Key 且已选中页：请求可同时注册块与 Design 两个 tool；上下文含页标题、块摘要，以及现有 Design（或明确 `design: null`）。
- 未选页：不注册变更类 tool，仅普通聊天。
- 缺 Key：沿用 M1C-1 引导设置。

### 3.2 变更卡片

- Tool 成功且校验通过：消息流出现 Design 提案卡片（名称、节点数、新建/替换说明）。
- 按钮：**应用**、**忽略**。
- 应用成功：卡片「已应用」；Design 退出并排并显示新稿；可 ⌘Z。
- 忽略：卡片「已忽略」；退出并排；不写盘。
- 校验失败 / JSON 非法：助手错误说明，无应用按钮，不进入并排。
- 切换选中页或关闭项目：未应用卡片 **禁用应用** 并提示（不静默写错页）。

### 3.3 Design 窗格并排

- 仅当存在 **最近一张**仍 pending、且 `pageID == 当前选中页` 的 Design 提案时进入并排。
- 宽窗：左「当前」（无设计则空态文案）、右「提案」；各用 WKWebView 渲染。
- 窄窗：上下堆叠「当前 / 提案」，不挤掉 Notes。
- 多张 pending：并排只跟上述「最近匹配」提案；忽略/应用后切换到下一张或退出并排。

### 3.4 与块 ChangeSet / 普通回复

- 模型可只返回文本，或只调其中一个 tool。
- 变更会话使用 tools **非流式** completion；普通聊天保持流式（与 M1C-2 一致）。

## 4. 数据模型

```swift
public struct DesignChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var document: DesignDocument
}

public enum DesignChangeSetValidationError: Error, Equatable, Sendable {
    case pageMismatch
    case documentPageMismatch
    case invalidDocument(DesignValidationError)
}
```

### 4.1 校验

- `pageID` 等于当前选中页。
- `document.pageID == pageID`。
- `document.validate()` 通过（schema、根为 frame、无重复 id 等，沿用 M1D-1）。
- 节点类型仍限 `frame` / `text` / `rect`。

### 4.2 应用

预检通过后：

1. 若页已有 `designID`：**保留该 id**，用提案内容覆盖（强制 `id`/`pageID` 与页绑定一致）。
2. 若无设计：新建文档写入 `designDocuments`，设置 `page.designID`。
3. 登记 Design undo 快照：应用前为 `nil`（无设计）或旧 `DesignDocument` 副本。
4. 标脏并进入 autosave；刷新预览。

### 4.3 撤销

- Design undo 与块 `PageUndoEntry` **分栈**。
- Workspace 维护 `lastMutationKind`（`block` | `design`）：每次成功的块编辑或 Design 应用更新该标记。
- ⌘Z：若 `lastMutationKind == design` 且 Design 栈非空，先弹 Design；否则走现有块 undo（块 undo 成功后将标记置回 `block` 或按栈顶再推断——实现计划写死为「弹栈成功后把 `lastMutationKind` 设为该栈所属种类」）。
- 还原：恢复旧文档，或清除 `designID` 并移除该设计文档；刷新预览。

### 4.4 Tool 契约

- 名称：`propose_design_document`
- 参数：与 `DesignChangeSet` JSON 同形（`pageID` 字符串 UUID + 完整 `document`）。
- 解码失败 → 校验错误路径。

### 4.5 上下文

- 块摘要：沿用 `PageContextBuilder`，块部分预算 **10_000** 字符。
- Design：另设预算 **20_000** 字符。
  - 可完整放入则附带当前 Design JSON。
  - 超限：不静默截断半棵树；改为摘要（`name` + 根 frame 尺寸 + 节点计数）并标注 truncated / 无法完整回传。
- 无设计：上下文标明 `design: null`，鼓励生成首版完整文档。

### 4.6 Schema

- 无 `.notdiy` schema 版本变更。

## 5. 架构

| 单元 | 职责 |
|------|------|
| `DesignChangeSet` | Core 模型 |
| `DesignChangeSetValidator` | 纯校验 |
| `DesignChangeSetApplier` | 覆盖/新建 + 写 undo 快照 |
| `DesignContextBuilder` | 组合页块摘要与 Design JSON/截断摘要（复用 `PageContextBuilder`） |
| `OpenAICompatibleProvider` | 注册 `propose_design_document` + tool_calls 解析 |
| `AIChatStore` | pending Design 卡片、应用/忽略、切页禁用 |
| `DesignProposalCard`（UI） | 对话内卡片 |
| `DesignPreviewPane` | 待确认时双 WebView 并排/堆叠 |
| `ProjectWorkspaceStore` | `applyDesignChangeSet` / `undoDesignChange` |

数据流：发送 → tools completion → decode/validate → pending card + 并排预览 → apply/dismiss →（可选）undo。

## 6. 错误处理

- 缺 Key / 无配置：M1C-1 行为。
- Tool 参数非法、校验失败：可见错误，不改文档，不进入并排。
- 应用时 pageID ≠ 当前选中：拒绝。
- 网络/HTTP 错误：保留草稿与既有对话。
- 日志不得含 API Key。

## 7. 验收

### 7.1 自动检查

- decode 合法/非法 JSON
- 校验：page 不匹配、document.pageID 不一致、非法 DesignDocument
- 应用到无设计页：创建并绑定 `designID`
- 应用到已有设计：保留 id、内容替换
- undo：还原旧文档；从无到有后 undo 清除绑定

### 7.2 UI 验收

- 双 tool 注册；Design 卡片应用/忽略；并排与窄窗堆叠
- 切页禁用应用
- 块 ChangeSet 与普通聊天仍可用
- 中英文 L10n；`swift build`、`NotionDIYModelChecks`、`check-app-launch.sh`

## 8. 非目标

- 节点级增删改 patch / 结构化 Diff 列表
- 检查器、画布点选编辑
- 多设备画板、交互、组件、令牌
- HTML 导出
- 流式 tool 参数
- Anthropic 专有 tools 形态
- 无确认自动应用

## 9. 后续

- 节点级 Design ChangeSet / Diff
- Design 与块 undo 栈统一策略打磨
- 多提案并排策略增强
- M2：多设备与导出
