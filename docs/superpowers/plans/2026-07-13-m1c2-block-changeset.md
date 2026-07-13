# M1C-2 Block ChangeSet Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** AI 通过 OpenAI tools 提出块级 ChangeSet；校验后对话内卡片确认；经 BlockCommands 应用并可撤销。

**Architecture:** Core `BlockChangeSet` + Validator + Applier + PageContextBuilder；Provider 增加非流式 tools completion；`AIChatStore` 管理 pending 卡片；UI 应用/忽略。普通聊天保持流式；变更请求走 tools 非流式。

**Tech Stack:** Swift 6、现有 BlockCommands / AIProvider、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-13-m1c2-block-changeset-design.md`

---

## Scope

- insertParagraph / insertHeading(1...3) / updateBlockPlain
- validate + apply (preflight then execute); undo via existing stack
- tools: `propose_block_changeset`
- chat card Apply/Dismiss; disable on page switch
- context budget 10_000 chars

不做：delete/move/convert、Design、auto-apply、跨页。

## File Map

- Create: `Sources/NotionDIYCore/Domain/BlockChangeSet.swift`
- Create: `Sources/NotionDIYCore/Domain/ChangeSetValidator.swift`
- Create: `Sources/NotionDIYCore/Domain/ChangeSetApplier.swift`
- Create: `Sources/NotionDIYCore/Domain/PageContextBuilder.swift`
- Create: `Tests/NotionDIYModelChecks/ChangeSetChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`
- Modify: `Sources/NotionDIYCore/Domain/AIProvider.swift` — tool result types / protocol extension if needed
- Modify: `Sources/NotionDIY/Features/AI/OpenAICompatibleProvider.swift` — `completeWithTools`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift` — store + card UI
- Create: `Sources/NotionDIY/Features/AI/ChangeSetCardView.swift`（或内联 Panel）
- Modify: `Sources/NotionDIY/Localization/L10n.swift`
- Modify: `README.md`

---

### Task 1: BlockChangeSet + Validator + ModelChecks

**Files:**
- Create: `BlockChangeSet.swift`, `ChangeSetValidator.swift`, `ChangeSetChecks.swift`
- Modify: `main.swift`

- [ ] **Step 1: 失败检查** — decode、empty ops、pageMismatch、unknownBlock、emptyPlain、bad heading

```swift
func runChangeSetChecks() throws {
    checkChangeSetDecodeRoundTrip()
    checkValidateRejectsEmptyOperations()
    checkValidateRejectsPageMismatch()
    checkValidateRejectsUnknownBlock()
    checkValidateRejectsEmptyPlain()
    checkValidateRejectsBadHeadingLevel()
    checkValidateAcceptsInsertAndUpdate()
}

// Use fixed UUIDs; sample PageDocument with one paragraph block.
```

- [ ] **Step 2:** `swift run NotionDIYModelChecks` 应失败

- [ ] **Step 3: 实现**

`BlockChangeSet` / `BlockChangeOperation` Codable with `type` discriminator:
- `insertParagraph` / `insertHeading` / `updateBlockPlain`

`ChangeSetValidator.validate(_ changeSet:selectedPageID:document:) -> Result<Void, ChangeSetValidationError>`

- [ ] **Step 4:** build + checks pass

- [ ] **Step 5: Commit** `feat(core): add BlockChangeSet model and validator`

---

### Task 2: PageContextBuilder + ChangeSetApplier

**Files:**
- Create: `PageContextBuilder.swift`, `ChangeSetApplier.swift`
- Modify: `ChangeSetChecks.swift`

- [ ] **Step 1: 检查**

```swift
checkPageContextBuilderTruncatesAtBudget() // budget 10000
checkApplierInsertsParagraphAtEnd()
checkApplierUpdatesPlain()
checkApplierInsertHeading()
checkApplierUndoRestores() // via BlockCommands.undoLastBlockChange as needed
```

- [ ] **Step 2: 实现**

`PageContextBuilder.build(pageID:title:blocks:budget: 10000) -> (summaryText: String, truncated: Bool)`
- DFS blocks; format lines `id|kind|plain`; stop when budget exceeded.

`ChangeSetApplier.apply(_ changeSet:in state:inout ProjectState, now: Date) -> BlockCommandResult`
- Pre-require validate succeeded
- Map ops to `BlockCommands.insertBlock` / `updateBlockContent`
- For insert afterBlockID: resolve index as sibling after that block at root or match existing insert API — **read `insertBlock` signature and use parentID/index correctly**. nil after → append at root end.
- update: keep content case, replace richText with `.plain(new)`

- [ ] **Step 3:** checks pass + Commit `feat(core): apply block ChangeSets via BlockCommands`

---

### Task 3: Provider tools completion

**Files:**
- Modify: `AIProvider.swift` (add types)
- Modify: `OpenAICompatibleProvider.swift`
- Optional: Core decode helper `BlockChangeSetDecoding`

- [ ] **Step 1: 类型**

```swift
public struct AIToolCall: Equatable, Sendable {
    public var name: String
    public var argumentsJSON: String
}

public enum AIToolCompletionResult: Equatable, Sendable {
    case message(String)
    case toolCalls([AIToolCall])
}
```

Add to protocol or separate:

```swift
func completeWithTools(
    messages: [AIChatMessage],
    configuration: AIProviderConfiguration,
    apiKey: String,
    tools: [[String: Any]] // or typed AIToolDefinition
) async throws -> AIToolCompletionResult
```

Tool definition constant for `propose_block_changeset` with JSON schema matching Codable.

- [ ] **Step 2: 实现非流式 POST** `stream: false`, parse `choices[0].message.tool_calls` or `content`.

- [ ] **Step 3:** ModelCheck with fixture JSON decode of tool arguments → BlockChangeSet（不真打网）

- [ ] **Step 4: Commit** `feat(ai): add OpenAI tools completion for ChangeSet proposals`

---

### Task 4: AIChatStore pending card + apply/dismiss

**Files:**
- Modify: `AIChatPanel.swift` / Store
- Create: `ChangeSetCardView.swift` if needed
- Modify: `L10n.swift`

- [ ] **Step 1: Store 状态**

```swift
struct PendingChangeSet: Identifiable, Equatable {
    var id: UUID
    var changeSet: BlockChangeSet
    var status: enum { pending, applied, dismissed, blockedPageMismatch }
}
```

- Wire workspace: chat needs access to `ProjectWorkspaceStore` for selected page document + apply commands. Pass store into `AIChatStore`/`AIChatPanel` from `OpenedProjectWorkspaceView` (currently chatStore is independent — **inject weak/unowned store or callbacks**).

Recommended API on workspace store:

```swift
func applyBlockChangeSet(_ changeSet: BlockChangeSet) -> Bool
func pageContextSummaryForSelectedPage() -> (pageID: UUID, title: String, blocks: [Block])?
```

- [ ] **Step 2: send 路径**

When selected page exists + key configured: use `completeWithTools` with page context in system/user; on toolCalls decode+validate → append assistant message with pending card; on message → normal text bubble.

When no page: keep streaming chat without tools (M1C-1).

- [ ] **Step 3: UI** Apply/Dismiss; disable if `selectedPageID != changeSet.pageID`

- [ ] **Step 4: build + Commit** `feat(ai): show ChangeSet cards and apply via workspace store`

---

### Task 5: README + final verify

- [ ] README M1C-2 bullet + links
- [ ] L10n polish for card strings
- [ ] `swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh`
- [ ] Commit `docs: note M1C-2 block ChangeSet in README`

---

## Spec Coverage

| Spec | Task |
|------|------|
| Model + validate | 1 |
| Context builder + apply | 2 |
| tools completion | 3 |
| Card UX + store wire | 4 |
| README / launch | 5 |

## Self-Review Notes

- insert `afterBlockID` must match real `insertBlock` parent/index semantics — read BlockCommands before implementing Applier
- update keeps block type; only plain RichText
- Never log API keys
- Tools path non-streaming; normal chat streaming unchanged when no page / no tools

---
