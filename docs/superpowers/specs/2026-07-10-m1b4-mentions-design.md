# M1B-4 @提及与反向链接设计

## 1. 目标

在富文本块中支持 `@` 页面提及：插入带 `pageID` 的行内 mention，点击跳转目标页；在目标页底部展示反向链接列表。提及显示标题随页面改名更新；目标进入回收站或缺失时显示失效态。

完整 Notion 愿景保留，但本轮只交付 M1B-4。块级提及、图谱、全文搜索属于后续。

## 2. 已确认决策

- 范围：仅页面提及 + 底部反向链接（不做块提及）。
- 触发：富文本块内输入 `@` 弹出可过滤页面菜单；Enter 确认，Esc 取消并移除触发用的 `@`。
- 反向链接：当前页编辑区底部「反向链接 · N」。
- 身份：持久化 `pageID`；显示优先用当前标题；改名跟随；删除/回收站 → 失效样式，不计入反向链接。
- 技术：`TextMarkType.mention` + `pageID`；内存 `BacklinkIndex`；page schema 2 → 3。
- 自提及：允许插入，反向链接 **省略自环**。
- 不做：块提及、`@人`/`@日期`、图谱、跨项目、全文搜索。

## 3. 用户体验

### 3.1 @ 菜单

- 支持富文本的块中，输入 `@` 打开菜单（类似斜杠）。
- 候选：活动页面树中的页面（不含回收站）；可含当前页。
- 过滤：按页面标题本地化/原文匹配。
- ↑↓ 移动，Enter 插入，Esc 关闭并删除本次触发的 `@` 及过滤草稿字符。
- `@` 菜单打开时不打开斜杠菜单。

### 3.2 提及外观与交互

- 行内胶囊/高亮显示当前标题（或快照回退）。
- 点击 → `selectPage(targetID)`。
- 失效（目标不在活动页）：弱化样式 + 可访问提示；点击不跳转或提示「页面不可用」。
- 可用 Backspace 整段删除 mention（按 mark 范围删除）。

### 3.3 反向链接

- 位置：`BlockEditorView` 内容下方。
- 标题：`反向链接 · N` / `Backlinks · N`。
- 每项：来源页标题；可选一行上下文（含 mention 的 plain 片段）。
- 点击来源项 → 选中来源页。
- N=0：短空状态文案。
- 问题页/无文档：不显示或显示不可用。

## 4. 数据模型

### 4.1 Mark

```swift
public enum TextMarkType: String, Codable, Equatable, Sendable, CaseIterable {
    case bold, italic, code, link, mention
}

public struct TextMark: Codable, Equatable, Sendable {
    public var type: TextMarkType
    public var start: Int  // UTF-16
    public var end: Int
    public var href: String?    // link
    public var pageID: UUID?    // mention
}
```

- `normalize`：mention 无 `pageID` 或空区间 → 丢弃；不与 link 混用同一 mark。
- 插入时 `plain` 子串写入当时标题；渲染用 live 标题覆盖显示。

### 4.2 Schema

- `PageDocument.currentSchemaVersion = 3`
- Page migrator 接受 1、2、3；打开 &lt;3 升为 3 并标脏
- Manifest 仍为 1
- v2 文档无 mention 字段即可解码（默认 nil）

### 4.3 BacklinkIndex

```swift
public struct BacklinkRef: Equatable, Sendable {
    public var sourcePageID: UUID
    public var blockID: UUID
    public var snippet: String
}

public enum BacklinkIndex {
    public static func build(
        pages: [(id: UUID, title: String, blocks: [Block])],
        activePageIDs: Set<UUID>
    ) -> [UUID: [BacklinkRef]]
}
```

- 只扫描活动页；只统计目标仍在 `activePageIDs` 的 mention
- 省略 `sourcePageID == targetPageID`
- Store 在打开项目、页面/块保存成功后重建（本轮全量）

## 5. 架构

| 单元 | 职责 |
|------|------|
| `RichText` / `RichTextEditing` | mention mark 插入与规范化 |
| `BacklinkIndex` | 纯函数索引 |
| `MentionMenu` | `@` 弹出 UI |
| `BlockEditorController` | `@` 会话状态；与 slash 互斥 |
| `RichTextCodec` | mention → 可见属性（自定义 attribute 或 link-like） |
| `BacklinksSection` | 底部列表 |
| `ProjectWorkspaceStore` | 持有 index；`selectPage`；标题查询 |

数据流：输入 `@` → 菜单 → 确认 → 改 RichText 草稿 → 防抖提交 → 重建 index → 底部列表刷新。

## 6. 错误处理

- 无匹配：空菜单，Enter 忽略
- 失效提及：不进 index；UI 失效态
- 索引重建失败：保留旧 index，不崩溃
- 保存失败：沿用现有保存状态

## 7. 验收

### 7.1 自动检查

- mention mark 编解码与 normalize
- A→B 索引含 A；自提及不出现在 B=A 的列表（或空）
- 目标不在 active 时不计入
- schema 2 打开升 3
- 插入后 undo 可还原

### 7.2 UI 验收

- `@` 过滤、确认、取消
- 点击提及跳转；底部反向链接跳转
- 改名后提及标题更新；回收站后失效
- 桌面与 960×640；中英文文案

## 8. 非目标

- 块级提及与块级反向链接
- 图谱 / 关系数据库
- `@` 日期、人员
- 跨 `.notdiy` 项目
- 全文搜索（M1B-5）
- 提及时自动创建新页面（可选后续）

## 9. 后续

- M1B-5：全文搜索（可索引 plain + 提及标题）
- 可选：`@` 创建页面、块提及、图谱
