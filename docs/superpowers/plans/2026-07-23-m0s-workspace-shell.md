# M0-S 工作区简洁壳层 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 系统原生四栏可调工作区（拖宽/显隐/窗口内独占 + UserDefaults 持久化），并修复旧包无 `designs/` 时设计保存失败。

**Architecture:** `WorkspaceLayoutStore` 管显隐/宽度/独占并读写 UserDefaults；`OpenedProjectWorkspaceView` 用 `HSplitView`（普通）或单栏（独占）渲染；`writeDesignDocument` 写前建目录。布局 Store 在 App 目标，无 ModelCheck；目录修复用 Persistence ModelCheck。

**Tech Stack:** SwiftUI `HSplitView` / `.toolbar`、UserDefaults、NotionDIYCore `ProjectPackageWriter`、NotionDIYModelChecks

## Global Constraints

- 四栏都保留能力；禁止全部隐藏（关最后一栏时强制保持或重新打开编辑器）
- 外观：系统原生；去掉工作区额外 `.thinMaterial` 叠层
- 全屏 = 窗口内独占一栏；不做系统绿键全屏、不做 ⌘⇧1…4
- 持久化前缀：`notiondiy.workspaceLayout.`
- `minWidth`：页树/AI ≈ 180，编辑器/预览 ≈ 240
- 无 schema bump
- 验证：`swift build && swift run NotionDIYModelChecks`

## File Structure

| File | Role |
|------|------|
| `Sources/NotionDIYCore/Persistence/ProjectPackageWriter.swift` | design 写入前 createDirectory |
| `Tests/NotionDIYModelChecks/PersistenceChecks.swift` | 旧包无 designs/ 保存 check |
| `Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift` | 布局状态 + UserDefaults |
| `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift` | HSplitView、toolbar、去材质 |
| `Sources/NotionDIY/Localization/L10n.swift` | 栏目菜单文案 |
| `Sources/NotionDIY/App/AppWorkspaceModel.swift`（可选） | flush 失败弹窗附带 reason |
| `README.md` / `docs/superpowers/plans/2026-07-18-remaining-roadmap.md` | 勾选 M0-S |

---

### Task 1: 旧包 designs/ 写入修复

**Files:**
- Modify: `Sources/NotionDIYCore/Persistence/ProjectPackageWriter.swift`（`writeDesignDocument`）
- Modify: `Tests/NotionDIYModelChecks/PersistenceChecks.swift`
- Optional: `Sources/NotionDIY/App/AppWorkspaceModel.swift`（弹窗附带失败原因）

**Interfaces:**
- Produces: `writeDesignDocument` 在目标父目录不存在时仍能成功写入

- [ ] **Step 1: 写失败 check**

在 `runPersistenceChecks()` 中于 `checkDesignDocumentRoundTrip()` 后增加 `try checkDesignSaveCreatesMissingDesignsDirectory()`：

```swift
func checkDesignSaveCreatesMissingDesignsDirectory() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_900)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000901")
    let designID = fixedUUID("00000000-0000-0000-0000-000000000902")
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Legacy No Designs Dir",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000900"),
        homePageID: homeID
    )

    let designsDir = packageURL.appendingPathComponent(
        ProjectPackagePaths.designsDirectoryName,
        isDirectory: true
    )
    if FileManager.default.fileExists(atPath: designsDir.path) {
        try FileManager.default.removeItem(at: designsDir)
    }
    try check(
        !FileManager.default.fileExists(atPath: designsDir.path),
        "Precondition: designs/ must be absent"
    )

    let design = DesignDocument(
        id: designID,
        pageID: homeID,
        name: "Home Screen",
        root: DesignNode(
            id: fixedUUID("00000000-0000-0000-0000-000000000903"),
            type: .frame,
            name: "Screen",
            x: 0, y: 0, width: 390, height: 844,
            children: []
        )
    )
    state.designDocuments[designID] = design
    state.manifest.pages[0].designID = designID

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [],
        dirtyDesignIDs: [designID],
        from: state,
        packageURL: packageURL
    )

    let designURL = ProjectPackagePaths.designURL(designID: designID, in: packageURL)
    try check(
        FileManager.default.fileExists(atPath: designURL.path),
        "Design JSON must be written even when designs/ was missing"
    )
}
```

- [ ] **Step 2: 跑 check 确认失败**

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL — designs/ 缺失导致 writeFailed / No such file or directory

- [ ] **Step 3: 修复 `writeDesignDocument`**

将实现改为与 `writeDatabaseDocument` 对称：

```swift
private static func writeDesignDocument(
    _ document: DesignDocument,
    to packageURL: URL
) throws {
    do {
        let directory = packageURL.appendingPathComponent(
            ProjectPackagePaths.designsDirectoryName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder.projectEncoder.encode(document)
        let destination = ProjectPackagePaths.designURL(designID: document.id, in: packageURL)
        try AtomicFileWriter.write(data, to: destination)
    } catch let error as ProjectPackageError {
        throw error
    } catch {
        throw ProjectPackageError.writeFailed(String(describing: error))
    }
}
```

- [ ] **Step 4: 再跑 checks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 5（可选）: flush 弹窗附带原因**

`AppWorkspaceModel.prepareForProjectSwitch`：若 `session.saveStatus` 为 `.failed(let reason)`，informativeText 改为  
`L10n.tr("flush.switchFailed") + "\n\n" + reason`（或新 L10n 键带 `%@`）。无新行为依赖。

- [ ] **Step 6: Commit**

```bash
git add Sources/NotionDIYCore/Persistence/ProjectPackageWriter.swift \
  Tests/NotionDIYModelChecks/PersistenceChecks.swift \
  Sources/NotionDIY/App/AppWorkspaceModel.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "$(cat <<'EOF'
fix: create designs/ before writing design documents

EOF
)"
```

---

### Task 2: WorkspaceLayoutStore

**Files:**
- Create: `Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Produces:
  - `enum WorkspacePaneID: String, CaseIterable: pageTree, editor, preview, ai`
  - `final class WorkspaceLayoutStore: ObservableObject`
  - `@Published` visibles / widths / `exclusivePane`
  - `func setVisible(_ pane: WorkspacePaneID, _ visible: Bool)`
  - `func toggleExclusive(_ pane: WorkspacePaneID)`
  - `func clearExclusive()`
  - `var isExclusive: Bool { exclusivePane != nil }`
  - defaults 注入：`init(defaults: UserDefaults = .standard)`

- [ ] **Step 1: 实现 Store（含默认与非法回退）**

```swift
import Combine
import Foundation

enum WorkspacePaneID: String, CaseIterable, Identifiable {
    case pageTree, editor, preview, ai
    var id: String { rawValue }
}

@MainActor
final class WorkspaceLayoutStore: ObservableObject {
    static let keyPrefix = "notiondiy.workspaceLayout."
    static let defaultPageTreeWidth: Double = 220
    static let defaultPreviewWidth: Double = 360
    static let defaultAIWidth: Double = 300

    @Published var pageTreeVisible: Bool
    @Published var editorVisible: Bool
    @Published var previewVisible: Bool
    @Published var aiVisible: Bool
    @Published var pageTreeWidth: Double
    @Published var previewWidth: Double
    @Published var aiWidth: Double
    @Published var exclusivePane: WorkspacePaneID?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let p = Self.keyPrefix
        func boolKey(_ name: String, default def: Bool) -> Bool {
            defaults.object(forKey: p + name) == nil ? def : defaults.bool(forKey: p + name)
        }
        func doubleKey(_ name: String, default def: Double) -> Double {
            let value = defaults.double(forKey: p + name)
            return value == 0 && defaults.object(forKey: p + name) == nil ? def : value
        }
        pageTreeVisible = boolKey("pageTreeVisible", default: true)
        editorVisible = boolKey("editorVisible", default: true)
        previewVisible = boolKey("previewVisible", default: true)
        aiVisible = boolKey("aiVisible", default: true)
        pageTreeWidth = doubleKey("pageTreeWidth", default: Self.defaultPageTreeWidth)
        previewWidth = doubleKey("previewWidth", default: Self.defaultPreviewWidth)
        aiWidth = doubleKey("aiWidth", default: Self.defaultAIWidth)
        let exclusiveRaw = defaults.string(forKey: p + "exclusivePane") ?? ""
        exclusivePane = WorkspacePaneID(rawValue: exclusiveRaw)
        sanitize()
    }

    func setVisible(_ pane: WorkspacePaneID, _ visible: Bool) {
        switch pane {
        case .pageTree: pageTreeVisible = visible
        case .editor: editorVisible = visible
        case .preview: previewVisible = visible
        case .ai: aiVisible = visible
        }
        if visibleCount() == 0 {
            editorVisible = true
        }
        persist()
    }

    func toggleExclusive(_ pane: WorkspacePaneID) {
        exclusivePane = (exclusivePane == pane) ? nil : pane
        persist()
    }

    func clearExclusive() {
        exclusivePane = nil
        persist()
    }

    func persistWidths() { persist() }

    private func visibleCount() -> Int {
        [pageTreeVisible, editorVisible, previewVisible, aiVisible].filter { $0 }.count
    }

    private func sanitize() {
        if visibleCount() == 0 { editorVisible = true }
        pageTreeWidth = max(180, pageTreeWidth)
        previewWidth = max(240, previewWidth)
        aiWidth = max(180, aiWidth)
    }

    private func persist() {
        let p = Self.keyPrefix
        defaults.set(pageTreeVisible, forKey: p + "pageTreeVisible")
        defaults.set(editorVisible, forKey: p + "editorVisible")
        defaults.set(previewVisible, forKey: p + "previewVisible")
        defaults.set(aiVisible, forKey: p + "aiVisible")
        defaults.set(pageTreeWidth, forKey: p + "pageTreeWidth")
        defaults.set(previewWidth, forKey: p + "previewWidth")
        defaults.set(aiWidth, forKey: p + "aiWidth")
        defaults.set(exclusivePane?.rawValue ?? "", forKey: p + "exclusivePane")
    }
}
```

键名完整列表：
- `notiondiy.workspaceLayout.pageTreeVisible` / `editorVisible` / `previewVisible` / `aiVisible`
- `notiondiy.workspaceLayout.pageTreeWidth` / `previewWidth` / `aiWidth`
- `notiondiy.workspaceLayout.exclusivePane`

- [ ] **Step 2: L10n 文案（en + zhHans）**

```text
"workspace.panes": "Panes" / "栏目"
"workspace.pane.pageTree": "Page Tree" / "页树"
"workspace.pane.editor": "Editor" / "编辑器"
"workspace.pane.preview": "Design Preview" / "设计预览"
"workspace.pane.ai": "AI Chat" / "AI 对话"
"workspace.exclusive": "Fill Window" / "窗口内独占"
"workspace.exclusiveExit": "Exit Fill Window" / "退出独占"
```

- [ ] **Step 3: 编译**

```bash
swift build
```

Expected: Build complete

- [ ] **Step 4: Commit**

```bash
git add Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift \
  Sources/NotionDIY/Localization/L10n.swift
git commit -m "$(cat <<'EOF'
feat: add workspace layout store with UserDefaults persistence

EOF
)"
```

---

### Task 3: ProjectWorkspaceView — HSplitView + toolbar + 简洁外观

**Files:**
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

**Interfaces:**
- Consumes: `WorkspaceLayoutStore` API from Task 2
- Produces: 打开项目后可拖宽/显隐/独占的工作区壳层

- [ ] **Step 1: 接入 layout store**

在 `OpenedProjectWorkspaceView`：

```swift
@StateObject private var layout = WorkspaceLayoutStore()
```

- [ ] **Step 2: 替换固定 HStack 为 HSplitView / 独占**

删除自定义 `workspaceHeader` + `Divider` 顶栏（改 toolbar）。主体：

```swift
Group {
    if let pane = layout.exclusivePane {
        exclusiveContent(pane)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
        HSplitView {
            if layout.pageTreeVisible {
                PageTreePane(store: store)
                    .frame(minWidth: 180, idealWidth: layout.pageTreeWidth, maxWidth: 480)
            }
            if layout.editorVisible {
                BlockEditorView(store: store)
                    .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
                    .padding(12)
            }
            if layout.previewVisible {
                DesignPreviewPane(store: store, chatStore: chatStore)
                    .frame(minWidth: 240, idealWidth: layout.previewWidth, maxWidth: .infinity)
                    .padding(12)
            }
            if layout.aiVisible {
                AIChatPanel(
                    store: chatStore,
                    pageTitle: store.selectedPageTitle,
                    selectedPageID: store.selectedPageID
                )
                .frame(minWidth: 180, idealWidth: layout.aiWidth, maxWidth: 480)
            }
        }
    }
}
.background(Color(nsColor: .windowBackgroundColor))
```

去掉 `.background(.bar)`、去掉 `workspaceBackground` 的 thinMaterial 叠层。

宽度写回：对各侧栏用 `GeometryReader` 或 `.onChange` 的 preference，在尺寸稳定后：

```swift
layout.pageTreeWidth = newWidth
layout.persistWidths()
```

（避免在 view body 里无节流狂写；可用 0.3s debounce Task，或只在 `onDisappear` / 独占切换前 persist——**最低要求**：菜单改显隐/独占已 persist；拖宽至少在 `onDisappear` 或 debounce 写回。推荐 debounce 300ms。）

- [ ] **Step 3: Toolbar**

```swift
.toolbar {
    ToolbarItemGroup(placement: .navigation) {
        Text(store.projectTitle).font(.headline)
        Text(saveStatusText).foregroundStyle(saveStatusColor)
        if let pageTitle = store.selectedPageTitle {
            Text(pageTitle).foregroundStyle(.secondary)
        }
    }
    ToolbarItem(placement: .primaryAction) {
        Menu(L10n.tr("workspace.panes")) {
            Toggle(L10n.tr("workspace.pane.pageTree"), isOn: bindingVisible(.pageTree))
            Toggle(L10n.tr("workspace.pane.editor"), isOn: bindingVisible(.editor))
            Toggle(L10n.tr("workspace.pane.preview"), isOn: bindingVisible(.preview))
            Toggle(L10n.tr("workspace.pane.ai"), isOn: bindingVisible(.ai))
            Divider()
            ForEach(WorkspacePaneID.allCases) { pane in
                Button(
                    layout.exclusivePane == pane
                        ? L10n.tr("workspace.exclusiveExit")
                        : L10n.tr("workspace.exclusive") + " — " + paneTitle(pane)
                ) {
                    layout.toggleExclusive(pane)
                }
            }
        }
    }
}
```

`bindingVisible` 调用 `layout.setVisible`。

- [ ] **Step 4: 构建与 ModelChecks**

```bash
swift build && swift run NotionDIYModelChecks
```

Expected: PASS

- [ ] **Step 5: 手动冒烟（执行者自检并写入报告）**

1. 打开任意项目：四栏可拖  
2. 菜单隐藏 AI → 三栏；再藏到只剩一栏；尝试再藏 → 仍至少一栏  
3. 预览「窗口内独占」→ 仅预览；退出 → 恢复  
4. 重启 App：显隐/宽度/独占恢复  
5. 旧包 `test001.notdiy`：创建/保存设计后关窗不再因 designs/ 失败  

- [ ] **Step 6: Commit**

```bash
git add Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift
git commit -m "$(cat <<'EOF'
feat: native split workspace with hide and fill-window panes

EOF
)"
```

---

### Task 4: 文档勾选 M0-S

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/plans/2026-07-18-remaining-roadmap.md`
- Ensure tracked: `docs/superpowers/specs/2026-07-23-m0s-workspace-shell-design.md`、本 plan

- [ ] **Step 1: README**

功能列表增加：

```markdown
- **M0-S**：工作区简洁壳层（HSplitView 四栏拖宽/显隐/窗口内独占；UserDefaults 持久化；旧包 designs/ 写入修复）
```

文档区增加 design + plan 链接。

- [ ] **Step 2: remaining-roadmap**

```markdown
| M0-S ✅ | 工作区简洁壳层 | HSplitView；显隐/独占/宽度持久化；designs/ 建目录 |
```

- [ ] **Step 3: Commit**

```bash
git add README.md \
  docs/superpowers/plans/2026-07-18-remaining-roadmap.md \
  docs/superpowers/specs/2026-07-23-m0s-workspace-shell-design.md \
  docs/superpowers/plans/2026-07-23-m0s-workspace-shell.md
git commit -m "$(cat <<'EOF'
docs: mark M0-S workspace shell complete

EOF
)"
```

---

## Self-Review

1. **Spec coverage:** 布局 Store ✅；HSplitView/外观/toolbar ✅；独占 ✅；持久化 ✅；designs/ 修复 + check ✅；文档 ✅；快捷键/系统全屏明确不做 ✅  
2. **Placeholder scan:** 无 TBD；Store init/persist 已写全  
3. **Type consistency:** `WorkspacePaneID` / `WorkspaceLayoutStore` 命名在 Task 2–3 一致
