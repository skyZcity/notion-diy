# M1B-5 全文搜索设计

## 1. 目标

在已打开的 `.notdiy` 项目内提供命令面板式全局搜索：按页面标题与块正文 `plain` 做大小写不敏感子串匹配，以块级（及标题命中）结果跳转到目标页/块。

完整 Notion 愿景保留，但本轮只交付 M1B-5。页内查找、磁盘索引、跨项目、高级查询语法属于后续。

## 2. 已确认决策

- 入口：命令面板浮层（方案 1）；菜单「编辑 → 搜索…」+ `⌘K`。
- 索引内容：页面标题 + 块正文 `plain`（不单独索引 mention 标题）。
- 结果单位：块级为主；标题命中单独一条「页面标题」结果。
- 范围：仅 `manifest.pages` 活跃页；**不含回收站**。
- 索引：内存索引；打开项目全量重建；成功 `apply` 后增量更新（对齐 `BacklinkIndex` 钩子模式）。
- 匹配：去首尾空白后子串匹配；空查询不列出全库。
- 不做：页内 `⌘F`、磁盘索引、跨项目、正则/模糊高级语法、提及标题索引。

## 3. 用户体验

### 3.1 打开与关闭

- 仅项目已打开时可用；未打开时菜单/`⌘K` 禁用或 no-op。
- 打开：居中浮层 + 半透明遮罩，输入框获焦。
- 关闭：Esc、点击遮罩、或成功跳转后自动关闭。
- 面板打开时独占焦点；不与斜杠/`@` 菜单抢键。

### 3.2 查询与结果

- 输入即时过滤（可对极短防抖，但语义上为实时）。
- 空查询：短引导文案，不展示结果列表。
- 无匹配：空状态「未找到…」；Enter 忽略。
- 结果行：次要行显示页标题；主行显示 snippet（匹配处可高亮）。
- 标题命中：`kind == pageTitle`，点击打开该页。
- 正文命中：`kind == blockBody`，带 `blockID`；点击打开页并尽量聚焦该块。
- 默认最多 50 条，超出截断。
- 键盘：↑↓ 选中，Enter 跳转，Esc 关闭。

### 3.3 跳转

- `selectPage(pageID)`。
- 若有 `blockID`：滚动进视口并选中/聚焦该块；块已不存在时静默落在页顶，不崩溃。

## 4. 数据模型

```swift
public struct SearchHit: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case pageTitle
        case blockBody
    }

    public var kind: Kind
    public var pageID: UUID
    public var blockID: UUID?   // pageTitle 可为 nil
    public var pageTitle: String
    public var snippet: String
    public var matchUTF16: Range<Int>?  // 相对 snippet 的高亮，可选
}

public struct SearchIndex: Equatable, Sendable {
    // 内部：活跃页标题 + 每页 [(blockID, plain)]
    public static func build(
        pages: [(id: UUID, title: String, blocks: [Block])]
    ) -> SearchIndex

    public func reindex(pageID: UUID, title: String, blocks: [Block]) -> SearchIndex
    public func removePage(_ pageID: UUID) -> SearchIndex

    public func search(query: String, limit: Int = 50) -> [SearchHit]
}
```

### 4.1 索引规则

- 只索引活跃页；trash / 缺失页不入索引。
- 块文本取 `content.richText?.plain`（无则视为空）；不解析 marks。
- 标题改名、块增删改、建页、移入/移出回收站：Store 在成功 `apply` 后增量 `reindex` / `removePage`（打开项目时 `build`）。
- **无 page/manifest schema 变更**；不写磁盘索引文件。

### 4.2 排序与 snippet

- 排序：`pageTitle` 命中优先于 `blockBody`；同级按页面在 `manifest.pages` 中的顺序，同页内按块深度优先遍历顺序，保证确定性。
- snippet：匹配点前后各约 20–40 字符；过长截断并保留匹配子串。

## 5. 架构

| 单元 | 职责 |
|------|------|
| `SearchIndex` / `SearchHit` | Core 纯函数索引与查询 |
| `ProjectWorkspaceStore` | 持有 index；打开/apply 后更新；`search(query:)` |
| `SearchPalette` | 浮层 UI、键盘导航、结果列表 |
| App / Commands | `⌘K` 与菜单项；FocusedValue 打开面板 |
| `BlockEditorController` / View | 接收「聚焦 blockID」请求并滚动选中 |

数据流：`⌘K` → 输入 query → `store.search` → 选中 hit → `selectPage` + 可选 `focusBlock` → 关闭面板。

## 6. 错误处理与边界

- 搜索为内存只读，无 I/O 失败路径。
- 索引更新失败或异常：保留上一版 index，不崩溃（与 backlink 同策略）。
- 大项目：结果 limit 50；本轮同步重建，不做后台队列。
- 保存失败：沿用现有保存状态；索引仍以内存态为准，下次打开再全量重建。

## 7. 验收

### 7.1 自动检查

- `build` 后标题命中、正文命中与排序
- 回收站页不出现在结果中
- 增量：改文 / 改名 / trash 后结果更新
- 空查询不返回命中；`limit` 截断
- （可选）跳转目标块缺失时不崩溃的纯逻辑守卫

### 7.2 UI 验收

- `⌘K` / 菜单打开关闭；↑↓ Enter Esc
- 标题结果与块结果跳转正确
- 桌面与 960×640；中英文 `search.*` L10n
- `swift build`、`swift run NotionDIYModelChecks`、`Scripts/check-app-launch.sh`

## 8. 非目标

- 页内查找（`⌘F`）与编辑器内高亮循环
- 磁盘持久化索引 / schema 升级
- 回收站搜索、跨 `.notdiy` 项目
- 正则、模糊、拼音、布尔运算符
- 单独索引 mention 显示标题
- 搜索结果内直接编辑

## 9. 后续

- 页内查找
- 提及标题 / 反向链接上下文纳入搜索
- 磁盘索引或增量快照（大项目）
- M1C：AI Provider
