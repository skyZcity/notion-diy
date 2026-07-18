# M4-5 本地评审包 — 设计

## 1. 目标

将当前可达 Design 页导出为可离线分享的 `.notdiyreview` 目录包：多页 HTML 站点 + `review.json` 元数据（标题、导出时间、设备、页列表）。纯本地文件，无云同步。

## 2. 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 格式 | 目录包 `Name.notdiyreview/` | 与 `.notdiy` 一致；内含 HTML 站点可直接浏览器打开 |
| HTML | 复用 `DesignHTMLExporter.exportSite` | 与 M2-5 导出同源 |
| 页集合 | 复用 `DesignExportGraph` BFS | 与 HTML 导出一致 |
| 元数据 | 根目录 `review.json` | 轻量、可解码校验 |
| 面板 | `NSSavePanel` 选保存位置 | 与模板包导出一致 |

## 3. 产物结构

```text
MyReview.notdiyreview/
  review.json
  index.html
  page-<uuid>.html   # 可选，多页时
  renderer.js
```

### review.json

- `schemaVersion`
- `title`：评审标题（项目名 + 起始页）
- `exportedAt`
- `device`：`phone` / `tablet` / `desktop`
- `startPageID`
- `pages[]`：`pageID`、`name`、`fileName`

## 4. API

```swift
DesignReviewExporter.export(
    title: String,
    startPageID: UUID,
    pages: [DesignHTMLExportPage],
    device: DesignPreviewDevice,
    toPackageDirectory: URL,
    rendererJavaScript: String
) throws
```

## 5. 验收

- ModelChecks：导出结构、`review.json` 可 decode、含 `index.html`
- UI：Design 工具栏「导出评审包…」；取消不写盘
- `swift build && swift run NotionDIYModelChecks`

## 6. 非目标

- 云上传、评论同步、diff 标注、加密签名
