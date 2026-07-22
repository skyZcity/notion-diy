# M1B-6 块编辑重做栈 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 块编辑 ⌘Z 后可 ⌘⇧Z 重做；`redoStack` 在 `PageDocument` 但不落盘；菜单按 `lastMutationKind` 路由。

**Architecture:** `PageDocument.redoStack` + 自定义 Codable 跳过编码；`pushUndoSnapshot` 清 redo；undo 推 redo；`redoLastBlockChange`；Store `redoLastMutation` 按 kind 优先。

**Tech Stack:** Swift / NotionDIYCore BlockCommands / ProjectWorkspaceStore / NotionDIYModelChecks

## Global Constraints

- `PageDocument.currentSchemaVersion` **不 bump**（仍为 3）
- `redoStack` **不写入**页面 JSON；decode 恒 `[]`
- 上限与 undo 相同：`maxUndoEntries`（20）
- 新编辑（`pushUndoSnapshot`）清空 redo
- 验证：`swift build && swift run NotionDIYModelChecks`

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIYCore/Domain/BlockModels.swift` | `redoStack` + Codable + `pushUndoSnapshot` |
| `Sources/NotionDIYCore/Domain/BlockCommands.swift` | undo 推 redo；`redoLastBlockChange` |
| `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` | `redoLastMutation` 路由 |
| `Tests/NotionDIYModelChecks/BlockRedoChecks.swift` | checks |
| `Tests/NotionDIYModelChecks/main.swift` | 注册 |
| `README.md`、`remaining-roadmap.md` | 勾选 M1B-6 |

---

### Task 1: PageDocument + BlockCommands + checks

**Files:**
- Modify: `BlockModels.swift`、`BlockCommands.swift`
- Create: `BlockRedoChecks.swift`
- Modify: `main.swift`

**Interfaces:**
- Produces: `PageDocument.redoStack`；`BlockCommands.redoLastBlockChange(pageID:in:) -> CommandResult`

- [ ] **Step 1: 写失败 checks**

```swift
func runBlockRedoChecks() throws {
    try checkBlockRedoRestoresAfterUndo()
    try checkBlockRedoTwoSteps()
    try checkBlockRedoClearedOnNewEdit()
    try checkBlockRedoNotPersistedInJSON()
}

func checkBlockRedoRestoresAfterUndo() throws {
    // create page, insert/update block via BlockCommands
    // undo → blocks restored, redoStack.count == 1
    // redo → blocks back
}

func checkBlockRedoNotPersistedInJSON() throws {
    // after undo (redoStack non-empty), encode PageDocument
    // decode → redoStack.isEmpty；blocks/undoStack 行为合理
}
```

`main.swift` 增加 `try runBlockRedoChecks()`。

- [ ] **Step 2: 跑 checks 确认失败**

```bash
swift run NotionDIYModelChecks
```

- [ ] **Step 3: 实现 PageDocument**

```swift
public var redoStack: [PageUndoEntry]

// init: redoStack: [PageUndoEntry] = []

private enum CodingKeys: String, CodingKey {
    case schemaVersion, pageID, contentVersion, blocks, undoStack
    // intentionally omit redoStack
}

public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
    pageID = try c.decode(UUID.self, forKey: .pageID)
    contentVersion = try c.decode(Int.self, forKey: .contentVersion)
    blocks = try c.decode([Block].self, forKey: .blocks)
    undoStack = try c.decodeIfPresent([PageUndoEntry].self, forKey: .undoStack) ?? []
    redoStack = []
}

public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(schemaVersion, forKey: .schemaVersion)
    try c.encode(pageID, forKey: .pageID)
    try c.encode(contentVersion, forKey: .contentVersion)
    try c.encode(blocks, forKey: .blocks)
    try c.encode(undoStack, forKey: .undoStack)
}

mutating func pushUndoSnapshot() {
    redoStack = []
    undoStack.append(PageUndoEntry(blocks: blocks))
    if undoStack.count > Self.maxUndoEntries {
        undoStack.removeFirst(undoStack.count - Self.maxUndoEntries)
    }
}
```

**注意：** 若 `PageDocument` 此前依赖合成 Codable，改为显式实现后须保证旧 JSON（无 redo 字段）仍可解码。`undoStack` 用 `decodeIfPresent` 更稳。

- [ ] **Step 4: BlockCommands undo/redo**

`undoLastBlockChange`：在恢复前：

```swift
document.redoStack.append(PageUndoEntry(blocks: document.blocks))
if document.redoStack.count > PageDocument.maxUndoEntries {
    document.redoStack.removeFirst(document.redoStack.count - PageDocument.maxUndoEntries)
}
document.blocks = entry.blocks
```

新增：

```swift
public static func redoLastBlockChange(
    pageID: UUID,
    in state: inout ProjectState
) -> CommandResult {
    guard var document = state.pageDocuments[pageID] else {
        return .failure(.targetNotFound)
    }
    guard let entry = document.redoStack.popLast() else {
        return .failure(.targetNotFound)
    }
    document.undoStack.append(PageUndoEntry(blocks: document.blocks))
    if document.undoStack.count > PageDocument.maxUndoEntries {
        document.undoStack.removeFirst(document.undoStack.count - PageDocument.maxUndoEntries)
    }
    document.blocks = entry.blocks
    document.contentVersion += 1
    state.pageDocuments[pageID] = document
    return .success(dirtyManifest: false, dirtyPageIDs: [pageID])
}
```

- [ ] **Step 5: checks 全绿**

```bash
swift run NotionDIYModelChecks
```

- [ ] **Step 6: Commit**

```bash
git commit -m "$(cat <<'EOF'
feat: add page-level block redo stack

EOF
)"
```

---

### Task 2: Store 菜单路由

**Files:**
- Modify: `ProjectWorkspaceStore.swift`

- [ ] **Step 1: 实现**

```swift
func redoBlockChangeForSelectedPage() {
    guard let pageID = selectedPageID else { return }
    apply({ BlockCommands.redoLastBlockChange(pageID: pageID, in: &$0) })
}

func redoLastMutation() {
    switch session.state.lastMutationKind {
    case .design:
        if !session.state.designRedoStack.isEmpty {
            redoDesignChange()
        } else if selectedPageHasBlockRedo {
            redoBlockChangeForSelectedPage()
        }
    case .block:
        if selectedPageHasBlockRedo {
            redoBlockChangeForSelectedPage()
        } else if !session.state.designRedoStack.isEmpty {
            redoDesignChange()
        }
    }
}

private var selectedPageHasBlockRedo: Bool {
    guard let pageID = selectedPageID else { return false }
    return !(session.state.pageDocuments[pageID]?.redoStack.isEmpty ?? true)
}

func redoBlockChange() {
    redoLastMutation()
}
```

替换现有仅设计优先的 `redoLastMutation` / 空 `redoBlockChange` 转发。

- [ ] **Step 2: 构建与 checks**

```bash
swift build && swift run NotionDIYModelChecks
```

- [ ] **Step 3: Commit**

```bash
git commit -m "$(cat <<'EOF'
feat: route Edit redo between block and design stacks

EOF
)"
```

---

### Task 3: 文档

**Files:**
- Modify: `README.md`、`docs/superpowers/plans/2026-07-18-remaining-roadmap.md`
- Commit spec + this plan if untracked

- [ ] **Step 1: README**

```markdown
- **M1B-6**：块编辑重做栈（⌘⇧Z；redo 不落盘；与设计 redo 按 lastMutationKind 路由）
```

文档列表加 spec/plan 链接。

- [ ] **Step 2: roadmap**

```markdown
| M1B-6 ✅ | 块编辑 redo | PageDocument.redoStack 不落盘；undo 推 redo；菜单 kind 优先 |
```

- [ ] **Step 3: Commit**

```bash
git commit -m "$(cat <<'EOF'
docs: mark M1B-6 block redo complete

EOF
)"
```

---

## Spec coverage

| Spec | Task |
|------|------|
| redoStack + 不落盘 | 1 |
| push 清 redo；undo/redo | 1 |
| 菜单 kind 路由 | 2 |
| ModelChecks | 1 |
| README/roadmap | 3 |

无 TBD。既有依赖合成 Codable 的 `PageDocument` 编解码测试须继续通过。
