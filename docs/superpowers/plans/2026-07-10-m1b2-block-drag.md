# M1B-2 Block Drag Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为块编辑器增加左侧手柄拖拽：单块（含子树）同级排序与拖拽改缩进，松手一次 `moveBlock` 进入统一撤销与自动保存。

**Architecture:** `BlockDropResolver` 纯函数把扁平行 + 指针语义解析为 `(newParentID, newPosition)`；SwiftUI 手柄 `.draggable` + 列表 `.dropDestination` 驱动会话；`ProjectWorkspaceStore.moveBlock` 包装现有 `BlockCommands.moveBlock`。

**Tech Stack:** Swift 6、SwiftUI Transferable/drag-drop、NotionDIYCore、`NotionDIYModelChecks`

**Spec:** `docs/superpowers/specs/2026-07-10-m1b2-block-drag-design.md`

---

## Scope

本计划只实现已批准的 M1B-2：

- 左侧六点手柄发起拖拽
- 同级上下排序
- 水平偏移改层级（±1 档）
- 子树随父块移动
- 插入线反馈 + 非法落点忽略
- 拖前 flush 草稿；一次拖拽一次撤销

不做：多选、整行拖、跨页、拖到页面树、富文本、@、搜索。

## File Map

- Create: `Sources/NotionDIYCore/Domain/BlockDropResolver.swift` — 扁平行、proposal、落点纯函数
- Create: `Tests/NotionDIYModelChecks/BlockDropChecks.swift` — resolver 与 move+undo 检查
- Modify: `Tests/NotionDIYModelChecks/main.swift` — 注册检查
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` — `moveBlock` 包装
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift` — 拖拽会话
- Create: `Sources/NotionDIY/Features/Editor/BlockDragHandle.swift` — 手柄 UI
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift` — 手柄、半透明、插入线
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift` — drop 命中与几何
- Modify: `Sources/NotionDIY/Localization/L10n.swift` — 手柄无障碍文案
- Modify: `README.md` — 补充拖拽说明
- Keep: `docs/superpowers/specs/2026-07-10-m1b2-block-drag-design.md`（若尚未提交则与计划一并提交）

---

### Task 1: BlockDropResolver 纯函数与检查

**Files:**
- Create: `Sources/NotionDIYCore/Domain/BlockDropResolver.swift`
- Create: `Tests/NotionDIYModelChecks/BlockDropChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

- [ ] **Step 1: 写失败检查**

在 `BlockDropChecks.swift`：

```swift
import Foundation
import NotionDIYCore

func runBlockDropChecks() throws {
    checkFlattenRowsExposeParentAndIndex()
    checkSiblingReorderBeforeAndAfter()
    checkIndentBecomesLastChild()
    checkOutdentPromotesAfterParent()
    checkRejectDropOntoSelfOrDescendant()
    checkSamePositionReturnsNil()
    checkMoveBlockViaResolvedTargetUpdatesTreeAndUndo()
    checkHorizontalLevelClamped()
}

func checkFlattenRowsExposeParentAndIndex() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000601")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000602")!
    let uncle = UUID(uuidString: "00000000-0000-0000-0000-000000000603")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: "P"),
            children: [
                Block(id: child, content: .paragraph(text: "C"), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        ),
        Block(id: uncle, content: .paragraph(text: "U"), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    precondition(rows.count == 3)
    precondition(rows[0].blockID == parent && rows[0].parentID == nil && rows[0].indexAmongSiblings == 0)
    precondition(rows[1].blockID == child && rows[1].parentID == parent && rows[1].depth == 1)
    precondition(rows[2].blockID == uncle && rows[2].indexAmongSiblings == 1)
}

func checkSiblingReorderBeforeAndAfter() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000610")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000611")!
    let c = UUID(uuidString: "00000000-0000-0000-0000-000000000612")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: "B"), createdAt: now, updatedAt: now),
        Block(id: c, content: .paragraph(text: "C"), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)

    // Drag C onto A top half → before A → position 0
    let beforeA = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: c,
        hitRowIndex: 0,
        vertical: .upperHalf,
        horizontalLevelDelta: 0
    )
    precondition(beforeA?.newParentID == nil)
    precondition(beforeA?.newPosition == 0)

    // Drag A onto C lower half → after C; after removing A, C is at index 1 → position 2
    let afterC = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: a,
        hitRowIndex: 2,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(afterC?.newParentID == nil)
    precondition(afterC?.newPosition == 2)
}

func checkIndentBecomesLastChild() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000620")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000621")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: "B"), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let indent = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(indent?.newParentID == a)
    precondition(indent?.newPosition == 0)
}

func checkOutdentPromotesAfterParent() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000630")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000631")!
    let uncle = UUID(uuidString: "00000000-0000-0000-0000-000000000632")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: "P"),
            children: [
                Block(id: child, content: .paragraph(text: "C"), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        ),
        Block(id: uncle, content: .paragraph(text: "U"), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    // Hit child, outdent → after parent at root → position 1 (before uncle becomes after parent)
    let outdent = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: child,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: -1
    )
    precondition(outdent?.newParentID == nil)
    precondition(outdent?.newPosition == 1)
}

func checkRejectDropOntoSelfOrDescendant() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000640")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000641")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: "P"),
            children: [
                Block(id: child, content: .paragraph(text: "C"), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        )
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let ontoSelf = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: parent,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(ontoSelf == nil)

    let ontoChild = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: parent,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(ontoChild == nil)
}

func checkSamePositionReturnsNil() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000650")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000651")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: "B"), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    // Drag B onto B lower half sibling → same slot
    let same = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(same == nil)
}

func checkMoveBlockViaResolvedTargetUpdatesTreeAndUndo() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000660")!
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000661")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000662")!
    let now = Date(timeIntervalSince1970: 1_700_000_600)
    var state = ProjectState.sample(pages: [(pageID, nil, "Home")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: a, content: .paragraph(text: "A"), createdAt: now, updatedAt: now),
            Block(id: b, content: .paragraph(text: "B"), createdAt: now, updatedAt: now)
        ]
    )
    let rows = BlockDropResolver.flatten(state.pageDocuments[pageID]!.blocks)
    let target = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )!
    let versionBefore = state.pageDocuments[pageID]!.contentVersion
    let result = BlockCommands.moveBlock(
        pageID: pageID,
        blockID: b,
        newParentID: target.newParentID,
        newPosition: target.newPosition,
        now: now,
        in: &state
    )
    precondition(result.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks[0].children.map(\.id) == [b])
    precondition(state.pageDocuments[pageID]!.contentVersion == versionBefore + 1)
    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    precondition(undo.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.map(\.id) == [a, b])
}

func checkHorizontalLevelClamped() {
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 0, indentWidth: 18) == 0)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 20, indentWidth: 18) == 1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 40, indentWidth: 18) == 1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: -20, indentWidth: 18) == -1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: -40, indentWidth: 18) == -1)
}
```

在 `main.swift` 的 `try runBlockEditorChecks()` 之后加入：

```swift
try runBlockDropChecks()
```

- [ ] **Step 2: 运行确认失败**

```bash
swift run NotionDIYModelChecks
```

Expected: `BlockDropResolver` 未定义 / 编译失败。

- [ ] **Step 3: 实现 `BlockDropResolver.swift`**

```swift
import Foundation

public enum BlockDropVerticalSlot: Equatable, Sendable {
    case upperHalf
    case lowerHalf
}

public struct BlockDropRow: Equatable, Sendable {
    public var blockID: UUID
    public var depth: Int
    public var parentID: UUID?
    public var indexAmongSiblings: Int
    public var childCount: Int

    public init(
        blockID: UUID,
        depth: Int,
        parentID: UUID?,
        indexAmongSiblings: Int,
        childCount: Int
    ) {
        self.blockID = blockID
        self.depth = depth
        self.parentID = parentID
        self.indexAmongSiblings = indexAmongSiblings
        self.childCount = childCount
    }
}

public struct BlockDropProposal: Equatable, Sendable {
    public var newParentID: UUID?
    public var newPosition: Int
    public var indicatorRowID: UUID
    public var indicatorSlot: BlockDropVerticalSlot
    public var indentDepth: Int

    public init(
        newParentID: UUID?,
        newPosition: Int,
        indicatorRowID: UUID,
        indicatorSlot: BlockDropVerticalSlot,
        indentDepth: Int
    ) {
        self.newParentID = newParentID
        self.newPosition = newPosition
        self.indicatorRowID = indicatorRowID
        self.indicatorSlot = indicatorSlot
        self.indentDepth = indentDepth
    }
}

public enum BlockDropResolver {
    public static let indentWidthPoints: CGFloat = 18

    public static func flatten(_ blocks: [Block], parentID: UUID? = nil, depth: Int = 0) -> [BlockDropRow] {
        var rows: [BlockDropRow] = []
        for (index, block) in blocks.enumerated() {
            rows.append(
                BlockDropRow(
                    blockID: block.id,
                    depth: depth,
                    parentID: parentID,
                    indexAmongSiblings: index,
                    childCount: block.children.count
                )
            )
            rows.append(contentsOf: flatten(block.children, parentID: block.id, depth: depth + 1))
        }
        return rows
    }

    public static func horizontalLevelDelta(offsetX: CGFloat, indentWidth: CGFloat = indentWidthPoints) -> Int {
        let raw = Int((offsetX / indentWidth).rounded())
        return min(1, max(-1, raw))
    }

    public static func resolve(
        rows: [BlockDropRow],
        draggingBlockID: UUID,
        hitRowIndex: Int,
        vertical: BlockDropVerticalSlot,
        horizontalLevelDelta: Int
    ) -> BlockDropProposal? {
        guard rows.indices.contains(hitRowIndex),
              let dragRow = rows.first(where: { $0.blockID == draggingBlockID })
        else {
            return nil
        }

        let hit = rows[hitRowIndex]
        let level = min(1, max(-1, horizontalLevelDelta))

        let candidate: (parentID: UUID?, position: Int, indicatorDepth: Int)?
        switch level {
        case 1:
            guard !isSelfOrDescendant(hit.blockID, of: draggingBlockID, in: rows) else {
                return nil
            }
            var childCount = hit.childCount
            if dragRow.parentID == hit.blockID {
                childCount -= 1
            }
            candidate = (hit.blockID, childCount, hit.depth + 1)
        case -1:
            if hit.parentID == nil {
                candidate = siblingCandidate(
                    hit: hit,
                    vertical: vertical,
                    dragRow: dragRow,
                    rows: rows
                )
            } else if let parentRow = rows.first(where: { $0.blockID == hit.parentID }) {
                let rawPosition = parentRow.indexAmongSiblings + 1
                let adjusted = adjustPositionAfterRemoval(
                    newParentID: parentRow.parentID,
                    rawPosition: rawPosition,
                    dragRow: dragRow
                )
                candidate = (parentRow.parentID, adjusted, parentRow.depth)
            } else {
                return nil
            }
        default:
            candidate = siblingCandidate(
                hit: hit,
                vertical: vertical,
                dragRow: dragRow,
                rows: rows
            )
        }

        guard let candidate else { return nil }

        if let parentID = candidate.parentID,
           isSelfOrDescendant(parentID, of: draggingBlockID, in: rows) {
            return nil
        }

        // No-op only when destination equals current (parent, index).
        // Do NOT treat position == index+1 as no-op — that blocks real sibling down-moves
        // (adjustPositionAfterRemoval already maps "drop on self lower half" to same index).
        if candidate.parentID == dragRow.parentID,
           candidate.position == dragRow.indexAmongSiblings {
            return nil
        }

        return BlockDropProposal(
            newParentID: candidate.parentID,
            newPosition: candidate.position,
            indicatorRowID: hit.blockID,
            indicatorSlot: vertical,
            indentDepth: candidate.indicatorDepth
        )
    }

    private static func siblingCandidate(
        hit: BlockDropRow,
        vertical: BlockDropVerticalSlot,
        dragRow: BlockDropRow,
        rows: [BlockDropRow]
    ) -> (parentID: UUID?, position: Int, indicatorDepth: Int)? {
        let rawPosition = vertical == .upperHalf
            ? hit.indexAmongSiblings
            : hit.indexAmongSiblings + 1
        let adjusted = adjustPositionAfterRemoval(
            newParentID: hit.parentID,
            rawPosition: rawPosition,
            dragRow: dragRow
        )
        return (hit.parentID, adjusted, hit.depth)
    }

    private static func adjustPositionAfterRemoval(
        newParentID: UUID?,
        rawPosition: Int,
        dragRow: BlockDropRow
    ) -> Int {
        if dragRow.parentID == newParentID, dragRow.indexAmongSiblings < rawPosition {
            return rawPosition - 1
        }
        return rawPosition
    }

    private static func isSelfOrDescendant(
        _ candidateID: UUID,
        of ancestorID: UUID,
        in rows: [BlockDropRow]
    ) -> Bool {
        if candidateID == ancestorID { return true }
        var currentParent = rows.first(where: { $0.blockID == candidateID })?.parentID
        while let parentID = currentParent {
            if parentID == ancestorID { return true }
            currentParent = rows.first(where: { $0.blockID == parentID })?.parentID
        }
        return false
    }
}
```

注意：若目标平台 `CGFloat` 在 Core 模块不可用，改用 `Double` 并在 UI 层转换；本仓库 macOS SwiftUI 下 `Foundation` 通常已桥接 `CGFloat`。若编译报错，把 `indentWidthPoints` 与 `horizontalLevelDelta` 参数改为 `Double`。

- [ ] **Step 4: 运行检查通过**

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIYCore/Domain/BlockDropResolver.swift \
  Tests/NotionDIYModelChecks/BlockDropChecks.swift \
  Tests/NotionDIYModelChecks/main.swift \
  docs/superpowers/specs/2026-07-10-m1b2-block-drag-design.md \
  docs/superpowers/plans/2026-07-10-m1b2-block-drag.md
git commit -m "$(cat <<'EOF'
feat(core): add block drop resolver for M1B-2 drag

EOF
)"
```

---

### Task 2: Store 暴露 moveBlock 包装

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`

- [ ] **Step 1: 在 `outdentBlock` 附近增加**

```swift
func moveBlock(_ blockID: UUID, newParentID: UUID?, newPosition: Int) {
    guard let pageID = selectedPageID else { return }
    apply {
        BlockCommands.moveBlock(
            pageID: pageID,
            blockID: blockID,
            newParentID: newParentID,
            newPosition: newPosition,
            in: &$0
        )
    }
}
```

- [ ] **Step 2: 编译**

```bash
swift build
```

Expected: Build complete

- [ ] **Step 3: Commit**

```bash
git add Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift
git commit -m "$(cat <<'EOF'
feat(workspace): expose moveBlock for editor drag drops

EOF
)"
```

---

### Task 3: Controller 拖拽会话

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`

- [ ] **Step 1: 在 `@Published var slash` 旁增加状态与 API**

```swift
@Published var draggingBlockID: UUID?
@Published var dropProposal: BlockDropProposal?

func beginDrag(blockID: UUID) {
    flushDraft(for: focusedBlockID)
    flushDraft(for: blockID)
    draggingBlockID = blockID
    dropProposal = nil
}

func updateDropProposal(_ proposal: BlockDropProposal?) {
    dropProposal = proposal
}

func completeDrag() {
    defer { cancelDrag() }
    guard let store,
          let draggingBlockID,
          let proposal = dropProposal
    else {
        return
    }
    store.moveBlock(
        draggingBlockID,
        newParentID: proposal.newParentID,
        newPosition: proposal.newPosition
    )
}

func cancelDrag() {
    draggingBlockID = nil
    dropProposal = nil
}
```

- [ ] **Step 2: 在 `onChange(of: store.selectedPageID)` 对应清理路径中**（`BlockEditorView` 的 onChange 里）确保调用 `controller.cancelDrag()`——若清理只在 View，则本 Task 在 View 的 onChange 加一行；Controller 内若有页面切换钩子也清会话。

在 `BlockEditorView` 的 `onChange(of: store.selectedPageID)` 现有清理后追加：

```swift
controller.cancelDrag()
```

- [ ] **Step 3: 编译**

```bash
swift build
```

Expected: Build complete

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/Editor/BlockEditorController.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorView.swift
git commit -m "$(cat <<'EOF'
feat(editor): track block drag session state

EOF
)"
```

---

### Task 4: 手柄 UI 与行内指示

**Files:**
- Create: `Sources/NotionDIY/Features/Editor/BlockDragHandle.swift`
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

- [ ] **Step 1: 增加 L10n 键**

英文表：

```swift
"editor.dragHandle": "Drag block",
```

中文表：

```swift
"editor.dragHandle": "拖动块",
```

- [ ] **Step 2: 创建 `BlockDragHandle.swift`**

```swift
import NotionDIYCore
import SwiftUI
import UniformTypeIdentifiers

struct BlockDragPayload: Transferable, Codable, Equatable {
    var blockID: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .plainText)
    }
}

struct BlockDragHandle: View {
    let blockID: UUID
    @ObservedObject var controller: BlockEditorController

    var body: some View {
        Image(systemName: "circle.grid.2x1.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(width: 16, height: 24)
            .contentShape(Rectangle())
            .opacity(controller.focusedBlockID == blockID || controller.draggingBlockID == blockID ? 1 : 0.45)
            .draggable(BlockDragPayload(blockID: blockID)) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 120, height: 28)
                    .overlay(Text("⋮⋮").foregroundStyle(.secondary))
            }
            .onDrag {
                controller.beginDrag(blockID: blockID)
                return NSItemProvider(object: blockID.uuidString as NSString)
            }
            .accessibilityLabel(L10n.tr("editor.dragHandle"))
    }
}
```

若 `.draggable` 与 `.onDrag` 重复，只保留一套：优先 `.draggable(BlockDragPayload...)`，并在 `onChange`/`simultaneousGesture` 或 drop 侧用 payload 调用 `beginDrag`。最终以能编译且手柄可拖为准；`beginDrag` 必须在拖开始时调用。

推荐最终形态（避免双 API）：

```swift
struct BlockDragHandle: View {
    let blockID: UUID
    @ObservedObject var controller: BlockEditorController

    var body: some View {
        Image(systemName: "circle.grid.2x1.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(width: 16, height: 24)
            .contentShape(Rectangle())
            .opacity(controller.focusedBlockID == blockID || controller.draggingBlockID == blockID ? 1 : 0.45)
            .draggable(BlockDragPayload(blockID: blockID)) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 120, height: 28)
            }
            .onChange(of: controller.draggingBlockID) { _, _ in }
            .simultaneousGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { _ in
                        if controller.draggingBlockID != blockID {
                            controller.beginDrag(blockID: blockID)
                        }
                    }
            )
            .accessibilityLabel(L10n.tr("editor.dragHandle"))
    }
}
```

若 `simultaneousGesture` 与文本编辑冲突，改为在 `BlockEditorView` 的 `.dropDestination`/`onDrop` 进入时若 `draggingBlockID == nil` 则用 payload 补 `beginDrag`。

- [ ] **Step 3: 修改 `BlockEditorRow`**

在 `HStack` 最左侧（类型徽章之前）插入：

```swift
BlockDragHandle(blockID: block.id, controller: controller)
```

在行容器上：

```swift
.opacity(isDimmedByDrag ? 0.35 : 1)
.overlay(alignment: indicatorAlignment) {
    if showsDropIndicator {
        Rectangle()
            .fill(Color.accentColor)
            .frame(height: 2)
            .padding(.leading, CGFloat(controller.dropProposal?.indentDepth ?? depth) * BlockDropResolver.indentWidthPoints)
    }
}
```

辅助计算：

```swift
private var isDimmedByDrag: Bool {
    guard let dragging = controller.draggingBlockID else { return false }
    return dragging == block.id || isDescendantOfDragging
}

private var isDescendantOfDragging: Bool {
    // 由 View 传入 `isInDraggingSubtree: Bool` 更简单——见 Step 3b
    false
}

private var showsDropIndicator: Bool {
    controller.dropProposal?.indicatorRowID == block.id
}

private var indicatorAlignment: Alignment {
    controller.dropProposal?.indicatorSlot == .upperHalf ? .top : .bottom
}
```

- [ ] **Step 3b: 由 `BlockEditorView` 计算子树变暗**

在 `flattenedRows` 旁增加：

```swift
private static func descendantIDs(of blockID: UUID, in blocks: [Block]) -> Set<UUID> {
    guard let block = findBlock(id: blockID, in: blocks) else { return [] }
    return Set(block.depthFirstBlocks.map(\.id))
}
```

`BlockEditorRow` 增加参数 `isInDraggingSubtree: Bool`，由 View 传入：

```swift
let draggingSubtree: Set<UUID> = {
    guard let id = controller.draggingBlockID else { return [] }
    return Self.descendantIDs(of: id, in: document.blocks)
}()

BlockEditorRow(
    block: row.block,
    depth: row.depth,
    controller: controller,
    store: store,
    isInDraggingSubtree: draggingSubtree.contains(row.block.id)
)
```

`isDimmedByDrag` 改为使用 `isInDraggingSubtree`。

- [ ] **Step 4: 编译**

```bash
swift build
```

Expected: Build complete

- [ ] **Step 5: Commit**

```bash
git add Sources/NotionDIY/Features/Editor/BlockDragHandle.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorRow.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorView.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "$(cat <<'EOF'
feat(editor): add block drag handle and drop indicator

EOF
)"
```

---

### Task 5: 列表 drop 命中与完成拖拽

**Files:**
- Modify: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift`

- [ ] **Step 1: 在 `LazyVStack` 上增加 drop 处理**

思路：用 `.dropDestination(for: BlockDragPayload.self)` 或对整个 `ScrollView` 使用坐标命中。推荐在 `LazyVStack` 外包一层：

```swift
ScrollView {
    LazyVStack(alignment: .leading, spacing: 6) {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            BlockEditorRow(
                block: row.block,
                depth: row.depth,
                controller: controller,
                store: store,
                isInDraggingSubtree: draggingSubtree.contains(row.block.id)
            )
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: BlockRowFrameKey.self,
                        value: [row.block.id: geo.frame(in: .named("blockEditor"))]
                    )
                }
            )
        }
    }
    .coordinateSpace(name: "blockEditor")
    .onPreferenceChange(BlockRowFrameKey.self) { frames in
        rowFrames = frames
    }
    .dropDestination(for: BlockDragPayload.self) { items, location in
        guard let payload = items.first else { return false }
        if controller.draggingBlockID == nil {
            controller.beginDrag(blockID: payload.blockID)
        }
        updateProposal(at: location, rows: rows, document: document)
        controller.completeDrag()
        return controller.dropProposal != nil || true
    } isTargeted: { targeted in
        if !targeted {
            // 拖出列表时保留 proposal 直到结束；若系统回调不可靠，仅在 perform drop 时 complete
        }
    }
}
```

因 SwiftUI `dropDestination` 的 `location` 在部分系统版本只在 drop 时给点，拖动中更新 proposal 需额外：

```swift
.onContinuousHover { phase in
    // 不可靠用于拖拽
}
```

更稳妥的 macOS 做法：每行 `.onDrop` 不适合预览。采用：

1. 整表 `dropDestination` 的闭包在 drop 时用 `location` 解析并 `completeDrag`
2. 拖动预览：用 `DropDelegate` via `onDrop(of:delegate:)` 

实现 `BlockEditorDropDelegate`：

```swift
struct BlockEditorDropDelegate: DropDelegate {
    let rows: [FlattenedEditorBlock]
    let documentBlocks: [Block]
    let controller: BlockEditorController

    func dropUpdated(info: DropInfo) -> DropProposal {
        update(info: info)
        return DropProposal(operation: controller.dropProposal == nil ? .cancel : .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        update(info: info)
        let hadProposal = controller.dropProposal != nil
        controller.completeDrag()
        return hadProposal
    }

    func dropExited(info: DropInfo) {
        controller.updateDropProposal(nil)
    }

    private func update(info: DropInfo) {
        // location 在 named coordinate space；用 rowFrames 找命中行
        // 若 frames 不可用，按 y / 行高估算 index
        let point = info.location
        guard let hit = hitTest(point),
              let dragID = controller.draggingBlockID
        else {
            controller.updateDropProposal(nil)
            return
        }
        let dropRows = BlockDropResolver.flatten(documentBlocks)
        let vertical: BlockDropVerticalSlot = hit.relativeY < 0.5 ? .upperHalf : .lowerHalf
        let contentLeadingX = CGFloat(hit.depth) * BlockDropResolver.indentWidthPoints + 16 // handle width
        let delta = BlockDropResolver.horizontalLevelDelta(
            offsetX: point.x - contentLeadingX - 24
        )
        let proposal = BlockDropResolver.resolve(
            rows: dropRows,
            draggingBlockID: dragID,
            hitRowIndex: hit.index,
            vertical: vertical,
            horizontalLevelDelta: delta
        )
        controller.updateDropProposal(proposal)
    }
}
```

在 `LazyVStack` 上：

```swift
.onDrop(
    of: [.plainText, .text],
    delegate: BlockEditorDropDelegate(
        rows: rows,
        documentBlocks: document.blocks,
        controller: controller
    )
)
```

并在 `beginDrag` 已由手柄触发的前提下，`dropUpdated` 持续刷新插入线。

`hitTest`：用 `@State private var rowFrames: [UUID: CGRect] = [:]` 与 preference；若为空，回退：

```swift
let approxHeight: CGFloat = 36
let index = min(rows.count - 1, max(0, Int(point.y / approxHeight)))
```

- [ ] **Step 2: `completeDrag` 返回值**

确保 `completeDrag` 在 `dropProposal == nil` 时不调用 `moveBlock`（Task 3 已如此）。`performDrop` 在无 proposal 时仍 `cancelDrag`，返回 `false`。

修正 Task 3 的 `completeDrag` 若写成 `return controller.dropProposal != nil || true` 之类，改为：

```swift
func completeDrag() -> Bool {
    defer { cancelDrag() }
    guard let store,
          let draggingBlockID,
          let proposal = dropProposal
    else {
        return false
    }
    store.moveBlock(
        draggingBlockID,
        newParentID: proposal.newParentID,
        newPosition: proposal.newPosition
    )
    return true
}
```

- [ ] **Step 3: 编译并跑检查**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: Build complete；`Model checks passed`

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/Editor/BlockEditorView.swift \
  Sources/NotionDIY/Features/Editor/BlockEditorController.swift
git commit -m "$(cat <<'EOF'
feat(editor): wire drop hit-testing to moveBlock

EOF
)"
```

---

### Task 6: README、启动回归与文档收尾

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/specs/2026-07-10-m1b1-block-editor-design.md`（仅后续子阶段状态，可选一行「M1B-2 见独立 spec」）

- [ ] **Step 1: README 在编辑器功能列表增加**

```markdown
- 块左侧手柄拖拽：同级排序与拖拽缩进（子树随移；⌘Z 可撤销）
```

- [ ] **Step 2: 最终验证**

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

Expected: Build complete；`Model checks passed`；`PASS: NotionDIY is visible and frontmost.`

手动冒烟（执行者本地）：

1. 打开样例项目，拖手柄将第二块移到第一块前
2. 偏右拖成子块，保存重开仍在
3. ⌘Z 还原
4. 点文字仍可编辑；拖到自身子块无变化

- [ ] **Step 3: Commit**

```bash
git add README.md docs/superpowers/specs/2026-07-10-m1b1-block-editor-design.md
git commit -m "$(cat <<'EOF'
docs: note M1B-2 block drag in README

EOF
)"
```

---

## Spec Coverage Checklist

| Spec 要求 | Task |
|-----------|------|
| 手柄发起拖拽 | 4 |
| 同级排序 | 1, 5 |
| 偏右成子块 / 偏左提升 | 1, 5 |
| 子树随移 | 现有 `moveBlock` + Task 4 变暗 |
| 禁止拖入自身子孙 | 1 |
| 同位置无版本/撤销 | 1 |
| flush 草稿 | 3 `beginDrag` |
| store 包装 | 2 |
| 插入线 | 4–5 |
| L10n 无障碍 | 4 |
| README / 启动检查 | 6 |

## Self-Review Notes

- 无 TBD；`CGFloat` 若在 Core 失败则改 `Double`（Task 1 已注明）。
- `completeDrag() -> Bool` 在 Task 5 相对 Task 3 有签名升级，执行时以 Task 5 为准改 Controller。
- `BlockDragPayload` 的 `Transferable` 与 `onDrop` UTI 需一致；若 `CodableRepresentation(.plainText)` 不稳定，改为 `ProxyRepresentation` 导出 `uuidString`。
