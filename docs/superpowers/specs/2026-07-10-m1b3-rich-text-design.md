# M1B-3 块内富文本 Spans 设计

## 1. 目标

在可编辑块中支持选区级行内样式：粗体、斜体、行内代码、链接。用户通过快捷键与选区浮条施加样式；持久化为结构化 `RichText` spans，并随现有防抖提交与文档撤销栈保存。

完整 Notion 愿景保留，但本轮只交付 M1B-3。`@` 提及、全文搜索、颜色/高亮等属于后续子阶段。

## 2. 已确认决策

- 样式：粗体、斜体、行内代码、链接（无下划线/删除线/颜色）。
- 交互：⌘B / ⌘I / ⌘E / ⌘K + 选区上方轻量浮条；toggle 语义。
- 块范围：段落、标题 1–3、无序/有序列表、任务、引用。
- 仍为纯文本：代码块、AI 设计任务、原型引用。
- 存储：结构化 `RichText`（plain + marks）；`PageDocument.schemaVersion` 1 → 2，打开时迁移。
- 技术路线：扩展现有 `NSTextView`（`BlockTextInput`）+ 领域 mark 运算；AttributedString 桥接在编辑器层。
- 不做：Markdown 源码模式、完整 HTML/Word 粘贴保真、`@` 提及、颜色字号。

## 3. 用户体验

### 3.1 浮条

- 在支持富文本的块中，存在非空文字选区时，选区上方显示浮条。
- 按钮：粗体、斜体、行内代码、链接；当前选区已有效时呈按下态。
- 浮条不抢块焦点；点击按钮后选区与焦点保留在文本中。
- 窄窗口下浮条可夹紧在编辑器可视区内，避免裁切。

### 3.2 快捷键

| 快捷键 | 行为 |
|--------|------|
| ⌘B | 切换选区粗体；无选区时切换后续输入粗体 |
| ⌘I | 切换斜体（同上） |
| ⌘E | 切换行内代码（同上） |
| ⌘K | 打开链接编辑；确认后对选区设/更新 link；Esc 取消 |
| 再次同键 | toggle 关闭对应 mark |

### 3.3 链接

- ⌘K 或浮条链接：弹出轻量 URL 字段（可预填选区已有 href）。
- 空 URL 或明显非法（无 scheme 且不像路径）时不应用，弹层保持可改。
- 清除链接：弹层提供「移除链接」或 URL 清空并确认，去掉 link mark，保留文字。

### 3.4 与现有编辑

- Enter / Backspace / Tab / 斜杠 / 块拖拽行为保持 M1B-1/M1B-2 语义。
- 合并块：拼接 plain text；marks 按偏移平移后拼接，再规范化。
- 斜杠转换类型：保留 `RichText`（在目标类型支持富文本时）；转到代码块等纯文本类型时只保留 plain。

## 4. 数据模型

### 4.1 RichText

```swift
public struct RichText: Codable, Equatable, Sendable {
    public var plain: String
    public var marks: [TextMark]
}

public enum TextMarkType: String, Codable, Equatable, Sendable {
    case bold, italic, code, link
}

public struct TextMark: Codable, Equatable, Sendable {
    public var type: TextMarkType
    public var start: Int   // UTF-16 offset (NSString compatible)
    public var end: Int     // exclusive
    public var href: String? // only for .link
}
```

偏移一律按 **UTF-16**（与 `NSRange` / `NSString` 一致），避免 emoji 边界错误。

### 4.2 BlockContent

支持富文本的 case 将 `text: String` 改为 `text: RichText`（Codable 自定义解码：若遇到旧版 JSON 字符串则包装为无 marks 的 `RichText`）。

保持 `String` 的 case：`code`、`designTask`、`prototypeReference`（及非文本字段）。

### 4.3 Schema 与迁移

- `PageDocument.currentSchemaVersion = 2`
- `ProjectManifest.currentSchemaVersion` **本轮保持 1**（包级清单形状不变）
- 现有 `ProjectPackageMigrator` / `ProjectPackageValidator` 对 **manifest 与 page document 共用同一 `supportedSchemaVersion`**。M1B-3 必须拆分或扩展：
  - Manifest：仍只接受 `1`
  - Page document：接受 `1` 与 `2`；读到 `1` 时在解码后升为 `2` 并标记页面脏，随自动保存写出
- 解码兼容：v1 JSON 中文本字段为字符串 → `RichText(plain: string, marks: [])`；v2 为 `RichText` 对象
- 无效 marks（`start < 0`、`end > utf16Count`、`start >= end`、link 缺有效 href）：剥离；不阻断打开
- 不支持的 page schema（≥3 或 &lt;1）：继续抛 `schemaUnsupported`

## 5. 架构

| 单元 | 职责 |
|------|------|
| `RichText` / `TextMark` | 持久化与领域值 |
| `RichTextEditing`（Core 纯函数） | toggle mark、set link、normalize/merge、translate on splice |
| `RichTextCodec`（Editor） | `RichText` ↔ `NSAttributedString` |
| `BlockTextInput` | attributed 编辑、选区回调、快捷键 |
| `FormatBar` | 浮条 UI |
| `BlockEditorController` | 草稿 `RichText`、防抖提交、浮条状态 |
| `BlockCommands` / Store | 仍经 `updateBlockContent`；撤销粒度与文字防抖一致 |

领域层不依赖 AppKit。UI 只通过命令写回 `BlockContent`。

### 5.1 数据流

1. 打开页面 → 解码/迁移 → 行渲染为 attributed  
2. 用户编辑 / 改样式 → 本地草稿 `RichText` 或 attributed  
3. 停止输入 ~300ms 或结构命令前 flush → `updateBlockContent` → 撤销快照 + autosave  
4. ⌘Z → 现有 `undoLastBlockChange`

### 5.2 粘贴

本轮：从剪贴板取字符串（或仅映射系统粗体/斜体若极易得到）；不保证 HTML/RTF 保真。外链 URL 纯文本粘贴不自动变 link。

## 6. 错误处理

- 非法链接：不写入，提示可留在弹层内联文案
- 规范化失败：丢弃坏 mark，保留 plain
- 不支持富文本的块：忽略样式快捷键与浮条
- 保存失败：沿用现有保存状态与关闭前 flush

## 7. 验收

### 7.1 自动检查

- v1 字符串字段迁移为 `RichText(plain:, marks: [])`
- toggle bold/italic/code；再 toggle 取消
- link 读写 href；移除链接保留文字
- 越界 mark 规范化后为空或被裁剪
- 相邻同类型 mark 合并
- 防抖提交递增 `contentVersion`；⌘Z 还原样式
- 代码块等内容仍为纯 `String` 编解码

### 7.2 UI 验收

- 选区浮条与 ⌘B/I/E/K 可用
- 保存重开样式保留
- 桌面与 960×640 可用
- 中英文无障碍标签正确
- 拖拽手柄与斜杠在富文本块上仍可用

## 8. 非目标

- 下划线、删除线、颜色、高亮、字号、字体
- `@` 提及与反向链接（M1B-4）
- 全文搜索（M1B-5）
- Markdown 双向源码编辑
- 完整 HTML/Word 粘贴保真
- 多光标与协同

## 9. 后续

- M1B-4：`@` 提及与反向链接（已在 [M1B-4 设计](2026-07-10-m1b4-mentions-design.md) 中实现）
- M1B-5：搜索（索引 `plain`）
- 可选：粘贴映射增强、Markdown 输入规则（`**` 等）
