# M0-R 本地 .app 打包 — 设计

## 目标

用 SwiftPM 产物组装可双击启动的 `NotionDIY.app`（Info.plist + bundle id + 资源 bundle），便于本地分发与 Finder/Dock 启动。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 组装方式 | `Scripts/package-app.sh` | 不引入 Xcode 工程，贴合现有 SPM 工作流 |
| Bundle ID | `city.skyz.NotionDIY` | 稳定标识，与仓库归属一致 |
| 资源 | 复制 `NotionDIY_NotionDIY.bundle` 到 `Contents/Resources` 与 `MacOS` 旁 | 覆盖 Bundle.module 在 .app / 旁路布局下的查找路径 |
| 签名 | 默认 ad-hoc `codesign -s -` | 降低本地 Gatekeeper 摩擦；非发布签名 |
| 校验 | `Scripts/check-app-bundle.sh` | 结构与 plist 键检查，无需 GUI 自动化 |

## 非目标

- Developer ID / 公证、App Store、自定义图标、`.notdiy` UTI 注册、安装器/DMG
