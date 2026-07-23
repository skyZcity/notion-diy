# M0-T 主题与壳层视觉 — 设计

## 目标

在 M0-S 系统原生布局之上，做「精致系统风 + 克制 Liquid Glass」的全面视觉扫一遍（含块编辑器），并跟随系统浅色/深色。

## 决策摘要

| 项 | 选择 |
|----|------|
| 方向 | 精致系统风 + 克制 Glass（预览画板与少量卡片） |
| 范围 | 全面：壳层、页树、编辑器行、预览、检查器/提案、AI、空状态 |
| 外观 | 跟随系统 Appearance；语义色，无强制主题菜单 |
| 布局交互 | 不改（拖宽/显隐/独占沿用 M0-S） |

## DesignSystem 令牌

新增或扩展 `Sources/NotionDIY/DesignSystem/`（建议 `WorkspaceChrome.swift` + 调整 `LiquidGlass.swift`）：

| Token | 用途 | 取值思路 |
|-------|------|----------|
| `sidebarBackground` | 页树 / AI | 系统 sidebar / control 背景 |
| `contentBackground` | 编辑器内容面 | 略区别于 window 底的文本背景 |
| `canvasBackground` | 预览区外衬 | underPage / 控制区灰底 |
| `panelMaterial` | 克制 Glass | `.regularMaterial`（macOS 15+），旧系统回退实色 |
| `separator` | 细分割 | 系统 separator |
| `rowHover` / `rowSelected` | 块行、列表 | accent/primary 低透明度 |
| `spacingXS/S/M` | 8 / 12 / 16 | 统一网格 |

`GlassPanel`：保留；支持可调 `cornerRadius`（画板 ~18，卡片 ~10–12）；描边用 `separator` 级透明度。

## 各表面

### 壳层 `ProjectWorkspaceView`
- 页树 / AI：`sidebarBackground`
- 编辑 / 预览：`contentBackground`；预览外衬 `canvasBackground`
- 栏内 padding 统一 12

### 页树
- 保持 `.listStyle(.sidebar)`
- 选中/标题字重用系统列表语义，避免额外灰底块

### 块编辑器
- 内容落在 `contentBackground`
- 焦点行：左侧 accent 条 + 更淡选中底（沿用现逻辑，校准透明度）
- 类型胶囊：系统 secondary fill 感，减少脏灰胶囊
- 行距/缩进对齐 8pt 网格

### 设计预览
- 外：`canvasBackground`
- 内画板：唯一主 `GlassPanel`（material + 细边框）
- 工具条：普通控件，不加第二层玻璃

### 检查器 / 提案卡片 / AI
- 字段分组：`Form` 或轻量分组；卡片用较小圆角 Glass / quaternary fill
- AI 消息与 ChangeSet 卡片：与提案卡片同一套卡片规范

### 空状态
- 窗口底 + 居中内容/轻 Glass 卡片承载 CTA
- 去掉大块 `primary.opacity(0.04)` 灰矩形感

## 范围与非目标

**范围内**
- DesignSystem 令牌与 `GlassPanel` 参数化
- 上述各表面接线
- README / remaining-roadmap 勾选 M0-T

**非目标**
- 用户主题包 / 自定义 accent / Appearance 菜单
- `renderer.js` 设计稿皮肤大改
- M0-S 布局行为变更
- schema bump
- 强制新 ModelCheck（编译 + 既有 checks + 人工浅/深色目视）

## 验收

1. 浅色与深色下：侧栏 / 内容 / 画布层级清晰
2. Glass 主要在预览画板与少量卡片；壳层无满屏假玻璃
3. 块焦点行、页树选中可读且不刺眼
4. 空状态与打开项目后的视觉语言一致
5. `swift build && swift run NotionDIYModelChecks`

## 主要文件（预期）

| 文件 | 职责 |
|------|------|
| `Sources/NotionDIY/DesignSystem/WorkspaceChrome.swift` | 语义色与间距 |
| `Sources/NotionDIY/DesignSystem/LiquidGlass.swift` | GlassPanel 参数化 |
| `ProjectWorkspaceView.swift` | 壳层底色 |
| `PageTreePane.swift` | 侧栏观感 |
| `BlockEditorView.swift` / `BlockEditorRow.swift` | 内容面与行样式 |
| `DesignPreviewPane.swift`（及检查器相关） | 画布 + Glass |
| `AIChatPanel.swift` / ChangeSet 卡片 | 卡片规范 |
| `README.md` / `remaining-roadmap.md` | 勾选 M0-T |
