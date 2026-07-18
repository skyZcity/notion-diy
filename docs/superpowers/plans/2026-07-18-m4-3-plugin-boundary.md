# M4-3 插件边界 — 实施计划

1. `PluginManifest` + `validate`
2. `plugins/` 目录读写；`ProjectPackageReader` / `Writer` / `Session` 集成
3. 侧栏只读「插件」DisclosureGroup
4. `PluginChecks`：encode/decode、非法清单拒绝、加载往返
5. README

```bash
swift build && swift run NotionDIYModelChecks
```
