# M2-5 多页 HTML 导出设计

## 1. 目标

导出时收集从当前页 Design 出发、经 `linkPageID` 可达且有 Design 的页面，写入多页静态站点；导出 HTML 内点击页链跳转到对应 `page-*.html` / `index.html`。

## 2. 决策（自动推荐）

- 闭包：BFS `linkPageID`，只含「存在于 manifest 且有可用 Design」的页；缺设计的链忽略。
- 文件：`index.html` = 起始页；其它页 `page-<uuid>.html`；共用 `renderer.js`。
- 导出注入 `window.__notiondiyPageFiles = { "<uuid>": "index.html"| "page-….html", ... }`。
- renderer：非 WK 时若有 `linkPageID`，查表 `location.href = file`；无表项则忽略。
- 已有输出文件任一存在 → `.outputExists`。
- 单页（无外链页）行为与 M2-2 兼容（仅 index + renderer）。
- 无 schema 变更。

## 3. API

```swift
public struct DesignHTMLExportPage: Equatable, Sendable {
    public var pageID: UUID
    public var document: DesignDocument
}

// 扩展/替换 export 为：
DesignHTMLExporter.exportSite(
    startPageID: UUID,
    pages: [DesignHTMLExportPage],
    device: DesignPreviewDevice,
    toDirectory: URL,
    rendererJavaScript: String
) throws
```

App：从当前 design BFS 组装 `pages`，再调用。

## 4. 验收

- Checks：两页互相 linkPageID → 导出 3 文件（index、page-uuid、renderer）；HTML 含 pageFiles；单页仍 2 文件
- UI：导出后浏览器可点页链跳转
- build + ModelChecks

## 5. 非目标

- 导出整个项目所有页、资源拷贝、返回栈 UI
