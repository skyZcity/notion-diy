# 剩余路线图交付清单（本地优先）

依据产品设计 M2/M4，排除云同步、账号、在线模板市场。

| ID | 内容 | 完成标准 |
|----|------|----------|
| M2-13 ✅ | 响应式约束 | 节点可按 Phone/Tablet/Desktop 覆盖布局；预览/导出按设备应用 |
| M2-14 ✅ | 设计检查器 | 预览点选节点，侧栏改 fill/text/尺寸并写回 |
| M2-15 ✅ | 描边与透明度 | Design schema v12；`opacity` / `stroke` / `strokeWidth` |
| M2-16 ✅ | 项目组件库 | `components/*.json`；跨设计页共享；document 覆盖同 ID |
| M2-17 ✅ | 编辑/播放 + 检查器字段 + 拖拽改位 | 默认编辑；播放恢复链接；mouseup 写回 x/y；无 schema bump |
| M2-18 ✅ | 设计局部编辑撤销 | updateDesignNode 入 designUndoStack；检查器 400ms 合并；拖拽不合并 |
| M2-19 ✅ | 设计 redo | designRedoStack；undo 推 redo；新写回清 redo；菜单栈非空则 redo |
| M1B-6 ✅ | 块编辑 redo | PageDocument.redoStack 不落盘；undo 推 redo；菜单 kind 优先 |
| M1B-7 ✅ | 块 redo 前 flush draft | Controller.redo 先 flushDraft 再 redoBlockChange；菜单同源 |
| M0-R ✅ | 本地 .app 打包 | `package-app.sh` → `NotionDIY.app`；Info.plist + 资源；ad-hoc 签名 |
| M0-U ✅ | `.notdiy` UTI | 导出 package UTI；Finder/`open` 打开项目 |
| M0-I ✅ | 应用图标 | `AppIcon.icns` + `CFBundleIconFile`；打包脚本复制 |
| M0-S ✅ | 工作区简洁壳层 | HSplitView；显隐/独占/宽度持久化；designs/ 建目录 |
| M0-T ✅ | 主题与壳层视觉 | WorkspaceChrome；克制 Glass；编辑器/预览/AI/空状态 |
| M4-3 ✅ | 插件边界 | `plugins/*.json` 清单 + 只读能力声明；无任意代码执行 |
| M4-4 ✅ | 可选生成器 | Design → SwiftUI / React 源码文本导出 |
| M4-5 ✅ | 本地评审包 | 导出 `.notdiyreview`（多页 HTML + meta） |

每项：`swift build` + `swift run NotionDIYModelChecks` → 合本地 main → cumulative PR。
