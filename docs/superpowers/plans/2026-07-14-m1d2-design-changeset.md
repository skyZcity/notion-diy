# M1D-2 Design ChangeSet Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** AI 通过 `propose_design_document` 提出整份 Design JSON；校验后聊天卡片确认，Design 窗格并排「当前 | 提案」；应用后写盘、刷新预览，并可用 ⌘Z 撤销。

**Architecture:** Core `DesignChangeSet` + Validator + Applier + Design undo 栈（与块分栈，经 `lastMutationKind` 路由 ⌘Z）；`DesignContextBuilder` 拼装页摘要与 Design JSON；Provider 双 tool；`AIChatStore` 管理 pending Design 卡片；`DesignPreviewPane` 双 WKWebView 并排/堆叠。

**Tech Stack:** Swift 6、现有 M1C-2 tools 路径、M1D-1 DesignDocument/WKWebView、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-14-m1d2-design-changeset-design.md`

## Global Constraints

- 粒度：整份 `DesignDocument` 替换/新建；节点仍限 `frame` / `text` / `rect`
- 无 `.notdiy` schema 版本变更（manifest v2 + designs/ 已存在）
- 块上下文预算 `10_000`；Design 上下文预算 `20_000`；超限改摘要不静默截树
- 变更会话：tools **非流式**；普通聊天流式
- 双 tool 并存：`propose_block_changeset` + `propose_design_document`
- 校验失败 / 切页：不写盘、不进入并排（或禁用应用）
- 验证命令：`swift build`、`swift run NotionDIYModelChecks`（不用 `swift test`）
- 中英文 L10n

---

## Scope

- DesignChangeSet decode/validate/apply/undo
- DesignContextBuilder + tool 定义
- Store：`applyDesignChangeSet` / `undoDesignChange` / `undoLastMutation`
- Chat：双 tool、Design 卡片、切页禁用
- Design 窗格并排预览
- README

不做：节点级 patch、检查器、多设备、导出、流式 tool 参数、自动应用。

## File Map

- Create: `Sources/NotionDIYCore/Domain/DesignChangeSet.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetValidator.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetApplier.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignContextBuilder.swift`
- Create: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`
- Modify: `Sources/NotionDIYCore/Domain/ProjectModels.swift` — `DesignUndoEntry`、`lastMutationKind`、`designUndoStack`
- Modify: `Sources/NotionDIYCore/Domain/AIProvider.swift` — `proposeDesignDocument` tool
- Modify: `Sources/NotionDIYCore/Domain/ChangeSetApplier.swift` — 应用块时设 `lastMutationKind = .block`（或在 Store 层设置）
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Create: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift` — undo 走 `undoLastMutation`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`
- Modify: `README.md`

---

### Task 1: DesignChangeSet model + Validator + ModelChecks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSet.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetValidator.swift`
- Create: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

**Interfaces:**
- Produces:
  - `DesignChangeSet(pageID:UUID, document:DesignDocument)`
  - `DesignChangeSetValidationError` (`pageMismatch` | `documentPageMismatch` | `invalidDocument(DesignValidationError)`)
  - `DesignChangeSetValidator.validate(_:selectedPageID:) -> Result<Void, DesignChangeSetValidationError>`
  - `DesignChangeSetDecoding.decode(fromArgumentsJSON:) throws -> DesignChangeSet`

- [ ] **Step 1: 写失败检查**

```swift
func runDesignChangeSetChecks() throws {
    checkDesignChangeSetDecodeRoundTrip()
    checkDesignChangeSetValidateRejectsPageMismatch()
    checkDesignChangeSetValidateRejectsDocumentPageMismatch()
    checkDesignChangeSetValidateRejectsInvalidDocument()
    checkDesignChangeSetValidateAcceptsSample()
}

func checkDesignChangeSetValidateRejectsPageMismatch() {
    let pageA = UUID()
    let pageB = UUID()
    var doc = DesignDocument.sample(pageID: pageA, name: "A")
    doc.pageID = pageA
    let changeSet = DesignChangeSet(pageID: pageA, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: pageB)
    precondition(result == .failure(.pageMismatch))
}
```

- [ ] **Step 2:** `swift run NotionDIYModelChecks` — 期望编译失败或 precondition 未定义类型

- [ ] **Step 3: 实现模型与校验**

```swift
public struct DesignChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var document: DesignDocument
    public init(pageID: UUID, document: DesignDocument) {
        self.pageID = pageID
        self.document = document
    }
}

public enum DesignChangeSetValidator {
    public static func validate(
        _ changeSet: DesignChangeSet,
        selectedPageID: UUID
    ) -> Result<Void, DesignChangeSetValidationError> {
        guard changeSet.pageID == selectedPageID else { return .failure(.pageMismatch) }
        guard changeSet.document.pageID == changeSet.pageID else {
            return .failure(.documentPageMismatch)
        }
        switch changeSet.document.validate() {
        case .success: return .success(())
        case .failure(let error): return .failure(.invalidDocument(error))
        }
    }
}
```

`DesignChangeSetDecoding` 镜像 `BlockChangeSetDecoding`（UTF-8 → `JSONDecoder` → `DesignChangeSet`，失败抛 `AIProviderError.decoding`）。

- [ ] **Step 4:** `swift build && swift run NotionDIYModelChecks` — 通过（含新 checks）

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIYCore/Domain/DesignChangeSet.swift \
  Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift \
  Sources/NotionDIYCore/Domain/DesignChangeSetValidator.swift \
  Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift \
  Tests/NotionDIYModelChecks/main.swift
git commit -m "$(cat <<'EOF'
feat(core): add DesignChangeSet model and validator

EOF
)"
```

---

### Task 2: Design undo 栈 + Applier + apply/undo checks

**Files:**
- Modify: `Sources/NotionDIYCore/Domain/ProjectModels.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignChangeSetApplier.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`

**Interfaces:**
- Consumes: `DesignChangeSetValidator`, `DesignDocument`, `ProjectState`
- Produces:
  - `LastMutationKind` (`.block` | `.design`)
  - `DesignUndoEntry(pageID:previous:boundDesignID:)`
  - `ProjectState.designUndoStack` / `lastMutationKind`（**不持久化**；打开项目为空）
  - `DesignChangeSetApplier.apply(_:in:now:) -> CommandResult`
  - `DesignChangeSetApplier.undoLast(in:) -> CommandResult`

- [ ] **Step 1: 扩展 ProjectState**

```swift
public enum LastMutationKind: Equatable, Sendable {
    case block
    case design
}

public struct DesignUndoEntry: Equatable, Sendable {
    public var pageID: UUID
    /// `nil` = 应用前该页无设计（undo 时应清除绑定并删除 `boundDesignID` 文档）
    public var previous: DesignDocument?
    /// 应用后页上的 designID（新建或覆盖后的 id）
    public var boundDesignID: UUID

    public init(pageID: UUID, previous: DesignDocument?, boundDesignID: UUID) {
        self.pageID = pageID
        self.previous = previous
        self.boundDesignID = boundDesignID
    }
}

// On ProjectState:
public var designUndoStack: [DesignUndoEntry]
public var lastMutationKind: LastMutationKind
public static let maxDesignUndoEntries = 20
```

初始化默认 `designUndoStack = []`、`lastMutationKind = .block`。`snapshot` / 持久化路径**不得**写入这两项。

- [ ] **Step 2: 写 apply/undo 检查**

```swift
func checkDesignChangeSetApplyCreatesAndBinds() throws {
    // empty page, no designID → apply sample changeSet → designID set, document stored
}

func checkDesignChangeSetApplyPreservesExistingID() throws {
    // page with designID D → apply new content with different document.id → stored id remains D
}

func checkDesignChangeSetUndoRestoresPrevious() throws {
    // replace then undo → old document restored
}

func checkDesignChangeSetUndoClearsWhenCreatedFromNil() throws {
    // create then undo → designID nil, document removed
}
```

- [ ] **Step 3:** checks 失败（Applier 未实现）

- [ ] **Step 4: 实现 Applier**

```swift
public enum DesignChangeSetApplier {
    public static func apply(
        _ changeSet: DesignChangeSet,
        in state: inout ProjectState,
        now: Date = Date()
    ) -> CommandResult {
        guard case .success = DesignChangeSetValidator.validate(
            changeSet,
            selectedPageID: changeSet.pageID
        ) else {
            return .failure(.targetNotFound)
        }
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == changeSet.pageID }) else {
            return .failure(.targetNotFound)
        }

        let existingID = state.manifest.pages[pageIndex].designID
        let previous: DesignDocument? = existingID.flatMap { state.designDocuments[$0] }
        let boundID = existingID ?? changeSet.document.id

        var document = changeSet.document
        document.id = boundID
        document.pageID = changeSet.pageID

        state.designUndoStack.append(
            DesignUndoEntry(pageID: changeSet.pageID, previous: previous, boundDesignID: boundID)
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        state.designDocuments[boundID] = document
        state.manifest.pages[pageIndex].designID = boundID
        state.designIssues.removeValue(forKey: boundID)
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design

        return .success(dirtyManifest: true, dirtyPageIDs: [], dirtyDesignIDs: [boundID])
        // If CommandResult lacks dirtyDesignIDs, return dirtyManifest:true and let Store pass dirtyDesignIDs explicitly — match existing createSample pattern.
    }

    public static func undoLast(in state: inout ProjectState, now: Date = Date()) -> CommandResult {
        guard let entry = state.designUndoStack.popLast() else {
            return .failure(.targetNotFound)
        }
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == entry.pageID }) else {
            return .failure(.targetNotFound)
        }

        var dirtyDesignIDs: Set<UUID> = [entry.boundDesignID]
        if let previous = entry.previous {
            state.designDocuments[previous.id] = previous
            state.manifest.pages[pageIndex].designID = previous.id
            dirtyDesignIDs.insert(previous.id)
        } else {
            state.designDocuments.removeValue(forKey: entry.boundDesignID)
            state.manifest.pages[pageIndex].designID = nil
        }
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design
        return .success(dirtyManifest: true)
        // Store must markDesignsDirty(dirtyDesignIDs) after this call.
    }
}
```

若现有 `CommandResult.success` 无 `dirtyDesignIDs`，**不要改协议语义扩散**——Applier 返回 `.success(dirtyManifest: true)`，由 `ProjectWorkspaceStore.applyDesignChangeSet` 像 `createSampleDesignForSelectedPage` 一样传入 `dirtyDesignIDs`。

同时：`ChangeSetApplier.apply` 成功末尾或 Store 的 `applyBlockChangeSet` 内设置 `state.lastMutationKind = .block`（优先在 Store 一层改，避免动块 Applier 签名）。`BlockCommands` 路径在 Store 的 `apply` 成功且脏页时也可设为 `.block`——最小改动：在 `applyBlockChangeSet` 与现有会改块的 Store 方法里设 `lastMutationKind = .block`；若改动面过大，至少保证 **applyBlockChangeSet** 与 **undoBlockChange** / **undoDesignChange** 正确维护标记。

- [ ] **Step 5:** `swift build && swift run NotionDIYModelChecks`

- [ ] **Step 6: Commit** `feat(core): apply DesignChangeSets with undo stack`

---

### Task 3: DesignContextBuilder + propose_design_document tool

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignContextBuilder.swift`
- Modify: `Sources/NotionDIYCore/Domain/AIProvider.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`（或新建小节 context checks 于同文件）

**Interfaces:**
- Consumes: `PageContextBuilder`, `DesignDocument`
- Produces:
  - `DesignContextBuilder.designBudget = 20_000`
  - `DesignContextBuilder.build(pageID:title:blocks:design:) -> (text:String, truncated:Bool)`
  - `AIToolDefinition.proposeDesignDocument`

- [ ] **Step 1: Context builder**

```swift
public enum DesignContextBuilder {
    public static let designBudget = 20_000

    public static func build(
        pageID: UUID,
        title: String,
        blocks: [Block],
        design: DesignDocument?,
        blockBudget: Int = PageContextBuilder.defaultBudget,
        designBudget: Int = designBudget
    ) -> (text: String, truncated: Bool) {
        let page = PageContextBuilder.build(
            pageID: pageID,
            title: title,
            blocks: blocks,
            budget: blockBudget
        )
        var parts = [page.text]
        var truncated = page.truncated

        if let design {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(design),
               let json = String(data: data, encoding: .utf8),
               json.count <= designBudget
            {
                parts.append("designJSON:\n" + json)
            } else {
                truncated = true
                let nodeCount = countNodes(design.root)
                parts.append(
                    "designSummary: name=\(design.name) root=\(Int(design.root.width))x\(Int(design.root.height)) nodes=\(nodeCount) truncated=true"
                )
            }
        } else {
            parts.append("design: null")
        }

        return (parts.joined(separator: "\n\n"), truncated)
    }

    private static func countNodes(_ node: DesignNode) -> Int {
        1 + node.children.reduce(0) { $0 + countNodes($1) }
    }
}
```

- [ ] **Step 2: Tool 定义**（挂在 `AIToolDefinition`）

```swift
public static let proposeDesignDocument = AIToolDefinition(
    name: "propose_design_document",
    description: "Propose a full DesignDocument replacement or first design for the current page.",
    parametersJSONSchema: """
    {
      "type": "object",
      "properties": {
        "pageID": { "type": "string", "format": "uuid" },
        "document": {
          "type": "object",
          "properties": {
            "schemaVersion": { "type": "integer" },
            "id": { "type": "string", "format": "uuid" },
            "pageID": { "type": "string", "format": "uuid" },
            "name": { "type": "string" },
            "root": { "type": "object" }
          },
          "required": ["schemaVersion", "id", "pageID", "name", "root"]
        }
      },
      "required": ["pageID", "document"]
    }
    """
)
```

- [ ] **Step 3: checks** — null design 行、超大 JSON 走 summary、`truncated == true`

- [ ] **Step 4:** build + model checks

- [ ] **Step 5: Commit** `feat(ai): add DesignContextBuilder and propose_design_document tool`

---

### Task 4: Workspace Store apply/undo + ⌘Z 路由

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`

**Interfaces:**
- Consumes: `DesignChangeSetApplier`
- Produces:
  - `applyDesignChangeSet(_:) -> Bool`
  - `undoDesignChange()`
  - `undoLastMutation()`
  - `activePendingDesignProposal` 不在本 Task（属 UI）；本 Task 只做 Store

- [ ] **Step 1: Store API**

```swift
@discardableResult
func applyDesignChangeSet(_ changeSet: DesignChangeSet) -> Bool {
    guard selectedPageID == changeSet.pageID else { return false }
    let boundID = selectedPageDesignID ?? changeSet.document.id
    let result = apply(
        { DesignChangeSetApplier.apply(changeSet, in: &$0) },
        dirtyDesignIDs: [boundID]
    )
    // If apply creates new id different from boundID guess, re-read page designID after success and mark that id dirty.
    return result.succeeded
}

func undoDesignChange() {
    apply(
        { state in
            let before = state.designUndoStack.last
            let result = DesignChangeSetApplier.undoLast(in: &state)
            return result
        },
        dirtyDesignIDs: /* from entry.boundDesignID + previous?.id — compute inside apply closure via side channel or mark both candidate IDs */
    )
}

func undoLastMutation() {
    switch session.state.lastMutationKind {
    case .design:
        if session.state.designUndoStack.isEmpty {
            undoBlockChange()
        } else {
            undoDesignChange()
        }
    case .block:
        undoBlockChange()
    }
}
```

精确 `dirtyDesignIDs`：在 `undoDesignChange` 里先 peek `designUndoStack.last`，收集 `boundDesignID` 与 `previous?.id`，再调用 Applier。

`applyBlockChangeSet` 成功后：`session.state` 需 `lastMutationKind = .block`——若 Applier 未设，在 Store 成功分支写入：

```swift
@discardableResult
func applyBlockChangeSet(_ changeSet: BlockChangeSet) -> Bool {
    guard selectedPageID == changeSet.pageID else { return false }
    let result = apply {
        let r = ChangeSetApplier.apply(changeSet, in: &$0)
        if case .success = r { $0.lastMutationKind = .block }
        return r
    }
    return result.succeeded
}
```

- [ ] **Step 2: BlockEditorController.undo**

```swift
func undo() {
    store?.undoLastMutation()
}
```

- [ ] **Step 3:** `swift build`；若有 Store 级 model check 可加轻量内存态检查，否则手动确认编译

- [ ] **Step 4: Commit** `feat(workspace): apply and undo DesignChangeSets`

---

### Task 5: AIChatStore 双 tool + Design pending 卡片状态

**Files:**
- Create: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Consumes: `DesignChangeSetDecoding`, `DesignChangeSetValidator`, `DesignContextBuilder`, `AIToolDefinition.proposeDesignDocument`
- Produces:
  - `PendingDesignChangeSet`（镜像 `PendingChangeSet`，持有 `DesignChangeSet`）
  - `AIChatStore.pendingDesignChangeSets`
  - `activeDesignProposalForSelectedPage: DesignChangeSet?`（最近一张 pending 且 pageID 匹配）
  - `DesignChangeSetCardView`

- [ ] **Step 1: Pending + Card UI**

```swift
struct PendingDesignChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending, applied, dismissed, blockedPageMismatch
    }
    var id: UUID
    var changeSet: DesignChangeSet
    var status: Status
}
```

卡片展示：标题、`document.name`、节点数（递归计数）、新建/替换文案（用 `workspace.designForSelectedPage() == nil` 在创建卡片时快照 `wasEmpty: Bool` 字段写入 Pending）、应用/忽略。L10n keys：`ai.designChangeset.*`（en + zh）。

- [ ] **Step 2: sendWithTools**

```swift
tools: [.proposeBlockChangeSet, .proposeDesignDocument]
```

`buildToolsPayload` 改为 `DesignContextBuilder.build(... design: workspace?.designForSelectedPage())`，system 提示增加：改画板时调用 `propose_design_document`，`pageID` 必须匹配；改块仍用 `propose_block_changeset`。

- [ ] **Step 3: handleToolCalls**

遍历 `calls`：对每个匹配的 tool 分别处理（可同轮两张卡片）。

```swift
for call in calls {
    if call.name == AIToolDefinition.proposeBlockChangeSet.name {
        // existing block path (extract current logic)
    } else if call.name == AIToolDefinition.proposeDesignDocument.name {
        // decode DesignChangeSet → validate → pendingDesignChangeSets[assistantID or UUID()] = ...
        // 若同一 assistant 消息两 tool，用 UUID() 作为第二张卡片 id，并在 messages 追加一条短助手说明或拼到同一 body
    }
}
```

同轮双 tool：允许两个 pending；assistant body 可写「已提出块变更与设计提案」。第二张卡片用独立 `messageID = UUID()` 插入一条 assistant 消息承载卡片（避免字典键冲突）。

- [ ] **Step 4: apply/dismiss + sync 切页**

镜像块逻辑：`applyPendingDesignChangeSet` → `workspace.applyDesignChangeSet`；`syncPendingDesignChangeSetStatuses`。

暴露：

```swift
var activeDesignProposal: DesignChangeSet? {
    pendingDesignChangeSets
        .values
        .filter { $0.status == .pending && $0.changeSet.pageID == workspace?.selectedPageID }
        .max(by: { /* prefer latest — track createdOrder or use message order */ })?
        .changeSet
}
```

用 `messages` 中从后往前找第一个仍 pending 的 design messageID 更稳。

- [ ] **Step 5:** `swift build`

- [ ] **Step 6: Commit** `feat(ai): propose Design documents with confirm cards`

---

### Task 6: DesignPreviewPane 并排「当前 | 提案」

**Files:**
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`（把 `chatStore` 传入 Design pane，若尚未传入）

**Interfaces:**
- Consumes: `AIChatStore.activeDesignProposal`（或显式 `proposal: DesignChangeSet?`）
- Produces: 宽屏 HStack / 窄屏 VStack 双 `DesignWebView`

- [ ] **Step 1: 扩展 DesignPreviewPane**

```swift
struct DesignPreviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @ObservedObject var chatStore: AIChatStore

    // when let proposal = chatStore.activeDesignProposalForSelectedPage()
    // show comparison UI
}
```

并排：

```swift
ViewThatFits(in: .horizontal) {
    HStack(spacing: 12) {
        currentPane
        proposalPane(proposal.document)
    }
    VStack(spacing: 12) {
        currentPane
        proposalPane(proposal.document)
    }
}
```

- `currentPane`：有设计则 `DesignWebView`；无则空态文案（无「创建示例」按钮，避免与提案冲突）——或保留创建但次要。Spec：无设计则空态文案。
- Toolbar 在 pending 时标题改为 `design.pendingTitle`（「待确认提案」）。
- 无 pending：保持 M1D-1 行为。

- [ ] **Step 2: ProjectWorkspaceView** 传入 `chatStore`

- [ ] **Step 3:** `swift build`；目测桌面宽/窄布局（人工）

- [ ] **Step 4: Commit** `feat(design): side-by-side pending Design proposal preview`

---

### Task 7: README + 最终验证

**Files:**
- Modify: `README.md`

- [ ] **Step 1:** README 增加 M1D-2 要点与 spec/plan 链接

- [ ] **Step 2:**

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

期望：Model checks passed；launch 脚本成功。

- [ ] **Step 3: Commit** `docs: note M1D-2 Design ChangeSet in README`

---

## Spec Coverage

| Spec | Task |
|------|------|
| DesignChangeSet + validate | 1 |
| apply 新建/覆盖 + Design undo + lastMutationKind | 2, 4 |
| DesignContextBuilder 10k/20k | 3 |
| propose_design_document tool | 3, 5 |
| 双 tool + 卡片 apply/dismiss/切页 | 5 |
| 并排/窄窗堆叠 | 6 |
| ⌘Z 路由 | 4 |
| L10n + README + build/checks | 5, 7 |
| 无 schema 变更 | （全任务遵守） |

## Self-Review Notes

- 无 TBD；Applier 的 `dirtyDesignIDs` 与现有 Store `apply(..., dirtyDesignIDs:)` 对齐。
- 同轮双 tool 用第二条 assistant 消息避免 pending 字典键冲突。
- `CommandResult` 若不支持 design dirty，一律走 Store 显式 `dirtyDesignIDs`。
