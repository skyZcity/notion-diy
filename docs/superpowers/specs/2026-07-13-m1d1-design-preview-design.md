# M1D-1 Design JSON 与只读画板预览设计

## 1. 目标

为每个笔记页支持关联一份最小 Design JSON（`frame` / `text` / `rect`），持久化到 `.notdiy/designs/`，并在中央区分栏用 WKWebView **只读**渲染。可一键创建带示例节点的画板。本轮不接 AI 生成、不做检查器编辑、不多设备。

完整「AI 生成画板 / 多设备 / 导出」愿景保留，但本轮只交付 **M1D-1**。

## 2. 已确认决策

- 范围：模型 + 持久化 + WKWebView 只读预览 + 示例创建。
- 布局：`Pages | Notes | Design preview | AI`（笔记与画板并排）。
- 关联：每页可选一个 Design（`PageRecord.designID`）。
- 节点：仅 `frame`、`text`、`rect`。
- 空态：一键创建示例画板（标题 text + 蓝色 rect）。
- 技术：Core `DesignDocument`；manifest schema 1→2；本地 HTML 渲染器 + `setDesign` 消息。

## 3. 用户体验

### 3.1 布局

- 打开项目后，中央主区分栏：左侧块编辑器，右侧 Design 预览（可设最小宽度，过窄时允许预览折叠或压缩——本轮至少保证桌面默认宽度下并排可读）。
- AI 对话仍在最右侧。

### 3.2 空态与创建

- 选中页且 `designID == nil`：预览显示空态文案 +「创建示例画板」。
- 点击后：生成 `DesignDocument` 示例、写入 `designs/<id>.json`、更新该页 `designID`、标脏并进入 autosave；WebView 立即渲染。

### 3.3 有 Design

- 加载对应 JSON，注入渲染器；固定单画板逻辑视口宽 **390**（示例 frame 与此一致）。
- 只读：无选中、无拖拽改属性、无检查器。
- 切换选中页：切换预览内容或回到空态。

### 3.4 错误

- JSON 损坏 / 文件缺失：原生错误提示；可选「重新创建示例」。
- WebView 加载失败：提示重载；不影响笔记编辑。

## 4. 数据模型

```swift
public struct DesignDocument: Equatable, Sendable, Codable {
    public var schemaVersion: Int   // current = 1
    public var id: UUID
    public var pageID: UUID
    public var name: String
    public var root: DesignNode     // must be .frame
}

public enum DesignNodeType: String, Codable, Equatable, Sendable {
    case frame, text, rect
}

public struct DesignNode: Equatable, Sendable, Codable {
    public var id: UUID
    public var type: DesignNodeType
    public var name: String?
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var text: String?
    public var fontSize: Double?
    public var fill: String?
    public var cornerRadius: Double?
    public var children: [DesignNode]
}
```

### 4.1 校验

- `schemaVersion` 受支持（本轮仅 1）。
- `root.type == .frame`。
- 子节点仅允许 `text` / `rect` / `frame`（本轮示例不嵌套 frame；若出现嵌套 frame 允许一层或全部允许树——**允许任意深度 frame/text/rect**，未知 type **校验失败**）。
- id 在文档内唯一。

### 4.2 示例工厂

- root frame：如 390×844，浅底。
- child text：页面标题或「Sample」。
- child rect：主色按钮占位。

### 4.3 Manifest

- `ProjectManifest.currentSchemaVersion = 2`
- `PageRecord.designID: UUID?`
- 打开：manifest schema 1 → 升为 2，所有页 `designID = nil`，标脏。
- 包内 `designs/` 目录；保存时写/更新对应 JSON；删除页进回收站时本轮 **保留** design 文件（避免复杂级联；可选后续清理）。

### 4.4 Web 桥

- 资源：App bundle 或 SwiftPM 资源中的 `design-renderer/index.html` + JS。
- 原生 → Web：`setDesign(documentJSON)`。
- Web → 原生：`ready`、`error`（字符串）。
- 渲染：绝对定位按 x/y/width/height；text 显示文字；rect 显示 fill/圆角。

## 5. 架构

| 单元 | 职责 |
|------|------|
| `DesignDocument` / `DesignNode` | Core 模型与校验、示例工厂 |
| Manifest v2 + migrator | `designID` 映射 |
| Reader/Writer | `designs/*.json` 读写 |
| `ProjectWorkspaceStore` | 选中页 Design、创建示例、dirty |
| `DesignWebView` | WKWebView 宿主 |
| `DesignPreviewPane` | 空态 / 错误 / WebView |
| `OpenedProjectWorkspaceView` | 分栏布局 |

数据流：选中页 → 读 designID → 加载 JSON → `setDesign` → 渲染；创建示例 → 写文件 + 更新 manifest → 刷新。

## 6. 错误处理

- 校验失败：不写入；提示。
- 磁盘读写失败：沿用项目保存错误态。
- 渲染错误：显示 Web 回报的 message；可重载 WebView。
- 不把无关密钥写入 Design JSON。

## 7. 验收

### 7.1 自动检查

- Design 编解码与校验（非法 type、非 frame root、重复 id）
- 示例工厂通过校验
- Manifest v1→v2 迁移保留页并含 `designID` 字段（nil）
- （可选）design 文件 round-trip

### 7.2 UI 验收

- 分栏；创建示例后可见 text+rect
- 切页切换；缺失/损坏提示
- `swift build`、`NotionDIYModelChecks`、`check-app-launch.sh`
- 中英文 L10n（`design.*`）

## 8. 非目标

- AI 生成 / Design ChangeSet
- 检查器、画布点选编辑、缩放工具完备性（基础 fit 即可）
- 多设备画板、交互、组件、令牌
- HTML 导出（M2）
- 回收站级联删除 designs（后续）

## 9. 后续

- M1D-2：AI Design ChangeSet + 确认刷新预览
- M2：多设备与导出
- Design 与回收站生命周期对齐
