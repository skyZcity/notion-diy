# NotionDIY

NotionDIY 是一个原生、本地优先的 macOS 知识与 AI 原型工作台。

## 当前交付状态

**已完成（可本地闭环）：**

- **M0–M1**：本地 `.notdiy` 项目、块编辑器、搜索、AI 对话、块/画板 ChangeSet、Design 预览
- **M2-1**：Phone / Tablet / Desktop Fit 预览
- **M2-2**：离线 HTML 导出（`index.html` + `renderer.js`）
- **M2-3**：设计节点 `linkURL` 点击打开（预览 bridge + 导出 `window.open`）
- **M2-4**：设计节点 `linkPageID` 应用内页间跳转（预览 bridge；导出忽略）
- **M2-5**：多页 HTML 站点导出（`linkPageID` 可达页 → `index.html` + `page-*.html` + 共用 `renderer.js`）
- **M3-1**：最小本地数据库（`databaseID` + `databases/*.json` + 表格视图；title/text/number/checkbox）
- **M3-2**：数据库默认筛选与单列排序（schema v2；`DatabaseQuery`）
- **M3-3**：数据库看板视图（schema v3；按勾选列分栏，表格/看板切换）
- **M3-4**：Select 属性与多状态看板（schema v4；`optionEquals` 筛选）
- **M3-5～M3-8**：日期属性、日历视图、Select 选项编辑、命名多视图（schema v8）
- **M4-1**：项目内本地模板（`templates/*.json`；页面块 / 数据库 schema 另存与从模板新建）
- **M3-9**：看板卡片跨列拖拽（更新勾选/Select 分组属性；菜单移动保留）
- **M3-10**：关联属性（schema v9；`relatedRowIDs` 多选同库/跨库行；表格菜单编辑）
- **M3-11**：公式属性（schema v10；`prop()` / 算术 / `if`；只读计算列）
- **M4-2**：模板包导入/导出（`.notdiytpl`；导入时重映射模板 ID）
- **M4-3**：本地插件边界（`plugins/*.json`；只读能力声明；无代码执行）
- **M4-4**：可选代码生成器（Design → SwiftUI / React 源码文本导出）
- **M3-12**：汇总（Rollup）属性（schema v11；关联计数/求和/勾选数/显示原文）
- **M2-6**：设计颜色令牌（Design schema v4；`fill: $name`；预览/导出解析）
- **M2-7**：设计组件实例（Design schema v5；`components[]` + `instance`；预览/导出展开）
- **M2-8**：组件变体（Design schema v6；`variants[]` + `instance.variantID`）
- **M2-9**：数字/间距令牌（Design schema v7；`numberTokens[]` + `widthToken` 等）
- **M2-10**：悬停态填充（Design schema v8；`hoverFill` + renderer transition）
- **M2-11**：按下态填充（Design schema v9；`pressFill`；press > hover > base）
- **M2-12**：过渡时长（Design schema v10；`transitionMs`；缺省 150ms）
- **M2-13**：响应式约束（Design schema v11；`responsive` 按设备覆盖布局/隐藏）
- **M4-5**：本地评审包（`.notdiyreview`；多页 HTML + `review.json` 元数据）
- **M2-14**：设计检查器（预览点选节点；侧栏编辑 fill/text/几何并写回；无 schema 变更）
- **M2-15**：描边与透明度（Design schema v12；`opacity` / `stroke` / `strokeWidth`；预览/导出/生成器/检查器）
- **M2-16**：项目组件库（`components/*.json`；跨设计页共享；同 ID 时文档本地覆盖）
- **M2-17**：编辑/播放模式；检查器补齐 fontSize/cornerRadius/交互态/链接；编辑态拖拽改位
- **M2-18**：设计局部编辑入撤销栈（检查器合并 / 拖拽单条；复用 designUndoStack）
- **M2-19**：设计撤销重做栈（⌘⇧Z；新编辑清空 redo；块 redo 见 M1B-6）
- **M1B-6**：块编辑重做栈（⌘⇧Z；redo 不落盘；与设计 redo 按 lastMutationKind 路由）
- **M1B-7**：块 redo 前 flush draft（与 undo 对称；避免未提交输入盖住重做）
- **M0-R**：本地 `.app` 打包（`Scripts/package-app.sh` → `NotionDIY.app`；Info.plist + 资源 bundle；默认 ad-hoc 签名）
- **M0-U**：`.notdiy` UTI（导出 `city.skyz.notiondiy.project`；Finder / `open` 打开项目包）
- **M0-I**：应用图标（`AppIcon.icns`；Dock / Finder 可见）
- **M0-S**：工作区简洁壳层（HSplitView 四栏拖宽/显隐/窗口内独占；UserDefaults 持久化；旧包 designs/ 写入修复）
- **M0-T**：主题与壳层视觉（语义色跟随系统；克制 Glass 画板/卡片；块行与空状态打磨）

**未做（后续大阶段，见产品设计）：**

- Developer ID / 公证、云同步/账号/在线市场

当前主分支已覆盖「需求笔记 → AI 画板（含令牌、组件/变体/项目库、交互态、响应式、描边透明度、检查器）→ 预览导出/代码生成 → 数据库 → 本地模板与模板包 → 插件能力声明 → 本地评审包 → 可双击启动的 `.app`（含 `.notdiy` 关联与自定义图标）」的本地闭环。

## 文档

- [产品与系统设计](docs/superpowers/specs/2026-07-10-notion-diy-product-design.md)
- [M1A 本地项目模型设计](docs/superpowers/specs/2026-07-10-m1a-local-project-model-design.md)
- [M1A 实施计划](docs/superpowers/plans/2026-07-10-m1a-local-project-model.md)
- [M1B-1 可编辑块编辑器设计](docs/superpowers/specs/2026-07-10-m1b1-block-editor-design.md)
- [M1B-1 实施计划](docs/superpowers/plans/2026-07-10-m1b1-block-editor.md)
- [M1B-2 块拖拽设计](docs/superpowers/specs/2026-07-10-m1b2-block-drag-design.md)
- [M1B-2 实施计划](docs/superpowers/plans/2026-07-10-m1b2-block-drag.md)
- [M1B-3 块内富文本设计](docs/superpowers/specs/2026-07-10-m1b3-rich-text-design.md)
- [M1B-3 实施计划](docs/superpowers/plans/2026-07-10-m1b3-rich-text.md)
- [M1B-4 @提及与反向链接设计](docs/superpowers/specs/2026-07-10-m1b4-mentions-design.md)
- [M1B-4 实施计划](docs/superpowers/plans/2026-07-10-m1b4-mentions.md)
- [M1B-5 全局搜索设计](docs/superpowers/specs/2026-07-11-m1b5-search-design.md)
- [M1B-5 实施计划](docs/superpowers/plans/2026-07-11-m1b5-search.md)
- [M1B-6 块编辑重做设计](docs/superpowers/specs/2026-07-22-m1b6-block-redo-design.md)
- [M1B-6 实施计划](docs/superpowers/plans/2026-07-22-m1b6-block-redo.md)
- [M1B-7 Redo 前 flush draft 设计](docs/superpowers/specs/2026-07-22-m1b7-redo-flush-draft-design.md)
- [M1B-7 实施计划](docs/superpowers/plans/2026-07-22-m1b7-redo-flush-draft.md)
- [M1C-1 AI Provider 设计](docs/superpowers/specs/2026-07-13-m1c1-ai-provider-design.md)
- [M1C-1 实施计划](docs/superpowers/plans/2026-07-13-m1c1-ai-provider.md)
- [M1C-2 块级 ChangeSet 设计](docs/superpowers/specs/2026-07-13-m1c2-block-changeset-design.md)
- [M1C-2 实施计划](docs/superpowers/plans/2026-07-13-m1c2-block-changeset.md)
- [M1D-1 Design JSON 与只读画板预览设计](docs/superpowers/specs/2026-07-13-m1d1-design-preview-design.md)
- [M1D-1 实施计划](docs/superpowers/plans/2026-07-13-m1d1-design-preview.md)
- [M1D-2 AI Design ChangeSet 设计](docs/superpowers/specs/2026-07-14-m1d2-design-changeset-design.md)
- [M1D-2 实施计划](docs/superpowers/plans/2026-07-14-m1d2-design-changeset.md)
- [M2-1 多设备只读预览设计](docs/superpowers/specs/2026-07-17-m2-1-multi-device-preview-design.md)
- [M2-1 实施计划](docs/superpowers/plans/2026-07-17-m2-1-multi-device-preview.md)
- [M2-2 HTML 导出设计](docs/superpowers/specs/2026-07-17-m2-2-html-export-design.md)
- [M2-2 实施计划](docs/superpowers/plans/2026-07-17-m2-2-html-export.md)
- [M2-3 设计节点点击链接设计](docs/superpowers/specs/2026-07-17-m2-3-click-links-design.md)
- [M2-3 实施计划](docs/superpowers/plans/2026-07-17-m2-3-click-links.md)
- [M2-4 页间原型跳转设计](docs/superpowers/specs/2026-07-17-m2-4-page-links-design.md)
- [M2-4 实施计划](docs/superpowers/plans/2026-07-17-m2-4-page-links.md)
- [M2-5 多页 HTML 导出设计](docs/superpowers/specs/2026-07-17-m2-5-multipage-export-design.md)
- [M2-5 实施计划](docs/superpowers/plans/2026-07-17-m2-5-multipage-export.md)
- [M3-1 最小数据库设计](docs/superpowers/specs/2026-07-17-m3-1-minimal-database-design.md)
- [M3-1 实施计划](docs/superpowers/plans/2026-07-17-m3-1-minimal-database.md)
- [M3-2 筛选排序设计](docs/superpowers/specs/2026-07-17-m3-2-database-filter-sort-design.md)
- [M3-2 实施计划](docs/superpowers/plans/2026-07-17-m3-2-database-filter-sort.md)
- [M3-3 看板视图设计](docs/superpowers/specs/2026-07-17-m3-3-database-board-design.md)
- [M3-3 实施计划](docs/superpowers/plans/2026-07-17-m3-3-database-board.md)
- [M3-4 Select 属性设计](docs/superpowers/specs/2026-07-17-m3-4-select-property-design.md)
- [M3-4 实施计划](docs/superpowers/plans/2026-07-17-m3-4-select-property.md)
- [M3-5～M3-8 数据库连推设计](docs/superpowers/specs/2026-07-17-m3-5-to-m3-8-database-design.md)
- [M3-5～M3-8 实施计划](docs/superpowers/plans/2026-07-17-m3-5-to-m3-8-database.md)
- [M4-1 本地模板设计](docs/superpowers/specs/2026-07-17-m4-1-local-templates-design.md)
- [M4-1 实施计划](docs/superpowers/plans/2026-07-17-m4-1-local-templates.md)
- [M3-9 看板拖拽设计](docs/superpowers/specs/2026-07-17-m3-9-board-drag-design.md)
- [M3-9 实施计划](docs/superpowers/plans/2026-07-17-m3-9-board-drag.md)
- [M3-10 关联属性设计](docs/superpowers/specs/2026-07-17-m3-10-relation-property-design.md)
- [M3-10 实施计划](docs/superpowers/plans/2026-07-17-m3-10-relation-property.md)
- [M3-11 公式属性设计](docs/superpowers/specs/2026-07-17-m3-11-formula-property-design.md)
- [M3-11 实施计划](docs/superpowers/plans/2026-07-17-m3-11-formula-property.md)
- [M4-2 模板包导入导出设计](docs/superpowers/specs/2026-07-18-m4-2-template-pack-design.md)
- [M4-2 实施计划](docs/superpowers/plans/2026-07-18-m4-2-template-pack.md)
- [M4-3 插件边界设计](docs/superpowers/specs/2026-07-18-m4-3-plugin-boundary-design.md)
- [M4-3 实施计划](docs/superpowers/plans/2026-07-18-m4-3-plugin-boundary.md)
- [M4-4 代码生成器设计](docs/superpowers/specs/2026-07-18-m4-4-code-generators-design.md)
- [M4-4 实施计划](docs/superpowers/plans/2026-07-18-m4-4-code-generators.md)
- [M3-12 汇总属性设计](docs/superpowers/specs/2026-07-18-m3-12-rollup-property-design.md)
- [M3-12 实施计划](docs/superpowers/plans/2026-07-18-m3-12-rollup-property.md)
- [M2-6 设计令牌设计](docs/superpowers/specs/2026-07-18-m2-6-design-tokens-design.md)
- [M2-6 实施计划](docs/superpowers/plans/2026-07-18-m2-6-design-tokens.md)
- [M2-7 设计组件设计](docs/superpowers/specs/2026-07-18-m2-7-design-components-design.md)
- [M2-7 实施计划](docs/superpowers/plans/2026-07-18-m2-7-design-components.md)
- [M2-8 组件变体设计](docs/superpowers/specs/2026-07-18-m2-8-component-variants-design.md)
- [M2-8 实施计划](docs/superpowers/plans/2026-07-18-m2-8-component-variants.md)
- [M2-9 数字令牌设计](docs/superpowers/specs/2026-07-18-m2-9-number-tokens-design.md)
- [M2-9 实施计划](docs/superpowers/plans/2026-07-18-m2-9-number-tokens.md)
- [M2-10 悬停态设计](docs/superpowers/specs/2026-07-18-m2-10-hover-fill-design.md)
- [M2-10 实施计划](docs/superpowers/plans/2026-07-18-m2-10-hover-fill.md)
- [M2-11 按下态设计](docs/superpowers/specs/2026-07-18-m2-11-press-fill-design.md)
- [M2-11 实施计划](docs/superpowers/plans/2026-07-18-m2-11-press-fill.md)
- [M2-12 过渡时长设计](docs/superpowers/specs/2026-07-18-m2-12-transition-ms-design.md)
- [M2-12 实施计划](docs/superpowers/plans/2026-07-18-m2-12-transition-ms.md)
- [M2-13 响应式约束设计](docs/superpowers/specs/2026-07-18-m2-13-responsive-design.md)
- [M2-13 实施计划](docs/superpowers/plans/2026-07-18-m2-13-responsive.md)
- [M4-5 本地评审包设计](docs/superpowers/specs/2026-07-18-m4-5-review-pack-design.md)
- [M4-5 实施计划](docs/superpowers/plans/2026-07-18-m4-5-review-pack.md)
- [M2-14 设计检查器设计](docs/superpowers/specs/2026-07-18-m2-14-inspector-design.md)
- [M2-14 实施计划](docs/superpowers/plans/2026-07-18-m2-14-inspector.md)
- [M2-15 描边与透明度设计](docs/superpowers/specs/2026-07-18-m2-15-stroke-opacity-design.md)
- [M2-15 实施计划](docs/superpowers/plans/2026-07-18-m2-15-stroke-opacity.md)
- [M2-16 项目组件库设计](docs/superpowers/specs/2026-07-18-m2-16-component-library-design.md)
- [M2-16 实施计划](docs/superpowers/plans/2026-07-18-m2-16-component-library.md)
- [M2-17 检查器与拖拽编辑设计](docs/superpowers/specs/2026-07-21-m2-17-inspector-drag-edit-mode-design.md)
- [M2-17 实施计划](docs/superpowers/plans/2026-07-21-m2-17-inspector-drag-edit-mode.md)
- [M2-18 设计局部编辑撤销设计](docs/superpowers/specs/2026-07-22-m2-18-design-local-undo-design.md)
- [M2-18 实施计划](docs/superpowers/plans/2026-07-22-m2-18-design-local-undo.md)
- [M2-19 设计撤销重做设计](docs/superpowers/specs/2026-07-22-m2-19-design-redo-design.md)
- [M2-19 实施计划](docs/superpowers/plans/2026-07-22-m2-19-design-redo.md)
- [M0-R 本地 .app 打包设计](docs/superpowers/specs/2026-07-21-m0r-app-bundle-design.md)
- [M0-R 实施计划](docs/superpowers/plans/2026-07-21-m0r-app-bundle.md)
- [M0-U `.notdiy` UTI 设计](docs/superpowers/specs/2026-07-21-m0u-notdiy-uti-design.md)
- [M0-U 实施计划](docs/superpowers/plans/2026-07-21-m0u-notdiy-uti.md)
- [M0-I 应用图标设计](docs/superpowers/specs/2026-07-21-m0i-app-icon-design.md)
- [M0-I 实施计划](docs/superpowers/plans/2026-07-21-m0i-app-icon.md)
- [M0-S 工作区简洁壳层设计](docs/superpowers/specs/2026-07-23-m0s-workspace-shell-design.md)
- [M0-S 实施计划](docs/superpowers/plans/2026-07-23-m0s-workspace-shell.md)
- [M0-T 主题与壳层视觉设计](docs/superpowers/specs/2026-07-23-m0t-theme-chrome-design.md)
- [M0-T 实施计划](docs/superpowers/plans/2026-07-23-m0t-theme-chrome.md)
- [剩余路线图清单](docs/superpowers/plans/2026-07-18-remaining-roadmap.md)
- [M0 Foundation Stability 实施计划](docs/superpowers/plans/2026-07-10-m0-foundation-stability.md)

## 环境要求

- macOS 15 或更高版本
- Swift 6
- 推荐使用提供 SwiftUI 构建能力的完整 Xcode
- 仅当当前 Command Line Tools 确实包含所需 SwiftUI 宏插件，并与 Swift 及 macOS SDK 匹配时，才可使用独立 Command Line Tools

Apple 工具链会持续更新，建议使用彼此匹配的 Swift、SDK 和开发者目录，不限定为某个唯一的 Xcode 或 Command Line Tools 版本。

## 启动

在项目根目录通过 SwiftPM 启动：

```sh
swift run NotionDIY
```

也可以在 Xcode 中打开 `Package.swift`，选择 `NotionDIY` scheme，然后按 `⌘R` 运行。

## 本地项目

应用可在用户选择的位置创建 `.notdiy` 项目包。

### 新建项目

1. 启动应用后，在空状态点击「新建项目」，或使用菜单 **文件 → 新建项目**（`⌘N`）。
2. 在保存面板中选择位置，并将名称保留为以 `.notdiy` 结尾的包名。
3. 应用会创建透明目录包，并打开默认首页。

已打开项目时：
- `⇧⌘N`：新建同级页面
- `⌥⌘N`：新建子页面

菜单 **语言** 可在「跟随系统 / 简体中文 / English」之间切换。

项目包结构：

```text
Project.notdiy/
  project.json
  pages/
  designs/
  trash/
  assets/
```

### 重新打开

1. 点击「打开项目」，或使用 **文件 → 打开项目**（`⌘O`）。
2. 选择已有的 `.notdiy` 目录包。
3. 也可从空状态的「最近项目」列表直接打开。

关闭窗口或退出应用前，应用会 flush 未写入的自动保存；保存失败时会提示「重试」或「取消关闭」，不会提供「丢弃未保存更改」。

### M1A 范围

M1A 支持页面创建、重命名、层级调整、回收站恢复，以及项目包自动保存与关闭前 flush。

### M1C-1 范围

M1C-1 将右侧 AI 对话接入 OpenAI 兼容流式 Chat Completions：

- **AI 设置**：独立窗口配置 Base URL、模型与 API Key（菜单 **NotionDIY → AI 设置…**）
- **Keychain**：API Key 仅存于系统钥匙串，不写入项目包或日志
- **流式对话**：发送后实时追加助手回复，支持停止并保留已收到文本；缺 Key 或配置无效时提示并引导打开设置

本轮**不**产出块级 ChangeSet 或画板预览（见后续 M1C-2 / M1D 里程碑）。

详见 [M1C-1 设计](docs/superpowers/specs/2026-07-13-m1c1-ai-provider-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-13-m1c1-ai-provider.md)。

### M1C-2 范围

M1C-2 在 M1C-1 对话之上，让 AI 通过 OpenAI tools 提出针对当前页的块级变更：

- **Tools 提案**：模型调用 `propose_block_changeset` 返回结构化 `BlockChangeSet`（插入段落/标题、更新块正文）
- **校验**：客户端校验 pageID、块引用与操作合法性；失败时在对话中显示错误
- **变更卡片**：校验通过后展示建议操作列表，用户可 **应用** 或 **忽略**；切换页面后禁用应用
- **应用与撤销**：确认后经现有 `BlockCommands` 写入文档，可用 **编辑 → 撤销**（`⌘Z`）还原

本轮不做：删除/移动/转换块、Design JSON、自动应用、跨页变更。

详见 [M1C-2 设计](docs/superpowers/specs/2026-07-13-m1c2-block-changeset-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-13-m1c2-block-changeset.md)。

### M1D-1 范围

M1D-1 为每页关联最小 Design JSON，并在中央区分栏只读预览画板：

- **每页 Design JSON**：可选关联 `frame` / `text` / `rect` 节点（`PageRecord.designID`）
- **`designs/`**：设计文档持久化到项目包 `designs/<id>.json`
- **WKWebView 只读预览**：笔记与画板并排（Notes | Design preview | AI）；无选中、无拖拽编辑
- **创建示例**：空态一键生成示例画板（标题 text + 蓝色 rect）

本轮不做：AI Design ChangeSet、检查器编辑、多设备、导出。

详见 [M1D-1 设计](docs/superpowers/specs/2026-07-13-m1d1-design-preview-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-13-m1d1-design-preview.md)。

### M1D-2 范围

M1D-2 在 M1D-1 只读预览与 M1C-2 块级 ChangeSet 之上，让 AI 通过 OpenAI tools 提出针对当前页的整份 Design 变更：

- **Tools 提案**：模型调用 `propose_design_document` 返回结构化 `DesignChangeSet`（整份 `DesignDocument` 新建或覆盖）
- **双 tool 并存**：与 `propose_block_changeset` 同轮可各出一张卡片，互不自动应用
- **校验**：客户端校验 pageID、文档绑定与 `DesignDocument.validate()`；失败时在对话中显示错误
- **变更卡片**：校验通过后展示建议操作，用户可 **应用** 或 **忽略**；切换页面后禁用应用
- **并排预览**：pending 提案时 Design 窗格显示「当前 | 提案」；窄窗上下堆叠
- **应用与撤销**：确认后写盘并刷新预览；无设计时自动新建并绑定 `page.designID`；**编辑 → 撤销**（`⌘Z`）走 Design undo 栈（与块分栈，由 `lastMutationKind` 路由）

本轮不做：节点级 Diff、检查器编辑、多设备、导出、自动应用。

详见 [M1D-2 设计](docs/superpowers/specs/2026-07-14-m1d2-design-changeset-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-14-m1d2-design-changeset.md)。

### M2-1 范围

M2-1 在 M1D 只读 Design 预览之上，用 **Phone / Tablet / Desktop** 分段切换同一份 `DesignDocument`：

- **三档 Fit 预览**：390×844 / 768×1024 / 1280×800 逻辑视口，contain 缩放，简易圆角标注框与尺寸标签
- **单 WebView**：切换设备仅更新 `setViewport`，不重载 HTML
- **Pending 并排**：「当前 | 提案」两侧共用同一设备选中
- **默认 Phone**；设备选中仅会话内内存，不持久化
- **空态 / 错误 / 未选页**：不展示设备切换

本轮不做：schema 变更、HTML 导出、多 Screen、真响应式重排、检查器编辑。

详见 [M2-1 设计](docs/superpowers/specs/2026-07-17-m2-1-multi-device-preview-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-17-m2-1-multi-device-preview.md)。

### M2-2 范围

M2-2 将当前页 Design 导出为可离线打开的静态站点（`index.html` + `renderer.js`），渲染逻辑与应用内预览同源：

- **导出按钮**：Design 预览工具栏「导出 HTML…」；有设计且校验通过时可用
- **选目录写盘**：用户选择文件夹；若已有 `index.html` 或 `renderer.js` 则失败提示，不静默覆盖
- **视口**：使用当前预览设备（Phone / Tablet / Desktop）
- **成功后**：在 Finder 中显示 `index.html`

本轮不做：交互跳转、多 Screen、资源打包、zip、自动打开浏览器。

详见 [M2-2 设计](docs/superpowers/specs/2026-07-17-m2-2-html-export-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-17-m2-2-html-export.md)。

### M2-3 范围

M2-3 为 `DesignNode` 增加可选 `linkURL`（schema v2），预览与导出 HTML 中可点击打开链接：

- **字段**：`linkURL` 可选；`effectiveLinkURL` 仅接受 `http://`、`https://` 或 `#` 锚点，非法值忽略点击
- **Schema v2**：读 v1 设计时内存升为 v2，保存时写回；打开 v1 项目会标记 design dirty 以便自动迁移
- **预览**：有合法链接时 `cursor: pointer`；WK 内通过 bridge `openURL` → `NSWorkspace.shared.open`
- **导出**：同源 `renderer.js`，无 bridge 时使用 `window.open(url, "_blank")`
- **示例**：Sample 蓝色按钮带 `https://example.com`

本轮不做：页间 prototype 跳转、检查器编辑 linkURL、过渡动画。

详见 [M2-3 设计](docs/superpowers/specs/2026-07-17-m2-3-click-links-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-17-m2-3-click-links.md)。

### M2-4 范围

M2-4 为 `DesignNode` 增加可选 `linkPageID`（schema v3），预览内点击切换到目标页：

- **字段**：`linkPageID` 可选 UUID；与 `linkURL` 并存时预览优先 `linkPageID`
- **Schema v3**：读 v1–v3 设计；加载时内存升为 v3，保存时写回
- **预览**：有 `linkPageID` 时 `cursor: pointer`；WK 内 bridge `openPage` → `selectPage`
- **导出**：`linkPageID` 忽略（不跳转、不回退 `linkURL`）；仍使用 `linkURL` 行为
- **目标页**：不存在则静默忽略；无设计则切页后显示空态

本轮不做：返回栈/转场、热区编辑器。

详见 [M2-4 设计](docs/superpowers/specs/2026-07-17-m2-4-page-links-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-17-m2-4-page-links.md)。

### M2-5 范围

M2-5 从当前页 Design 出发，经 `linkPageID` BFS 收集可达且有设计的页面，导出为多页静态站点：

- **文件**：起始页 `index.html`；其它页 `page-<uuid>.html`；共用 `renderer.js`
- **注入**：每页 HTML 含 `window.__notiondiyPageFiles` 映射（uuid → 文件名）
- **导出点击**：浏览器中 `linkPageID` 查表 `location.href` 跳转；WK 预览仍走 `openPage` bridge
- **冲突**：目标目录中任一将写入文件已存在 → `outputExists`
- **单页**：无外链可达页时仍仅 `index.html` + `renderer.js`（与 M2-2 兼容）

本轮不做：全项目页导出、资源拷贝、返回栈 UI。

详见 [M2-5 设计](docs/superpowers/specs/2026-07-17-m2-5-multipage-export-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-17-m2-5-multipage-export.md)。

### M1B-1 范围

M1B-1 把中央区升级为可编辑块列表：

- 直接编辑块文字（约 300ms 防抖提交）
- Enter / 空块 Backspace / Tab / Shift-Tab
- `/` 斜杠菜单插入全部现有块类型（中英文名称）
- 文字与结构变更进入同一文档撤销栈；菜单 **编辑 → 撤销**（`⌘Z`）
- 块左侧手柄拖拽：同级排序与拖拽缩进（子树随移；⌘Z 可撤销）
- 选区富文本：粗体 / 斜体 / 行内代码 / 链接（⌘B/I/E/K + 浮条）
- 问题页仍为只读诊断

本轮明确不做：重做栈（`⇧⌘Z` 暂不可用）。

### M1B-4 范围

M1B-4 在富文本块中支持 `@` 页面提及与反向链接：

- 输入 `@` 打开可过滤页面菜单，Enter 插入 mention，Esc 取消
- 点击 mention 跳转到目标页；目标改名后显示跟随更新
- 目标进入回收站或缺失时显示失效态，不计入反向链接
- 当前页编辑区底部展示「反向链接 · N」列表，点击跳转到来源页

详见 [M1B-4 设计](docs/superpowers/specs/2026-07-10-m1b4-mentions-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-10-m1b4-mentions.md)。

### M1B-5 范围

M1B-5 在已打开项目中提供全局搜索：

- `⌘K` 或菜单 **编辑 → 搜索…** 打开搜索浮层
- 搜索页面标题与块正文；命中标题跳转页面，命中块则跳转并聚焦对应块

详见 [M1B-5 设计](docs/superpowers/specs/2026-07-11-m1b5-search-design.md) 与 [实施计划](docs/superpowers/plans/2026-07-11-m1b5-search.md)。

## 验证

在项目根目录依次运行：

```sh
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
Scripts/check-app-bundle.sh
```

组装可双击启动的应用包：

```sh
Scripts/package-app.sh --release
open dist/NotionDIY.app
```

启动检查脚本会短暂启动应用，并通过 System Events 查询目标进程及窗口，验证至少存在一个未最小化的主窗口或焦点窗口，且应用可见并位于前台；检查结束后会关闭该进程。macOS 可能要求为当前终端授予 Automation（自动化）或辅助功能权限。若拒绝授权，脚本可能报告窗口隐藏或应用未在前台，但这不等同于应用本身启动失败。

`check-app-bundle.sh` 会调用 `package-app.sh` 并校验 `Info.plist`、可执行文件与 `NotionDIY_NotionDIY.bundle`（含 DesignRenderer）是否就位。

## SwiftPM GUI 应用说明

SwiftPM 的裸 executable 不会自动获得标准 `.app` bundle 的完整激活行为。当前项目通过一次性的 AppKit activation 适配，使终端运行的可执行文件能够切换为常规 GUI 应用、激活到前台并显示窗口。

本地可用 `Scripts/package-app.sh` 组装带 `Info.plist`、`AppIcon.icns`、资源 bundle 与 `.notdiy` UTI 的 `NotionDIY.app`（默认 ad-hoc 签名）。正式对外分发仍需 Developer ID 签名与公证。

## 工具链排错

如果构建时看到缺失 `SwiftUIMacros` 的错误，先检查当前开发者目录：

```sh
xcode-select -p
```

这通常表示当前选中的独立 Command Line Tools 不提供 SwiftUI 宏插件，或工具链与 Swift/macOS SDK 不匹配。通常应安装或使用完整 Xcode 的 Developer 目录，而不是反复更新独立 Command Line Tools。若已安装完整 Xcode，可仅对当前命令指定开发者目录：

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build
```

`/Applications/Xcode.app` 是默认安装路径；使用 Xcode Beta 或自定义安装位置时，请替换为实际路径。也可以由用户自行切换 `xcode-select`。项目的构建或启动流程不会修改用户的 `xcode-select` 配置。

## 项目结构

- `Sources/NotionDIY/App/`：应用入口、场景、窗口激活与关闭前 flush
- `Sources/NotionDIY/Features/Workspace/`：本地项目工作区
- `Sources/NotionDIY/Features/Pages/`：页面树与回收站
- `Sources/NotionDIY/Features/Editor/`：块结构只读预览
- `Sources/NotionDIY/Features/Prototype/`：原型工作区样例（后续里程碑迁移）
- `Sources/NotionDIY/DesignSystem/`：共享材质、样式与 Liquid Glass 兼容辅助
- `Sources/NotionDIYCore/Domain/`：与界面解耦的核心领域模型
- `Sources/NotionDIYCore/Persistence/`：`.notdiy` 包读写与自动保存
- `Tests/NotionDIYModelChecks/`：可执行的模型检查
