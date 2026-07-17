# M3-1 最小本地数据库 — 实施计划

## 任务

### 1. Core 模型
- 新建 `DatabaseDocument.swift`
- `PageRecord.databaseID`
- `ProjectState.databaseDocuments` / `databaseIssues` / `schemaMigratedDatabaseIDs`

### 2. 持久化
- Paths / Reader / Writer / Session / `ProjectPackageSaving`
- `dirtyDatabaseIDs` 贯穿 autosave

### 3. 命令
- `ProjectCommands.createDatabasePage`
- Store：`createDatabasePage`、`addDatabaseRow`、`updateDatabaseCell`、`addDatabaseProperty`

### 4. UI
- `PageTreeNode.isDatabase`
- `PageTreePane` 图标 + 新建按钮
- `BlockEditorView` 路由到 `DatabaseTableView`

### 5. 检查与文档
- `DatabaseChecks.swift` + main
- Persistence round-trip 一条
- README 当前交付状态

## 验证

```bash
swift build
swift run NotionDIYModelChecks
```
