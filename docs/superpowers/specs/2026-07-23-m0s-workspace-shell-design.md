# M0-S 工作区简洁壳层 — 设计

## 目标

工作区改为系统原生简洁外观；四栏（页树 / 编辑器 / 设计预览 / AI）可拖拽改宽、可隐藏、可窗口内独占；布局跨启动持久化。附带修复：旧包缺少 `designs/` 等目录时设计保存失败导致关窗 flush 报错。

## 决策摘要

| 项 | 选择 |
|----|------|
| 栏位 | 四栏都保留，默认可调 |
| 外观 | 系统原生（弱化材质/装饰） |
| 全屏 | 窗口内独占一栏，非系统绿键全屏 |
| 持久化 | UserDefaults 记住显隐、宽度、独占态 |
| 分割实现 | 链式 `HSplitView` |

## 状态模型

`WorkspaceLayoutStore`（`ObservableObject`，挂在打开的项目工作区）：

| 属性 | 含义 |
|------|------|
| `pageTreeVisible` / `editorVisible` / `previewVisible` / `aiVisible` | 各栏显隐；**禁止全部隐藏**（关掉最后一栏时拒绝或自动打开编辑器） |
| `pageTreeWidth` / `previewWidth` / `aiWidth` | 持久化目标宽度；编辑器吃剩余空间 |
| `exclusivePane: PaneID?` | `nil` = 普通模式；非空 = 只渲染该栏全宽 |

`PaneID`：`pageTree` | `editor` | `preview` | `ai`

### 行为

1. **普通模式**：`HSplitView` 仅放入当前可见栏；系统分隔条拖宽；松手后写回对应宽度并 debounce 写入 UserDefaults。
2. **独占**：只渲染 `exclusivePane` 对应视图（全宽）；再次「还原」或对同一栏取消独占 → `exclusivePane = nil`。
3. **启动**：读取 UserDefaults；非法组合回退默认（四栏可见、合理默认宽度、无独占）。

### 持久化键（建议）

前缀 `notiondiy.workspaceLayout.`：各 `visible`、各 `width`、`exclusivePane`（raw value 或空）。

## UI / 外观

- 去掉编辑器/预览上的额外 `.thinMaterial` 叠层与过大 padding；背景用系统 `windowBackgroundColor` / `controlBackgroundColor`。
- 顶栏改系统 `.toolbar`：左侧项目名 + 保存状态；右侧「栏目」菜单：
  - 勾选显隐：页树 / 编辑器 / 预览 / AI
  - 进入/退出窗口内独占（按栏）
- 页树、AI 避免多余 `.bar` 材质堆叠；列表用标准 sidebar/list 样式即可。
- `minWidth` 建议：页树/AI ≈ 180，编辑器/预览 ≈ 240。

## 附带修复：旧包目录

**根因：** `writeDesignDocument` 未 `createDirectory`，旧 `.notdiy`（无 `designs/`）在写入设计时失败 → `saveStatus = .failed` → 关窗 flush 弹出「切换或关闭项目前保存失败」。

**修复：** 写入 design（及同样缺目录创建的路径）前 `createDirectory(..., withIntermediateDirectories: true)`，与 database/template 写入对齐。

**测试：** ModelCheck：复制无 `designs/` 的包 → 写入设计文档 → `flush` 成功且文件落在 `designs/`。

**可选：** flush 失败弹窗附带 `saveStatus` 失败原因字符串。

## 范围与非目标

**范围内**

- `ProjectWorkspaceView` 布局改造 + `WorkspaceLayoutStore`
- 工具栏栏目菜单与独占
- 外观去材质化（工作区壳层）
- 旧包 `designs/` 写入修复 + check
- README / remaining-roadmap 勾选 M0-S

**非目标**

- 系统全屏 Space、多窗口、栏位拆出独立窗
- 自定义主题引擎 / 专版暗色
- 快捷键独占（⌘⇧1…4）— 本切片不做；可后续加
- 项目 schema 变更

## 验收

1. 四栏可拖宽；隐藏后 split 仅剩可见栏；不能全部隐藏
2. 独占一栏铺满工作区，可还原
3. 重启后恢复显隐、宽度、独占态
4. 无明显自定义玻璃叠层，观感接近系统分割窗口
5. 旧包无 `designs/` 时保存设计成功；关窗 flush 不再因该原因失败
6. `swift build && swift run NotionDIYModelChecks`

## 主要文件（预期）

| 文件 | 职责 |
|------|------|
| `Sources/NotionDIY/Features/Workspace/WorkspaceLayoutStore.swift` | 布局状态 + UserDefaults |
| `Sources/NotionDIY/Features/Workspace/ProjectWorkspaceView.swift` | HSplitView、toolbar、接线 |
| `Sources/NotionDIYCore/Persistence/ProjectPackageWriter.swift` | design 等写入前建目录 |
| `Tests/NotionDIYModelChecks/…` | 旧包 design 保存 check |
| `README.md` / `remaining-roadmap.md` | 勾选 M0-S |
