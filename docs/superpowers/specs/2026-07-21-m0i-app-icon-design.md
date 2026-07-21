# M0-I 应用图标 — 设计

## 目标

为 `NotionDIY.app` 提供 Dock / Finder 可见的自定义图标（`AppIcon.icns`）。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 主图 | `Support/AppBundle/AppIcon-1024.png` | 可重建各尺寸 |
| 产物 | `AppIcon.icns` + `CFBundleIconFile=AppIcon` | 标准 macOS app 图标 |
| 重建 | `Scripts/build-app-icon.sh` | `sips` + `iconutil` |
| 视觉 | 墨青 N 字 + 纸张/蓝图网格 | 知识工作台 + 原型画板，避免泛紫 AI 风 |

## 非目标

- Asset Catalog / Xcode asset，文档类型专用图标，多外观（dark/tinted）变体
