# M1B-1 Block Editor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把中央只读块预览升级为可编辑块编辑器：支持文字编辑、Enter/Backspace、Tab 缩进、斜杠菜单与统一文档撤销。

**Architecture:** SwiftUI 每块一个输入控件；`BlockEditorController` 解释按键与草稿防抖；所有持久变更通过现有 `BlockCommands` 进入 `PageUndoEntry` 撤销栈，再由 `ProjectAutosaveController` 落盘。

**Tech Stack:** Swift 6、SwiftUI、AppKit 焦点辅助（按需）、NotionDIYCore `BlockCommands`、可执行 `NotionDIYModelChecks`

---

## Scope

本计划只实现已批准的 M1B-1：

- 可编辑块列表与焦点管理
- Enter / Backspace 合并删除
- Tab / Shift-Tab 缩进
- 斜杠菜单（全部现有块类型）
- 文字防抖提交 + 统一 ⌘Z
- 中英文斜杠名称

不做：拖拽手柄、富文本 spans、@提及、搜索、真实 AI 生成块。

## File Map

- Create: `Sources/NotionDIYCore/Domain/BlockEditorActions.swift` — 纯领域辅助：合并文本、缩进目标计算、斜杠类型目录
- Modify: `Sources/NotionDIYCore/Domain/BlockCommands.swift` — 按需增加 `replaceBlockContentKeepingChildren` / `mergeWithPreviousBlock` 原子命令
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift`
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift`
- Create: `Sources/NotionDIY/Features/Editor/SlashCommandMenu.swift`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` — 暴露块编辑命令包装
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift` — 中央区改用 `BlockEditorView`
- Keep: `BlockStructurePreview.swift` — 可保留给问题页诊断复用，或抽公共诊断组件
- Modify: `Sources/NotionDIY/Localization/L10n.swift` — 斜杠与编辑器文案
- Create: `Tests/NotionDIYModelChecks/BlockEditorChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`
- Modify: `README.md`

---

### Task 1: 斜杠类型目录与缩进/合并纯函数

**Files:**
- Create: `Sources/NotionDIYCore/Domain/BlockEditorActions.swift`
- Test: `Tests/NotionDIYModelChecks/BlockEditorChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

- [ ] **Step 1: 写失败检查**

```swift
func checkSlashCatalogContainsAllBlockKinds() {
    let kinds = SlashCatalog.all.map(\.kind)
    precondition(kinds.contains(.paragraph))
    precondition(kinds.contains(.heading1))
    precondition(kinds.contains(.heading2))
    precondition(kinds.contains(.heading3))
    precondition(kinds.contains(.bulleted))
    precondition(kinds.contains(.numbered))
    precondition(kinds.contains(.task))
    precondition(kinds.contains(.quote))
    precondition(kinds.contains(.code))
    precondition(kinds.contains(.designTask))
    precondition(kinds.contains(.prototypeReference))
}

func checkIndentTargetUsesPreviousSibling() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000401")!
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000402")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000403")!
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: .distantPast, updatedAt: .distantPast),
        Block(id: b, content: .paragraph(text: "B"), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    let target = BlockEditorActions.indentTarget(for: b, in: blocks)
    precondition(target?.newParentID == a)
    precondition(target?.newPosition == 0)
}
```

- [ ] **Step 2: 运行确认失败**

```bash
swift run NotionDIYModelChecks
```

Expected: `SlashCatalog` / `BlockEditorActions` 未定义。

- [ ] **Step 3: 实现**

`BlockEditorActions.swift` 提供：

```swift
public enum SlashBlockKind: String, Sendable, CaseIterable { ... }

public struct SlashCatalogItem: Sendable, Equatable {
    public var kind: SlashBlockKind
    public var titleKey: String
    public var aliases: [String]
}

public enum SlashCatalog {
    public static let all: [SlashCatalogItem]
    public static func filtered(query: String, languageCode: String) -> [SlashCatalogItem]
}

public enum BlockEditorActions {
    public static func indentTarget(for blockID: UUID, in blocks: [Block]) -> (newParentID: UUID, newPosition: Int)?
    public static func outdentTarget(for blockID: UUID, in blocks: [Block]) -> (newParentID: UUID?, newPosition: Int)?
    public static func mergeText(_ left: String, with right: String) -> String
    public static func content(for kind: SlashBlockKind, text: String, prototypeID: UUID = UUID()) -> BlockContent
}
```

- [ ] **Step 4: 运行通过并提交**

```bash
swift run NotionDIYModelChecks
git add Sources/NotionDIYCore/Domain/BlockEditorActions.swift Tests/NotionDIYModelChecks/BlockEditorChecks.swift Tests/NotionDIYModelChecks/main.swift
git commit -m "$(cat <<'EOF'
feat(core): add block editor action helpers

Provide slash catalog, indent targets, and content mapping so the editor UI can stay thin.
EOF
)"
```

---

### Task 2: 原子合并与类型替换命令

**Files:**
- Modify: `Sources/NotionDIYCore/Domain/BlockCommands.swift`
- Modify: `Sources/NotionDIYCore/Domain/BlockModels.swift`（若需小辅助）
- Test: `Tests/NotionDIYModelChecks/BlockEditorChecks.swift`

- [ ] **Step 1: 写失败检查**

```swift
func checkMergeWithPreviousBlockIsAtomicForUndo() {
    var state = ProjectState.sampleWithTwoParagraphs()
    let pageID = state.homePageIDForChecks
    let secondID = state.pageDocuments[pageID]!.blocks[1].id

    let merge = BlockCommands.mergeWithPreviousBlock(pageID: pageID, blockID: secondID, in: &state)
    precondition(merge.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.count == 1)
    precondition(state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: "HelloWorld"))

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    precondition(undo.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.count == 2)
}
```

- [ ] **Step 2: 运行确认失败**

- [ ] **Step 3: 实现**

在 `BlockCommands` 增加：

```swift
public static func mergeWithPreviousBlock(pageID:blockID:now:in:) -> CommandResult
public static func convertBlockType(pageID:blockID:kind:preservedText:now:in:) -> CommandResult
```

要求：

- 只压一次 `pushUndoSnapshot()`
- 保留 children
- `convertBlockType` 使用 `BlockEditorActions.content(for:text:)`
- 原型引用转换时 `isResolved: false`

- [ ] **Step 4: 运行通过并提交**

```bash
git commit -m "$(cat <<'EOF'
feat(core): add atomic block merge and type conversion

Make backspace-merge and slash conversion undoable as single document actions.
EOF
)"
```

---

### Task 3: Store 暴露块编辑 API

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`

- [ ] **Step 1: 增加包装方法**

```swift
func applyBlockCommand(_ mutate: (inout ProjectState) -> CommandResult)
func insertParagraph(after blockID: UUID)
func deleteBlock(_ blockID: UUID)
func mergeWithPrevious(_ blockID: UUID)
func indentBlock(_ blockID: UUID)
func outdentBlock(_ blockID: UUID)
func convertBlock(_ blockID: UUID, to kind: SlashBlockKind)
func updateBlockText(_ blockID: UUID, text: String)
func toggleTask(_ blockID: UUID)
func undoBlockChange()
func redoBlockChange() // 若本轮不做重做，提供 no-op 并在 README 说明
```

每个方法：flush 由 controller 负责；这里只 `mutate state` → `markDirty` → `scheduleSave` → `objectWillChange`.

- [ ] **Step 2: `swift build` 通过**

- [ ] **Step 3: 提交**

```bash
git commit -m "$(cat <<'EOF'
feat(workspace): expose block editing commands on the store

Give the editor a single MainActor API over BlockCommands and autosave.
EOF
)"
```

---

### Task 4: BlockEditorController

**Files:**
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorController.swift`
- Test: `Tests/NotionDIYModelChecks/BlockEditorChecks.swift`（对可测纯逻辑）或轻量 controller 行为通过领域检查覆盖

- [ ] **Step 1: 实现控制器**

```swift
@MainActor
final class BlockEditorController: ObservableObject {
    @Published var focusedBlockID: UUID?
    @Published var draftText: [UUID: String] = [:]
    @Published var slash: SlashMenuState?

    weak var store: ProjectWorkspaceStore?
    private var textCommitTask: Task<Void, Never>?

    func text(for block: Block) -> String
    func setText(_ text: String, for blockID: UUID)
    func flushDraft(for blockID: UUID?)
    func handleReturn(blockID: UUID)
    func handleBackspace(blockID: UUID, cursorAtStart: Bool, isEmpty: Bool)
    func handleTab(blockID: UUID, shift: Bool)
    func beginSlash(blockID: UUID)
    func updateSlashFilter(_ query: String)
    func confirmSlashSelection()
    func cancelSlash()
    func undo()
}
```

文字防抖：300ms。结构命令前先 `flushDraft`.

- [ ] **Step 2: 增加检查覆盖 flush-before-structure**

可用纯函数测试“草稿文本 + convert”的预期最终 content；controller 本身以手工验证为主。

- [ ] **Step 3: 提交**

```bash
git commit -m "$(cat <<'EOF'
feat(editor): add block editor controller for drafts and key actions

Centralize focus, slash state, and debounced text commits before wiring the SwiftUI rows.
EOF
)"
```

---

### Task 5: SlashCommandMenu 与本地化

**Files:**
- Create: `Sources/NotionDIY/Features/Editor/SlashCommandMenu.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

- [ ] **Step 1: 增加 L10n 键**

为每个斜杠项增加 `slash.paragraph`、`slash.heading1`… 中英文。

- [ ] **Step 2: 实现菜单视图**

```swift
struct SlashCommandMenu: View {
    let items: [SlashCatalogItem]
    let selectedIndex: Int
    let onSelect: (Int) -> Void
}
```

浮层锚定在当前块下方，最多显示 8 项，可滚动。

- [ ] **Step 3: `swift build` 通过并提交**

```bash
git commit -m "$(cat <<'EOF'
feat(editor): add localized slash command menu

List all existing block kinds with Chinese and English titles for quick insertion.
EOF
)"
```

---

### Task 6: BlockEditorRow 与 BlockEditorView

**Files:**
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorRow.swift`
- Create: `Sources/NotionDIY/Features/Editor/BlockEditorView.swift`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

- [ ] **Step 1: 实现 Row**

- 类型徽章
- `TextField`（单行标题）或 `TextEditor`（多行段落/代码）
- 任务勾选框
- 焦点时高亮边框
- 拦截关键按键：可用 `onKeyPress`（macOS 15+）处理 Tab/Enter/Backspace；`/` 通过文本变化检测

- [ ] **Step 2: 实现 EditorView**

- 页面标题
- 递归/扁平化渲染（推荐扁平化带 depth，便于 LazyVStack 性能）
- 空状态按钮创建首段
- 问题页继续显示诊断（复用 preview 诊断 UI）
- 叠加 `SlashCommandMenu`

- [ ] **Step 3: 接入工作区中央栏**

替换 `BlockStructurePreview(...)` 为：

```swift
BlockEditorView(store: store)
```

- [ ] **Step 4: `swift build` 通过并提交**

```bash
git commit -m "$(cat <<'EOF'
feat(editor): replace read-only preview with editable block list

Wire per-block inputs, focus highlighting, and slash insertion into the main workspace.
EOF
)"
```

---

### Task 7: 撤销菜单与最终回归

**Files:**
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift`
- Modify: `README.md`
- Verify: checks + launch

- [ ] **Step 1: 菜单**

在 Edit 菜单或自定义 CommandGroup 增加：

```swift
Button(L10n.tr("menu.undo")) { /* focused editor undo */ }
    .keyboardShortcut("z")
```

若系统 Edit 菜单冲突，使用 `CommandGroup(replacing: .undoRedo)` 并接到 `BlockEditorController`（通过 FocusedValue）。

- [ ] **Step 2: README**

补充 M1B-1：可编辑块、斜杠、Tab 缩进、统一撤销；明确不做拖拽/富文本/@。

- [ ] **Step 3: 完整验证**

```bash
swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh
```

手工：

- 编辑默认首页文字，等待保存
- `/` 插入标题与任务
- Tab 缩进后重开项目保持
- 空块 Backspace 删除
- ⌘Z 恢复

- [ ] **Step 4: 提交并推送**

```bash
git commit -m "$(cat <<'EOF'
feat(app): document M1B-1 editor and wire undo shortcut

Finish the first editable block milestone with verification notes and undo access.
EOF
)"
git push
```

---

## Final Checklist

- [ ] 全部现有块类型可经斜杠插入
- [ ] Enter/Backspace/Tab/Shift-Tab 行为符合设计
- [ ] 文字防抖提交与结构命令前 flush
- [ ] 合并与类型转换一次 ⌘Z 可回退
- [ ] 自动保存与关闭 flush 仍有效
- [ ] 中英文斜杠名称正确
- [ ] 启动检查仍通过

## Follow-ups

- M1B-2 拖拽
- M1B-3 富文本 spans
- M1B-4 @提及
- M1B-5 搜索
