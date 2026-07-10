# NotionDIY

NotionDIY 是一个原生、本地优先的 macOS 知识与 AI 原型工作台。

## 文档

- [产品与系统设计](docs/superpowers/specs/2026-07-10-notion-diy-product-design.md)
- [M0 Foundation Stability 实施计划](docs/superpowers/plans/2026-07-10-m0-foundation-stability.md)

## 环境要求

- macOS 15 或更高版本
- Swift 6
- 推荐使用提供 SwiftUI 构建能力的完整 Xcode
- 仅当当前 Command Line Tools 确实包含所需 SwiftUI 宏插件，并与 Swift 及 macOS SDK 匹配时，才可使用独立 Command Line Tools

Apple 工具链会持续更新，建议使用彼此匹配的 Swift、SDK 和开发者目录，不限定为某个唯一的 Xcode 或 Command Line Tools 版本。

## 启动

在项目根目录通过 SwiftPM 启动：

```sh
swift run NotionDIY
```

也可以在 Xcode 中打开 `Package.swift`，选择 `NotionDIY` scheme，然后按 `⌘R` 运行。

## 验证

在项目根目录依次运行：

```sh
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

启动检查脚本会短暂启动应用，并通过 System Events 查询目标进程及窗口，验证至少存在一个未最小化的主窗口或焦点窗口，且应用可见并位于前台；检查结束后会关闭该进程。macOS 可能要求为当前终端授予 Automation（自动化）或辅助功能权限。若拒绝授权，脚本可能报告窗口隐藏或应用未在前台，但这不等同于应用本身启动失败。

## SwiftPM GUI 应用说明

SwiftPM 的裸 executable 不会自动获得标准 `.app` bundle 的完整激活行为。当前项目通过一次性的 AppKit activation 适配，使终端运行的可执行文件能够切换为常规 GUI 应用、激活到前台并显示窗口。

正式分发时应构建标准 `.app`，并提供 `Info.plist`、应用图标、bundle identifier 和代码签名，而不是直接分发 SwiftPM 裸可执行文件。

## 工具链排错

如果构建时看到缺失 `SwiftUIMacros` 的错误，先检查当前开发者目录：

```sh
xcode-select -p
```

这通常表示当前选中的独立 Command Line Tools 不提供 SwiftUI 宏插件，或工具链与 Swift/macOS SDK 不匹配。通常应安装或使用完整 Xcode 的 Developer 目录，而不是反复更新独立 Command Line Tools。若已安装完整 Xcode，可仅对当前命令指定开发者目录：

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build
```

`/Applications/Xcode.app` 是默认安装路径；使用 Xcode Beta 或自定义安装位置时，请替换为实际路径。也可以由用户自行切换 `xcode-select`。项目的构建或启动流程不会修改用户的 `xcode-select` 配置。

## 项目结构

- `Sources/NotionDIY/App/`：应用入口、场景与窗口激活
- `Sources/NotionDIY/Features/Prototype/`：原型工作区、AI 对话、预览画布与文件树
- `Sources/NotionDIY/DesignSystem/`：共享材质、样式与 Liquid Glass 兼容辅助
- `Sources/NotionDIYCore/Domain/`：与界面解耦的核心领域模型
- `Tests/NotionDIYModelChecks/`：可执行的模型检查
