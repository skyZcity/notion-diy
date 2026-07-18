# M4-3 插件边界 — 设计

## 目标

项目包内 `plugins/*.json` 存放插件清单；应用只读加载并展示能力声明。**禁止任意代码执行**——能力仅为字符串标签（如 `export.html`、`generator.react`），供后续 M4-4 等内置生成器路由使用。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 存储 | `plugins/<id>.json` | 与 `templates/` 一致；folder-only，不 bump manifest |
| 模型 | `PluginManifest` | id/name/version/capabilities/description? |
| ID | 文件名安全 slug | 避免路径穿越；与磁盘文件名一致 |
| 能力 | 非空字符串数组 | 声明式；无脚本字段 |
| 加载 | 校验失败记入 `pluginIssues` | 与 template/design 容错一致 |
| UI | 侧栏只读 DisclosureGroup | 列出已加载插件与能力 |
| 执行 | **无** | 本里程碑不解释或运行插件代码 |

## 模型

```text
PluginManifest { schemaVersion=1, id, name, version, capabilities[], description? }
```

## 非目标

- 插件市场、签名校验、动态库/JS 沙箱加载
- 插件配置 UI、热插拔运行时
- M4-4 生成器实现（仅声明边界）
