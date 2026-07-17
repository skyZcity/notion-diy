# M3-3 数据库看板视图 — 实施计划

## 任务

1. `DatabaseDocument` schema v3：`viewKind` / `boardGroupPropertyID`
2. `DatabaseBoard` 分栏（基于 `visibleRows`）
3. Store：`setDatabaseViewKind` / `setBoardGroupPropertyID`
4. `DatabaseTableView` 切换 + `DatabaseBoardView`
5. Checks + README

## 验证

```bash
swift build
swift run NotionDIYModelChecks
```
