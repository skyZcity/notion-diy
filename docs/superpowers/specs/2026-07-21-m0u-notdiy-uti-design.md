# M0-U `.notdiy` UTI — 设计

## 目标

在 `NotionDIY.app` 中注册 `.notdiy` 为目录包文档类型，使 Finder / `open` 双击可打开项目。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| UTI | `city.skyz.notiondiy.project` | 与 bundle id 同前缀 |
| 形态 | `com.apple.package` + `public.directory` + `LSTypeIsPackage` | `.notdiy` 是目录包 |
| 打开路径 | `NSApplicationDelegate` open URLs + SwiftUI `onOpenURL` | 覆盖冷启动与已运行两种场景 |
| 校验 | 打开前 `ProjectPackageValidator.isValidPackage` | 避免误开普通文件夹 |

## 非目标

- 自定义图标、`.notdiytpl` / `.notdiyreview` UTI、Launch Services 强制重置脚本
