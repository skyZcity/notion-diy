# M1B-7 Redo 前 flush draft — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 块编辑器 ⌘⇧Z 与 ⌘Z 一样先 `flushDraft`，再 redo，避免未落盘 draft 盖住重做结果。

**Architecture:** 在 `BlockEditorController` 增加与 `undo()` 对称的 `redo()`；focused `BlockEditorCommandActions.redo` 改为调用 `controller.redo()`。不改 Store / schema / ModelChecks。

**Tech Stack:** Swift / SwiftUI FocusedValues / `ProjectWorkspaceStore.redoBlockChange()`

## Global Constraints

- 无 schema 变更；无新 ModelCheck（flush 依赖 UI draft 状态）
- `redo()` 必须先 `flushDraft(for: focusedBlockID)`，再 `store?.redoBlockChange()`
- `undo()` 行为与签名保持不变
- 验证：`swift build && swift run NotionDIYModelChecks`

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIY/Features/Editor/BlockEditorController.swift` | 新增 `redo()`，对称 `undo()` |
| `Sources/NotionDIY/Features/Editor/BlockEditorView.swift` | focused redo 改走 `controller.redo()` |
| `README.md` | 勾选 M1B-7 + 文档链接 |
| `docs/superpowers/plans/2026-07-18-remaining-roadmap.md` | 勾选 M1B-7 |

---

### Task 1: Controller.redo + View 接线

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`（约 586–589，`undo()` 旁）
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift`（约 71–74）

**Interfaces:**
- Consumes: 已有 `flushDraft(for:)`、`store?.redoBlockChange()`、`focusedBlockID`
- Produces: `BlockEditorController.redo()`（无参数、无返回值）

- [ ] **Step 1: 在 `undo()` 旁新增 `redo()`**

当前：

```swift
func undo() {
    flushDraft(for: focusedBlockID)
    store?.undoLastMutation()
}
```

在其后插入：

```swift
func redo() {
    flushDraft(for: focusedBlockID)
    store?.redoBlockChange()
}
```

说明：`redoBlockChange()` 内部转发 `redoLastMutation()`，与菜单路由一致；与 spec 一致。勿改为跳过 flush。

- [ ] **Step 2: 接线 `BlockEditorView` focused redo**

将：

```swift
BlockEditorCommandActions(
    undo: { controller.undo() },
    redo: { store.redoBlockChange() }
)
```

改为：

```swift
BlockEditorCommandActions(
    undo: { controller.undo() },
    redo: { controller.redo() }
)
```

- [ ] **Step 3: 构建与 ModelChecks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: build 成功；checks 全部通过（无新 check 文件）。

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/Editor/BlockEditorController.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorView.swift
git commit -m "$(cat <<'EOF'
fix: flush block draft before redo

EOF
)"
```

---

### Task 2: 文档勾选 M1B-7

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/plans/2026-07-18-remaining-roadmap.md`

**Interfaces:**
- Consumes: Task 1 已合入行为
- Produces: README / roadmap 将 M1B-7 标为完成

- [ ] **Step 1: README 功能列表**

在 `**M1B-6**：…` 条目后增加一行：

```markdown
- **M1B-7**：块 redo 前 flush draft（与 undo 对称；避免未提交输入盖住重做）
```

在文档区 M1B-6 链接后增加：

```markdown
- [M1B-7 Redo 前 flush draft 设计](docs/superpowers/specs/2026-07-22-m1b7-redo-flush-draft-design.md)
- [M1B-7 实施计划](docs/superpowers/plans/2026-07-22-m1b7-redo-flush-draft.md)
```

- [ ] **Step 2: remaining-roadmap**

在 `M1B-6 ✅` 行后增加：

```markdown
| M1B-7 ✅ | 块 redo 前 flush draft | Controller.redo 先 flushDraft 再 redoBlockChange；菜单同源 |
```

- [ ] **Step 3: Commit**

```bash
git add README.md docs/superpowers/plans/2026-07-18-remaining-roadmap.md \
  docs/superpowers/specs/2026-07-22-m1b7-redo-flush-draft-design.md \
  docs/superpowers/plans/2026-07-22-m1b7-redo-flush-draft.md
git commit -m "$(cat <<'EOF'
docs: mark M1B-7 redo flush draft complete

EOF
)"
```

---

## Self-Review

1. **Spec coverage:** Controller.redo ✅；View 接线 ✅；README + roadmap ✅；无 schema / 无新 ModelCheck ✅
2. **Placeholder scan:** 无 TBD / “similar to”
3. **Type consistency:** `redo()` 无参；调用 `store?.redoBlockChange()` 与现有 `ProjectWorkspaceStore` API 一致
