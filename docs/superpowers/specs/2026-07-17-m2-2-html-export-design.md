# M2-2 最小 HTML 导出设计

## 1. 目标

将当前页的 `DesignDocument` 导出为可离线打开的静态站点（`index.html` + `renderer.js`），渲染逻辑与应用内预览同源。本轮不做交互、不多 Screen、不打包资源哈希管线。

完整 M2 愿景保留，但本轮只交付 **M2-2**。

## 2. 已确认决策（自动采用推荐项）

- 导出对象：选中页关联的 Design；无设计则禁用并提示。
- 输出：用户选择的**文件夹**内写入 `index.html`、`renderer.js`（覆盖同名文件需确认或写入子目录——本轮：导出到用户指定目录，若已有 `index.html` 则失败提示，避免静默覆盖）。
- 视口：使用当前预览设备（`DesignPreviewDevice`）；默认 Phone。
- 技术：Core `DesignHTMLExporter` 纯函数写盘；App 菜单/预览工具栏触发 `NSOpenPanel` 选目录。
- 无 `.notdiy` schema 变更。

## 3. 用户体验

- Design 工具栏按钮「导出 HTML…」；菜单 `File` 下也可放同命令（有项目且有设计时可用）。
- 选目录 → 写入文件 → 可选在 Finder 中显示（`NSWorkspace.activateFileViewerSelecting`）。
- 取消面板：无操作。无设计 / 未选页：按钮禁用。

## 4. 导出产物

```
<chosen-dir>/
  index.html      # 嵌入 Design JSON + 调用 setDesign/setViewport
  renderer.js     # 与 Bundle DesignRenderer/renderer.js 一致
```

`index.html` 在 DOM ready 后：

```js
window.__notiondiy.setDesign(<embedded JSON>);
window.__notiondiy.setViewport({ width: <deviceW>, height: <deviceH> });
```

页面样式：浅灰背景，stage 水平垂直居中（与预览可读性一致）。不依赖 `webkit.messageHandlers`（renderer 已有守卫）。

## 5. Core API

```swift
public enum DesignHTMLExporter {
    public static func export(
        document: DesignDocument,
        device: DesignPreviewDevice,
        toDirectory directory: URL,
        rendererJavaScript: String
    ) throws
}

public enum DesignHTMLExportError: Error, Equatable {
    case directoryMissing
    case outputExists
    case encodingFailed
    case writeFailed
}
```

校验：`document.validate()` 失败 → 抛/返回错误（Store 层先 validate）。

## 6. 架构

| 单元 | 职责 |
|------|------|
| `DesignHTMLExporter` | 生成 HTML 字符串并写文件 |
| `ProjectFilePanels.pickExportDirectory` | 选目录 |
| `ProjectWorkspaceStore` / Pane | 取 design + device，读 Bundle renderer，调用 exporter |
| L10n | `design.export.*` |

## 7. 验收

- ModelChecks：临时目录导出 sample → 存在两文件；HTML 含 design id/name；含 setViewport 宽高；已存在 index.html 时 `.outputExists`
- UI：有设计可导出；取消无写盘
- `swift build`、`NotionDIYModelChecks`

## 8. 非目标

- 交互/跳转、多设备多 HTML、CSS 拆分、资源拷贝、zip、自动打开浏览器
- Design schema 变更

## 9. 后续

- M2-3：基础点击跳转（若模型扩展）
- 导出与预览像素级 diff 检查
- 多 Screen / 组件
