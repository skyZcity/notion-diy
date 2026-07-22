# M2-18 设计局部编辑入撤销栈 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 检查器与拖拽写回进入 `designUndoStack`；检查器同字段族在 400ms 内合并为一条；⌘Z 可撤销。

**Architecture:** Core 提供 `DesignUndoCoalesceKey`、`DesignUndoCoalesceState` 与 `DesignLocalEditor.updateNode`（推栈/合并 + replaceNode）；Store 持有 coalesce 状态并转发；UI 传入 key 或 `nil`。

**Tech Stack:** Swift / NotionDIYCore / ProjectWorkspaceStore / NotionDIYModelChecks

## Global Constraints

- Design schema **不 bump**
- undo **不持久化**（打开项目栈空）
- 复用 `DesignUndoEntry` / `designUndoStack` / `maxDesignUndoEntries`（20）
- 合并窗口 **0.4 秒**；拖拽 `coalesceKey == nil` 每次一条
- 不做 Redo；令牌/组件库撤销不在范围
- 验证：`swift build && swift run NotionDIYModelChecks`

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIYCore/Domain/DesignLocalEditor.swift` | coalesce key/state + `updateNode` |
| `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` | 持有 coalesce；转发 API；undo 清状态 |
| `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift` | commit / move 传 key |
| `Tests/NotionDIYModelChecks/DesignLocalUndoChecks.swift` | 合并与 undo checks |
| `Tests/NotionDIYModelChecks/main.swift`（或既有 runner） | 注册 `runDesignLocalUndoChecks` |
| `README.md`、`docs/superpowers/plans/2026-07-18-remaining-roadmap.md` | 勾选 M2-18 |

---

### Task 1: Core DesignLocalEditor + 失败 checks

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignLocalEditor.swift`
- Create: `Tests/NotionDIYModelChecks/DesignLocalUndoChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`（在 `runDesignChecks()` 附近增加 `try runDesignLocalUndoChecks()`）

**Interfaces:**
- Produces:
  - `public enum DesignUndoCoalesceKey: Equatable, Sendable`（cases 见 spec）
  - `public struct DesignUndoCoalesceState: Equatable, Sendable { var lastKey: DesignUndoCoalesceKey?; var lastPushAt: Date?; public init(...) }`
  - `public enum DesignLocalEditor` with:
    - `public static let coalesceWindow: TimeInterval = 0.4`
    - `public static func shouldCoalesce(key:lastKey:lastPushAt:now:stackIsEmpty:) -> Bool`
    - `public static func updateNode(designID:pageID:nodeID:coalesceKey:coalesce:now:library:in:mutate:) -> CommandResult`

- [ ] **Step 1: 写失败 checks**

```swift
import Foundation
import NotionDIYCore

func runDesignLocalUndoChecks() throws {
    try checkDesignLocalUndoShouldCoalesceWindow()
    try checkDesignLocalUndoCoalescesInspectorEdits()
    try checkDesignLocalUndoSeparateWhenWindowElapsed()
    try checkDesignLocalUndoNilKeyNeverCoalesces()
    try checkDesignLocalUndoRestoresPreviousDocument()
}

func checkDesignLocalUndoShouldCoalesceWindow() throws {
    let nodeID = UUID()
    let key = DesignUndoCoalesceKey.fill(nodeID: nodeID)
    let t0 = Date(timeIntervalSince1970: 1000)
    try check(
        DesignLocalEditor.shouldCoalesce(
            key: key,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.3),
            stackIsEmpty: false
        ),
        "same key within 0.4s should coalesce"
    )
    try check(
        !DesignLocalEditor.shouldCoalesce(
            key: key,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.5),
            stackIsEmpty: false
        ),
        "same key after 0.4s should not coalesce"
    )
    try check(
        !DesignLocalEditor.shouldCoalesce(
            key: nil,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.1),
            stackIsEmpty: false
        ),
        "nil key should never coalesce"
    )
}

private func localUndoFixture() -> (ProjectState, UUID, UUID, UUID) {
    // page with bound sample design; return (state, pageID, designID, titleNodeID)
    // Prefer DesignDocument.sample + ProjectState.sample; bind designID on page.
}
```

其余 checks：用 `DesignLocalEditor.updateNode` 连续改 fill（同 key、短间隔）断言 `designUndoStack.count`；长间隔 +2；两次 `nil` key +2；undoLast 恢复 fill。

- [ ] **Step 2: 跑 checks 确认失败**

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL — missing `DesignLocalEditor` / types

- [ ] **Step 3: 实现 `DesignLocalEditor.swift`**

```swift
public enum DesignUndoCoalesceKey: Equatable, Sendable {
    case fill(nodeID: UUID)
    case text(nodeID: UUID)
    case geometry(nodeID: UUID)
    case style(nodeID: UUID)
    case typography(nodeID: UUID)
    case cornerRadius(nodeID: UUID)
    case interaction(nodeID: UUID)
}

public struct DesignUndoCoalesceState: Equatable, Sendable {
    public var lastKey: DesignUndoCoalesceKey?
    public var lastPushAt: Date?

    public init(lastKey: DesignUndoCoalesceKey? = nil, lastPushAt: Date? = nil) {
        self.lastKey = lastKey
        self.lastPushAt = lastPushAt
    }

    public mutating func clear() {
        lastKey = nil
        lastPushAt = nil
    }
}

public enum DesignLocalEditor {
    public static let coalesceWindow: TimeInterval = 0.4

    public static func shouldCoalesce(
        key: DesignUndoCoalesceKey?,
        lastKey: DesignUndoCoalesceKey?,
        lastPushAt: Date?,
        now: Date,
        stackIsEmpty: Bool
    ) -> Bool {
        guard let key, let lastKey, let lastPushAt, !stackIsEmpty else { return false }
        guard key == lastKey else { return false }
        return now.timeIntervalSince(lastPushAt) < coalesceWindow
    }

    public static func updateNode(
        designID: UUID,
        pageID: UUID,
        nodeID: UUID,
        coalesceKey: DesignUndoCoalesceKey?,
        coalesce: inout DesignUndoCoalesceState,
        now: Date = Date(),
        library: [DesignComponent] = [],
        in state: inout ProjectState,
        mutate: (inout DesignNode) -> Void
    ) -> CommandResult {
        guard var document = state.designDocuments[designID] else {
            return .failure(.targetNotFound)
        }
        let previous = document
        let coalesceHit = shouldCoalesce(
            key: coalesceKey,
            lastKey: coalesce.lastKey,
            lastPushAt: coalesce.lastPushAt,
            now: now,
            stackIsEmpty: state.designUndoStack.isEmpty
        )
        if !coalesceHit {
            state.designUndoStack.append(
                DesignUndoEntry(pageID: pageID, previous: previous, boundDesignID: designID)
            )
            if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
                state.designUndoStack.removeFirst(
                    state.designUndoStack.count - ProjectState.maxDesignUndoEntries
                )
            }
            if let coalesceKey {
                coalesce.lastKey = coalesceKey
                coalesce.lastPushAt = now
            } else {
                coalesce.clear()
            }
        }
        guard DesignDocument.replaceNode(id: nodeID, in: &document.root, mutate: mutate) else {
            return .failure(.targetNotFound)
        }
        document.schemaVersion = DesignDocument.currentSchemaVersion
        switch document.validate(library: library) {
        case .success: break
        case .failure: return .failure(.emptyTitle)
        }
        state.designDocuments[designID] = document
        state.lastMutationKind = .design
        return .success(dirtyManifest: false)
    }
}
```

若 `replaceNode` 失败且刚 push 了栈，实现时选择：**先 mutate 校验再 push**（更稳）：clone/replace 成功后再决定 push——计划要求成功应用前推栈；若 replace 失败应不留下脏栈。推荐顺序：

1. `guard var document`  
2. 在临时 `var next = document` 上 `replaceNode`；失败则 return，**不**动栈  
3. validate `next`；失败 return  
4. 再按 coalesce 规则对 **旧** `document` 作为 previous 推栈  
5. `state.designDocuments[designID] = next`；`lastMutationKind = .design`

- [ ] **Step 4: checks 全绿**

```bash
swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIYCore/Domain/DesignLocalEditor.swift \
  Tests/NotionDIYModelChecks/DesignLocalUndoChecks.swift \
  Tests/NotionDIYModelChecks/main.swift  # 或实际 runner 文件
git commit -m "$(cat <<'EOF'
feat: add DesignLocalEditor with coalesced design undo

EOF
)"
```

---

### Task 2: Store + PreviewPane 接线

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift`

**Interfaces:**
- Consumes: `DesignLocalEditor.updateNode`
- Produces: `updateDesignNode(id:coalesceKey:mutate:)`；undo 清 coalesce

- [ ] **Step 1: Store 增加状态与新签名**

```swift
private var designUndoCoalesce = DesignUndoCoalesceState()

func updateDesignNode(
    id: UUID,
    coalesceKey: DesignUndoCoalesceKey? = nil,
    mutate: (inout DesignNode) -> Void
) {
    guard let designID = selectedPageDesignID,
          let pageID = selectedPageID
    else { return }
    apply(
        { state in
            DesignLocalEditor.updateNode(
                designID: designID,
                pageID: pageID,
                nodeID: id,
                coalesceKey: coalesceKey,
                coalesce: &self.designUndoCoalesce, // INVALID inside escaping closure
                ...
            )
        },
        dirtyDesignIDs: [designID]
    )
}
```

**注意：** `apply` 的闭包不能直接 `&self.designUndoCoalesce`。改为：

```swift
func updateDesignNode(
    id: UUID,
    coalesceKey: DesignUndoCoalesceKey? = nil,
    mutate: (inout DesignNode) -> Void
) {
    guard let designID = selectedPageDesignID,
          let pageID = selectedPageID
    else { return }
    var coalesce = designUndoCoalesce
    let library = session.state.componentLibraryDocuments.values.map(\.asComponent)
    let result = apply(
        { state in
            DesignLocalEditor.updateNode(
                designID: designID,
                pageID: pageID,
                nodeID: id,
                coalesceKey: coalesceKey,
                coalesce: &coalesce,
                library: library,
                in: &state,
                mutate: mutate
            )
        },
        dirtyDesignIDs: [designID]
    )
    if result.succeeded {
        designUndoCoalesce = coalesce
    }
}
```

- [ ] **Step 2: `undoDesignChange` 成功后 `designUndoCoalesce.clear()`**

在 `undoDesignChange` 的 `apply` 成功后（或 `undoLastMutation` 设计分支）清除。

- [ ] **Step 3: PreviewPane 传 key**

```swift
store.updateDesignNode(id: nodeID, coalesceKey: .fill(nodeID: nodeID)) { ... }
// text / geometry / style / typography / cornerRadius / interaction 同理
store.updateDesignNode(id: id, coalesceKey: nil) { node in  // handleMoveNode
    node.x = x
    node.y = y
}
```

- [ ] **Step 4: 构建与 checks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift \
  Sources/NotionDIY/Features/Prototype/DesignPreviewPane.swift
git commit -m "$(cat <<'EOF'
feat: wire design inspector and drag into coalesced undo

EOF
)"
```

---

### Task 3: 文档

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/plans/2026-07-18-remaining-roadmap.md`

- [ ] **Step 1: README 交付状态增加**

```markdown
- **M2-18**：设计局部编辑入撤销栈（检查器合并 / 拖拽单条；复用 designUndoStack）
```

文档列表增加 spec/plan 链接。

- [ ] **Step 2: roadmap 表增加**

```markdown
| M2-18 ✅ | 设计局部编辑撤销 | updateDesignNode 入 designUndoStack；检查器 400ms 合并；拖拽不合并 |
```

- [ ] **Step 3: Commit**（含尚未入库的 spec/plan）

```bash
git add README.md docs/superpowers/plans/2026-07-18-remaining-roadmap.md \
  docs/superpowers/specs/2026-07-22-m2-18-design-local-undo-design.md \
  docs/superpowers/plans/2026-07-22-m2-18-design-local-undo.md
git commit -m "$(cat <<'EOF'
docs: mark M2-18 design local undo complete

EOF
)"
```

---

## Spec coverage (self-review)

| Spec | Task |
|------|------|
| coalesce key 枚举 + 400ms | 1 |
| updateDesignNode 推栈/合并 | 1–2 |
| 拖拽 nil、检查器传 key | 2 |
| undo 清 coalesce；⌘Z 路径 | 2 |
| ModelChecks | 1 |
| README/roadmap | 3 |
| 无 schema / 无 redo | Global |

无 TBD；`DesignLocalEditor.updateNode` 在 Task 1–2 签名一致。
