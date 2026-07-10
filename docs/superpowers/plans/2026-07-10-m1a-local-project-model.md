# M1A Local Project Model Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让用户能够在自选位置创建、保存和重新打开 `.notdiy` 项目，并通过原生页面树管理页面、回收站和真实嵌套块结构。

**Architecture:** `NotionDIYCore` 提供可编码的项目、页面、块、领域命令和项目包持久化；应用层使用 `ProjectWorkspaceStore` 协调系统文件面板、项目会话和保存状态；SwiftUI 页面树与只读块预览只消费领域快照，不直接访问文件系统。

**Tech Stack:** Swift 6、SwiftUI、AppKit、Foundation Codable、Swift Concurrency、Swift Package Manager、可执行 Model Checks

---

## File Map

### Core domain

- Create: `Sources/NotionDIYCore/Domain/ProjectModels.swift` — manifest、页面索引、回收站和项目快照。
- Create: `Sources/NotionDIYCore/Domain/BlockModels.swift` — 八类块内容、递归块树和页面文档。
- Create: `Sources/NotionDIYCore/Domain/ProjectCommands.swift` — 页面创建、重命名、移动、删除和恢复。
- Create: `Sources/NotionDIYCore/Domain/BlockCommands.swift` — 嵌套块插入、移动、更新、删除和恢复。

### Persistence

- Create: `Sources/NotionDIYCore/Persistence/ProjectPackageStore.swift` — `.notdiy` 创建、读取、校验和原子保存。
- Create: `Sources/NotionDIYCore/Persistence/ProjectSession.swift` — dirty 状态、500ms 防抖保存和 flush。

### App and features

- Create: `Sources/NotionDIY/App/WorkspaceRootView.swift` — 未打开项目与已打开项目的根路由。
- Create: `Sources/NotionDIY/App/ProjectCloseGuard.swift` — 关闭窗口与退出应用前 flush，失败时阻止静默关闭。
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift` — 注入 workspace store 和新建/打开命令。
- Create: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift` — 文件面板、项目会话和 UI 状态。
- Create: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift` — M1A 三栏工作区。
- Create: `Sources/NotionDIY/Features/Pages/PageTreeSidebar.swift` — 页面树、回收站和页面命令。
- Create: `Sources/NotionDIY/Features/Pages/BlockStructurePreview.swift` — 递归只读块预览。
- Create: `Sources/NotionDIY/Features/Pages/PageMetadataPane.swift` — 页面和保存信息。

### Checks and docs

- Create: `Tests/NotionDIYModelChecks/CheckSupport.swift` — 可复用断言与固定 UUID。
- Create: `Tests/NotionDIYModelChecks/ProjectModelChecks.swift` — 编码、树约束和领域命令检查。
- Create: `Tests/NotionDIYModelChecks/ProjectPackageChecks.swift` — 临时项目包和原子保存检查。
- Modify: `Tests/NotionDIYModelChecks/main.swift` — 执行新增检查。
- Modify: `README.md` — 添加本地项目工作流和项目包格式。

## Task 1: 建立可编码的项目与块模型

**Files:**
- Create: `Sources/NotionDIYCore/Domain/ProjectModels.swift`
- Create: `Sources/NotionDIYCore/Domain/BlockModels.swift`
- Create: `Tests/NotionDIYModelChecks/CheckSupport.swift`
- Create: `Tests/NotionDIYModelChecks/ProjectModelChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

- [ ] **Step 1: 创建检查辅助**

```swift
import Foundation

func check(
    _ condition: @autoclosure () -> Bool,
    _ message: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    precondition(condition(), message, file: file, line: line)
}

func fixedUUID(_ suffix: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", suffix))!
}
```

- [ ] **Step 2: 先写模型往返失败检查**

在 `ProjectModelChecks.swift` 定义 `runProjectModelChecks()`，引用尚不存在的 `ProjectManifest`、`PageDocument`、`Block` 和八类 `BlockContent`，检查：

```swift
func runProjectModelChecks() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let pageID = fixedUUID(2)
    let blocks = [
        Block(id: fixedUUID(10), content: .paragraph("Overview"), createdAt: now, updatedAt: now),
        Block(
            id: fixedUUID(11),
            content: .task(text: "Generate screens", isCompleted: false),
            children: [
                Block(id: fixedUUID(12), content: .quote("Nested"), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        ),
        Block(id: fixedUUID(13), content: .heading(level: .one, text: "Heading"), createdAt: now, updatedAt: now),
        Block(id: fixedUUID(14), content: .bulletedListItem("Bullet"), createdAt: now, updatedAt: now),
        Block(id: fixedUUID(15), content: .numberedListItem("Number"), createdAt: now, updatedAt: now),
        Block(id: fixedUUID(16), content: .code(language: "swift", text: "let value = 1"), createdAt: now, updatedAt: now),
        Block(id: fixedUUID(17), content: .designTask("Create a dashboard"), createdAt: now, updatedAt: now),
        Block(id: fixedUUID(18), content: .prototypeReference(designDocumentID: fixedUUID(30)), createdAt: now, updatedAt: now)
    ]
    let document = PageDocument(pageID: pageID, contentVersion: 1, blocks: blocks)
    let encoded = try JSONEncoder.projectEncoder.encode(document)
    let decoded = try JSONDecoder.projectDecoder.decode(PageDocument.self, from: encoded)

    check(decoded == document, "Page documents should round-trip")
    check(decoded.blocks[1].children.first?.content == .quote("Nested"), "Nested blocks should retain content")
    check(Set(decoded.flattenedBlocks.map(\.id)).count == decoded.flattenedBlocks.count, "Block IDs should be unique")
}
```

在 `main.swift` 末尾调用：

```swift
try runProjectModelChecks()
```

- [ ] **Step 3: 运行检查确认编译失败**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL，报告 `cannot find 'Block' in scope` 或等价缺失类型错误。

- [ ] **Step 4: 实现模型**

`ProjectModels.swift` 提供：

```swift
import Foundation

public struct ProjectManifest: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: UUID
    public var title: String
    public let createdAt: Date
    public var updatedAt: Date
    public var pages: [PageRecord]
    public var trash: [TrashedPageRecord]
}

public struct PageRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var parentID: UUID?
    public var position: Int
    public let createdAt: Date
    public var updatedAt: Date
}

public struct TrashedPageRecord: Codable, Identifiable, Equatable, Sendable {
    public var page: PageRecord
    public var originalParentID: UUID?
    public var originalPosition: Int
    public let deletedAt: Date
    public var id: UUID { page.id }
}

public struct ProjectSnapshot: Equatable, Sendable {
    public var manifest: ProjectManifest
    public var pages: [UUID: PageDocument]
    public var trashedPages: [UUID: PageDocument]
}
```

所有类型提供完整 public initializer；`PageDocument` 的 `schemaVersion` 默认为当前版本，`undoStack` 默认为空数组。

`BlockModels.swift` 提供：

```swift
import Foundation

public enum HeadingLevel: Int, Codable, Equatable, Sendable {
    case one = 1
    case two = 2
    case three = 3
}

public enum BlockContent: Codable, Equatable, Sendable {
    case paragraph(String)
    case heading(level: HeadingLevel, text: String)
    case bulletedListItem(String)
    case numberedListItem(String)
    case task(text: String, isCompleted: Bool)
    case quote(String)
    case code(language: String?, text: String)
    case designTask(String)
    case prototypeReference(designDocumentID: UUID)
}

public struct Block: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var content: BlockContent
    public var children: [Block]
    public let createdAt: Date
    public var updatedAt: Date
}

public enum BlockHistoryEntry: Codable, Equatable, Sendable {
    case inserted(blockID: UUID)
    case deleted(block: Block, parentID: UUID?, position: Int)
    case moved(blockID: UUID, previousParentID: UUID?, previousPosition: Int)
    case updated(blockID: UUID, previousContent: BlockContent)
}

public struct PageDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let pageID: UUID
    public var contentVersion: Int
    public var blocks: [Block]
    public var undoStack: [BlockHistoryEntry]
}
```

`PageDocument.flattenedBlocks` 使用深度优先遍历。块命令把逆向信息追加到 `undoStack`，该数组随页面文件持久化；M1A 不保存任意时间点快照。JSON encoder/decoder 使用 ISO-8601 日期、prettyPrinted、sortedKeys。

- [ ] **Step 5: 运行模型检查**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`。

- [ ] **Step 6: 提交 Task 1**

```bash
git add Sources/NotionDIYCore/Domain Tests/NotionDIYModelChecks
git commit -m "feat: define local project and block models"
```

## Task 2: 实现页面树和递归块命令

**Files:**
- Create: `Sources/NotionDIYCore/Domain/ProjectCommands.swift`
- Create: `Sources/NotionDIYCore/Domain/BlockCommands.swift`
- Modify: `Tests/NotionDIYModelChecks/ProjectModelChecks.swift`

- [ ] **Step 1: 添加失败检查**

检查以下行为：

- 页面移动到自身或后代下抛出 `.pageCycle`。
- 创建、重命名、同级移动后 position 连续。
- 删除父页面时整棵子树进入 trash。
- 恢复父页面时恢复整棵子树。
- 原父级缺失时恢复到根级末尾。
- 重复块 ID 抛出 `.duplicateBlockID`。
- 嵌套块移动保留子树。
- 删除块后 `RestoreBlock` 恢复原父级和位置。

核心断言示例：

```swift
var project = ProjectAggregate.sample(now: now)
try project.movePage(id: childID, toParent: grandchildID, position: 0, now: now)
```

Expected: 上述调用抛出 `ProjectDomainError.pageCycle`。

- [ ] **Step 2: 运行确认失败**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL，缺少 `ProjectAggregate` 或命令方法。

- [ ] **Step 3: 实现领域聚合与错误**

`ProjectCommands.swift` 定义：

```swift
public enum ProjectDomainError: Error, Equatable, Sendable {
    case pageNotFound(UUID)
    case parentNotFound(UUID)
    case pageCycle
    case invalidPosition
    case emptyTitle
    case duplicatePageID(UUID)
    case blockNotFound(UUID)
    case duplicateBlockID(UUID)
    case schemaUnsupported(found: Int, supported: Int)
}

public enum PageCommand: Equatable, Sendable {
    case create(id: UUID, title: String, parentID: UUID?, position: Int, now: Date)
    case rename(id: UUID, title: String, now: Date)
    case move(id: UUID, parentID: UUID?, position: Int, now: Date)
    case trash(id: UUID, now: Date)
    case restore(id: UUID, now: Date)
}

public struct ProjectCommandResult: Equatable, Sendable {
    public var inverse: PageCommand?
    public var manifestDirty: Bool
    public var dirtyPageIDs: Set<UUID>
    public var dirtyTrashIDs: Set<UUID>
}

public struct ProjectAggregate: Equatable, Sendable {
    public var snapshot: ProjectSnapshot

    public mutating func apply(_ command: PageCommand) throws -> ProjectCommandResult
    public mutating func createPage(id: UUID, title: String, parentID: UUID?, position: Int, now: Date) throws
    public mutating func renamePage(id: UUID, title: String, now: Date) throws
    public mutating func movePage(id: UUID, toParent parentID: UUID?, position: Int, now: Date) throws
    public mutating func trashPage(id: UUID, now: Date) throws
    public mutating func restorePage(id: UUID, now: Date) throws
}
```

每个命令调用私有 `normalizePositions(parentID:)`。移动前沿父链检查循环。trash/restore 使用待处理 ID 集合，先完成所有验证，再一次性修改 snapshot。

- [ ] **Step 4: 实现块命令**

`BlockCommands.swift` 定义：

```swift
public struct DeletedBlock: Equatable, Sendable {
    public let block: Block
    public let parentID: UUID?
    public let position: Int
}

public enum BlockCommand: Equatable, Sendable {
    case insert(block: Block, parentID: UUID?, position: Int)
    case move(id: UUID, parentID: UUID?, position: Int, now: Date)
    case update(id: UUID, content: BlockContent, now: Date)
    case delete(id: UUID)
    case restore(DeletedBlock)
}

public extension PageDocument {
    mutating func apply(_ command: BlockCommand) throws
    mutating func insertBlock(_ block: Block, parentID: UUID?, position: Int) throws
    mutating func moveBlock(id: UUID, parentID: UUID?, position: Int, now: Date) throws
    mutating func updateBlock(id: UUID, content: BlockContent, now: Date) throws
    mutating func deleteBlock(id: UUID) throws -> DeletedBlock
    mutating func restoreBlock(_ deleted: DeletedBlock) throws
}
```

通过递归 helper 返回父数组路径；先验证目标和重复 ID，再修改副本，成功后递增 `contentVersion` 并把对应 `BlockHistoryEntry` 追加到持久化撤销栈。`ProjectAggregate.apply` 返回逆命令与精确 dirty 文件集合；创建的逆命令为 trash，删除的逆命令为 restore。只有无法形成安全逆操作时 inverse 才为 nil。

- [ ] **Step 5: 运行检查**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`。

- [ ] **Step 6: 提交 Task 2**

```bash
git add Sources/NotionDIYCore/Domain Tests/NotionDIYModelChecks/ProjectModelChecks.swift
git commit -m "feat: add page tree and nested block commands"
```

## Task 3: 实现透明项目包持久化

> M1A 采用整页 blocks 快照 undo（上限 20），而非细粒度 `BlockHistoryEntry`。

**Files:**
- Create: `Sources/NotionDIYCore/Persistence/ProjectPackageStore.swift`
- Create: `Tests/NotionDIYModelChecks/ProjectPackageChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

- [ ] **Step 1: 写临时目录失败检查**

`runProjectPackageChecks()` 使用 `FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`，通过 `defer` 清理。检查：

- `createProject` 创建 `project.json`、`pages/`、`trash/`、`assets/` 和默认首页。
- `loadProject` 与创建快照一致。
- 保存一个页面后其他页面文件的 modification date 不变。
- 损坏单页后 load 返回可用 manifest、健康页面及该页诊断。
- 高 schema 版本抛出 `.unsupportedSchema`。
- 临时文件不被识别为正式页面。

- [ ] **Step 2: 运行确认失败**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL，缺少 `ProjectPackageStore`。

- [ ] **Step 3: 实现存储 API**

```swift
public struct ProjectLoadResult: Sendable {
    public var snapshot: ProjectSnapshot
    public var pageIssues: [UUID: ProjectPackageError]
}

public enum ProjectPackageError: Error, Equatable, Sendable {
    case invalidPackage
    case manifestMissing
    case decodingFailed(String)
    case unsupportedSchema(found: Int, supported: Int)
    case pageMissing(UUID)
    case pageIDMismatch(UUID)
    case writeFailed(String)
}

public protocol ProjectPackagePersisting: Sendable {
    func save(
        snapshot: ProjectSnapshot,
        at packageURL: URL,
        manifestDirty: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyTrashIDs: Set<UUID>
    ) async throws
}

public actor ProjectPackageStore {
    public init(fileManager: FileManager = .default)

    public func createProject(at packageURL: URL, title: String, projectID: UUID, pageID: UUID, now: Date) throws -> ProjectSnapshot
    public func loadProject(at packageURL: URL) throws -> ProjectLoadResult
    public func save(
        snapshot: ProjectSnapshot,
        at packageURL: URL,
        manifestDirty: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyTrashIDs: Set<UUID>
    ) throws
}

extension ProjectPackageStore: ProjectPackagePersisting {}
```

创建时先写同父目录的隐藏临时包，再移动到目标。JSON 文件通过同目录临时文件写入并 `replaceItemAt`；新文件使用 move。读取严格校验文件名、ID 和 schema。

- [ ] **Step 4: 实现页面与回收站移动顺序**

保存时：

1. 先把进入 trash 的页面文件从 `pages/` 移动到 `trash/`。
2. 再把恢复页面从 `trash/` 移回 `pages/`。
3. 写入 dirty 页面内容。
4. 最后原子替换 `project.json`。

任一步失败时不写 manifest，下一次 load 通过 manifest 识别孤立文件并报告，不静默删除。

- [ ] **Step 5: 运行检查**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`。

- [ ] **Step 6: 提交 Task 3**

```bash
git add Sources/NotionDIYCore/Persistence Tests/NotionDIYModelChecks
git commit -m "feat: persist transparent notion diy project packages"
```

## Task 4: 实现防抖自动保存会话

**Files:**
- Create: `Sources/NotionDIYCore/Persistence/ProjectSession.swift`
- Modify: `Tests/NotionDIYModelChecks/ProjectPackageChecks.swift`

- [ ] **Step 1: 添加保存会话失败检查**

检查：

- 20ms 测试防抖内连续三次重命名只执行一批保存。
- 保存期间再修改会触发第二批保存。
- `flush()` 等待 dirty 集合清空。
- 保存失败保留 dirty 状态和错误。
- 旧 contentVersion 不覆盖新页面。

为检查提供 `ProjectPackagePersisting` 协议和记录调用的 actor fake。

- [ ] **Step 2: 运行确认失败**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: FAIL，缺少 `ProjectSession`。

- [ ] **Step 3: 实现会话**

```swift
public enum ProjectSaveState: Equatable, Sendable {
    case saved
    case saving
    case failed(String)
}

public actor ProjectSession {
    public init(
        packageURL: URL,
        snapshot: ProjectSnapshot,
        store: any ProjectPackagePersisting,
        autosaveDelay: Duration = .milliseconds(500)
    )

    public func currentSnapshot() -> ProjectSnapshot
    public func saveState() -> ProjectSaveState
    public func applyPageCommand(_ command: PageCommand) async throws
    public func applyBlockCommand(_ command: BlockCommand, pageID: UUID) async throws
    public func flush() async throws
}
```

Session 使用 generation counter 防止旧保存完成后错误清空新 dirty 集合。防抖 Task 取消只取消等待，不取消已经开始的文件写入。

- [ ] **Step 4: 运行检查**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`。

- [ ] **Step 5: 提交 Task 4**

```bash
git add Sources/NotionDIYCore/Persistence Tests/NotionDIYModelChecks/ProjectPackageChecks.swift
git commit -m "feat: autosave local project sessions safely"
```

## Task 5: 接入项目创建、打开与根工作区

**Files:**
- Create: `Sources/NotionDIY/App/WorkspaceRootView.swift`
- Create: `Sources/NotionDIY/App/ProjectCloseGuard.swift`
- Modify: `Sources/NotionDIY/App/NotionDIYApp.swift`
- Create: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceStore.swift`
- Create: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

- [ ] **Step 1: 先建立 store 状态转换检查**

由于当前环境不可靠提供 XCTest，在 `ProjectWorkspaceStore` 中把文件面板隔离为：

```swift
protocol ProjectLocationChoosing {
    @MainActor func chooseNewProjectLocation() -> URL?
    @MainActor func chooseExistingProjectLocation() -> URL?
}
```

为 model-check target 不引入 App target。将纯状态转换放在 Core 的 `ProjectOpenState` 并增加检查：idle → loading → open / failed。

- [ ] **Step 2: 实现 workspace store**

```swift
@MainActor
final class ProjectWorkspaceStore: ObservableObject {
    @Published private(set) var project: ProjectSnapshot?
    @Published private(set) var selectedPageID: UUID?
    @Published private(set) var saveState: ProjectSaveState = .saved
    @Published private(set) var pageIssues: [UUID: String] = [:]
    @Published var presentedError: String?

    func createProject()
    func openProject()
    func selectPage(_ id: UUID)
    func createPage(parentID: UUID?)
    func renamePage(id: UUID, title: String)
    func movePage(id: UUID, parentID: UUID?, position: Int)
    func trashPage(id: UUID)
    func restorePage(id: UUID)
    func flush() async throws
}
```

系统 chooser 使用 `NSSavePanel`/`NSOpenPanel`，要求目录名以 `.notdiy` 结尾。取消不显示错误。

- [ ] **Step 3: 实现根路由**

无项目时 `WorkspaceRootView` 显示产品名、“新建项目”“打开项目”和最近项目说明。打开项目后显示 `ProjectWorkspaceView`。

`NotionDIYApp`：

```swift
@StateObject private var workspaceStore = ProjectWorkspaceStore()
```

WindowGroup 中改为 `WorkspaceRootView().environmentObject(workspaceStore)`，保留 `AppActivationView`。替换 New Prototype 命令为 New Project，并添加 Open Project。

- [ ] **Step 4: 接入关闭前 flush**

`ProjectCloseGuard` 使用 `NSViewRepresentable` 捕获所属窗口，并安装保留原 delegate 的代理。代理实现：

```swift
@MainActor
protocol ProjectClosing: AnyObject {
    func prepareToClose() async -> ProjectCloseDecision
}

enum ProjectCloseDecision {
    case close
    case retry
    case saveCopy
    case cancel
}
```

首次 `windowShouldClose` 返回 false 并启动 `workspaceStore.flush()`；成功后设置 `allowNextClose = true` 并再次调用 `performClose(nil)`。失败时显示 `NSAlert` 的“重试”“另存副本”“取消关闭”。另存副本通过新的保存面板把当前完整 snapshot 写到新 `.notdiy`，成功后允许关闭。应用退出通过 `NSApplicationDelegate.applicationShouldTerminate` 返回 `.terminateLater` 并复用相同流程；完成后调用 `reply(toApplicationShouldTerminate:)`。不得提供“丢弃更改”。

- [ ] **Step 5: 构建**

Run:

```bash
swift build
```

Expected: `Build complete!`。

- [ ] **Step 6: 提交 Task 5**

```bash
git add Sources/NotionDIY/App Sources/NotionDIY/Features/Workspace Sources/NotionDIYCore
git commit -m "feat: create and open local projects"
```

## Task 6: 实现页面树、回收站与块结构预览

**Files:**
- Create: `Sources/NotionDIY/Features/Pages/PageTreeSidebar.swift`
- Create: `Sources/NotionDIY/Features/Pages/BlockStructurePreview.swift`
- Create: `Sources/NotionDIY/Features/Pages/PageMetadataPane.swift`
- Modify: `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift`

- [ ] **Step 1: 实现页面树投影**

新增纯值 `PageTreeNode`，由 flat `PageRecord` 递归生成。缺失 parent 的节点放在根级并带 warning。按 position 排序，相同 position 用 UUID 字符串保证确定性。

- [ ] **Step 2: 实现原生侧栏**

使用 `List(selection:)` + `OutlineGroup`：

- 工具栏加号创建根页面。
- 上下文菜单创建子页面、重命名、移入回收站。
- `onMove`/drop destination 调用 store.movePage。
- 底部 DisclosureGroup 显示回收站并提供恢复。
- Return、Delete、Command-N、Command-Shift-N 通过 commands 或 focused values 接入。

- [ ] **Step 3: 实现递归块预览**

`BlockStructurePreview` 接收 `PageDocument?` 与 issue：

- 正常时递归显示 block label、摘要和缩进。
- 空页面显示“此页面还没有内容”。
- issue 存在时显示只读错误卡片，不创建空文档。
- `prototypeReference` 未解析时显示 warning icon。

- [ ] **Step 4: 实现三栏工作区**

```swift
HStack(spacing: 0) {
    PageTreeSidebar()
        .frame(width: 260)
    Divider()
    BlockStructurePreview()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    Divider()
    PageMetadataPane()
        .frame(width: 280)
}
```

窗口最小尺寸继续为 960×640。右上角显示 saving/saved/failed。

- [ ] **Step 5: 手工验证桌面和窄窗口**

Run:

```bash
swift run NotionDIY
```

检查：

- 1440×900 下三栏完整。
- 960×640 下页面树操作仍可用。
- 创建、重命名、移动、删除、恢复后关闭再打开保持。
- 键盘命令正常。

- [ ] **Step 6: 提交 Task 6**

```bash
git add Sources/NotionDIY/Features
git commit -m "feat: manage pages in the local workspace"
```

## Task 7: 文档、完整回归与交付

**Files:**
- Modify: `README.md`
- Verify: all M1A files

- [ ] **Step 1: 更新 README**

添加：

````markdown
## 本地项目

应用可在用户选择的位置创建 `.notdiy` 项目包。项目包使用透明目录结构：

```text
Project.notdiy/
  project.json
  pages/
  trash/
  assets/
```

M1A 支持页面创建、重命名、层级调整、回收站恢复和嵌套块结构预览。完整块编辑器将在 M1B 实现。
````

- [ ] **Step 2: 运行自动验证**

Run:

```bash
swift build && swift run NotionDIYModelChecks && Scripts/check-app-launch.sh
```

Expected:

```text
Build complete!
Model checks passed
PASS: NotionDIY is visible and frontmost.
```

- [ ] **Step 3: 验证项目包往返**

手工创建项目，记录路径，完成页面树操作，退出并重新打开。比较退出前后页面 ID、层级、顺序、回收站和块预览。

- [ ] **Step 4: 检查数据安全**

- 在复制的测试项目中损坏一个页面 JSON。
- 确认项目可打开且仅该页面显示诊断。
- 修改其他健康页面并保存。
- 确认损坏页面文件未被覆盖。

- [ ] **Step 5: 最终 diff 检查**

Run:

```bash
git status --short
git diff --check main...HEAD
```

Expected: 工作树干净且 `git diff --check` 退出 0。

- [ ] **Step 6: 提交 Task 7**

```bash
git add README.md
git commit -m "docs: explain local project packages"
```

## Delivery Sequence

为降低审查风险，实施分为三个可独立验证的提交组：

1. Domain：Task 1–2。
2. Persistence：Task 3–4。
3. App/UI：Task 5–7。

每个 Task 完成后必须先进行规格符合性审查，再进行代码质量审查。Critical 或 Important 问题清零后才能进入下一 Task。
