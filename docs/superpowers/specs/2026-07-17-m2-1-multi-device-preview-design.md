# M2-1 多设备只读预览设计

## 1. 目标

在 M1D 只读 Design 预览之上，用 **Phone / Tablet / Desktop** 分段切换同一份 `DesignDocument`；画板内容在设备逻辑视口内 **Fit（contain）缩放**，外层为简易标注框。本轮不改 `.notdiy` schema，不做 HTML 导出，不做真响应式重排。

完整 M2（多 Screen、组件、交互、导出）愿景保留，但本轮只交付 **M2-1**。

## 2. 已确认决策

- 范围：多设备只读预览（M2 第一刀）；导出与多 Screen 留给后续。
- 布局：分段切换 + **单 WebView**（非三板并排）。
- 数据：仍一份 `DesignDocument`；**无 schema / manifest 版本变更**。
- 渲染：相对设备逻辑视口 **Fit 缩放**（布局坐标不变）。
- 外观：简易圆角标注框 + 尺寸标签（如 `Phone · 390×844`）；无拟物设备皮肤。
- 默认设备：**Phone**（与现有 sample 根宽 390 一致）。
- 选中设备：会话内内存即可，**不持久化**。
- 技术：Core 视口常量 + JS `setViewport` + `DesignPreviewPane` 分段与设备框。

## 3. 用户体验

### 3.1 有 Design 时

- 工具栏：`Phone | Tablet | Desktop` 分段控件。
- 预览区：圆角描边框；框上标签为「设备名 · 宽×高」。
- 切换设备：立即更新框标签与 WebView 视口 Fit；不写盘。
- 内容完整落在框内（contain）；可能留边，不裁切画板。

### 3.2 空态 / 错误 / 未选页

- 不展示设备切换，或控件禁用。
- 文案与创建示例行为保持 M1D-1。

### 3.3 与 M1D-2 pending 并排

- 「当前 | 提案」两侧 **共用同一设备选中**。
- 切换设备时两侧同步 Fit。
- 窄窗上下堆叠规则不变。

## 4. 视口预设

```swift
public enum DesignPreviewDevice: String, CaseIterable, Equatable, Sendable {
    case phone
    case tablet
    case desktop

    public var size: CGSize {
        switch self {
        case .phone: return CGSize(width: 390, height: 844)
        case .tablet: return CGSize(width: 768, height: 1024)
        case .desktop: return CGSize(width: 1280, height: 800)
        }
    }
}
```

- 逻辑尺寸单位与 Design JSON 坐标一致（点/CSS px 1:1 语义）。
- 本轮写死上表；自定义尺寸非目标。

## 5. 渲染契约

### 5.1 JS

- 保留 `setDesign(doc)`：绝对定位渲染节点树。
- 新增 `setViewport({ width, height })`：
  - 逻辑视口 = 设备宽高。
  - `contentW/H` = 根 `frame` 的 width/height；若缺失则用节点包围盒。
  - `scale = min(viewportW / contentW, viewportH / contentH)`（含零保护）。
  - 内容居中 Fit；视口外裁剪外壳，画板本身不被裁切。
- 切换设备只需 `setViewport`，不必重载 HTML。

### 5.2 `DesignWebView`

- 增加 `device: DesignPreviewDevice`（默认 `.phone`）。
- `updateNSView`：ready 后推送 `setDesign` + `setViewport`。

### 5.3 原生壳

- `DesignPreviewPane` 持有 `@State private var previewDevice: DesignPreviewDevice = .phone`（或等价）。
- 分段控件绑定该状态；设备框展示 L10n 名称与 `Int(size.width)×Int(size.height)`。

## 6. 架构

| 单元 | 职责 |
|------|------|
| `DesignPreviewDevice` | Core：三档尺寸 |
| `DesignRenderer`（JS） | `setViewport` + Fit |
| `DesignWebView` | 桥接 design + device |
| `DesignPreviewPane` | 分段、设备框、pending 共用 device |
| L10n | `design.device.phone` / `tablet` / `desktop` 等 |

### 6.1 Schema

- 无 `.notdiy` schema 或 manifest 版本变更。

## 7. 错误处理

- Renderer 缺失 / JS 错误：沿用 M1D-1 提示。
- 非法或零尺寸根：Fit 时 scale 钳制为安全默认（如 1 或不渲染内容并 post error）；不得崩溃。
- 日志不含 API Key（本轮无新网络路径）。

## 8. 验收

### 8.1 自动检查

- `DesignPreviewDevice` 三档尺寸断言。
- 可选：纯函数 Fit scale 计算（给定 content 与 viewport → scale）的 ModelCheck。

### 8.2 UI 验收

- 切换设备：标签与框比例变化；内容 Fit 可见。
- Pending 并排时两侧设备同步。
- 空态不误导展示可用预览切换。
- 中英文 L10n；`swift build`、`NotionDIYModelChecks`、`check-app-launch.sh`。

## 9. 非目标

- Design JSON 多 `Screen` / schema 升版
- 真响应式重排、约束布局
- HTML/CSS/JS 导出（M2-2）
- 三设备并排、高保真设备皮肤
- 持久化上次所选设备
- 组件、交互、令牌

## 10. 后续

- M2-2：与预览同源的最小 HTML 导出
- 多 Screen schema 与分设备生成
- 可选宽屏三板并排
- 真响应式布局模型
