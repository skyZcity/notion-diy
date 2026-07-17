# M3-1 最小本地数据库 — 设计

## 目标

在本地 `.notdiy` 项目中提供最小可用的数据库页：属性 schema、行数据、表格视图。不引入看板/日历、公式、关联、云同步。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 绑定方式 | `PageRecord.databaseID` → `databases/<id>.json` | 与 `designID` 对称，复用页面树 |
| 页面互斥 | 有 `databaseID` 时中央区显示表格，不显示块编辑器 | 避免双编辑器混淆 |
| 属性类型 | `title` / `text` / `number` / `checkbox` | 覆盖最小录入场景 |
| Manifest | 不 bump（可选字段向后兼容） | 与 `designID` 一致 |
| Database schema | `DatabaseDocument.currentSchemaVersion = 1` | 独立演进 |
| 默认 schema | Name (title) + Notes (text) + Done (checkbox) | 新建即可用 |
| 删除策略 | 回收页面后数据库文件可残留 | 与 design 一致；清理留给后续 |

## 模型

```text
DatabaseDocument
  schemaVersion, id, pageID
  properties: [DatabaseProperty]
  rows: [DatabaseRow]
  createdAt, updatedAt

DatabaseProperty { id, name, type, position }
DatabaseRow { id, cells: [propertyID: DatabaseCellValue], position, createdAt, updatedAt }
DatabaseCellValue { text?, number?, checkbox? }  // 按 property.type 解释
```

## 持久化

```text
Project.notdiy/
  databases/<databaseID>.json
```

- `databases/` 非必需目录；打开时缺失则视为无数据库；写入时按需创建。
- `ProjectSession` 增加 `dirtyDatabaseIDs`，与 designs 同路径 autosave。

## UI

- 侧栏：`tablecells` 图标；「新建数据库」按钮。
- 中央：`DatabaseTableView`（SwiftUI `Table`）— 编辑单元格、添加行、添加列（text/number/checkbox）。
- 设计预览栏：数据库页无设计时保持现有空态。

## 非目标（本切片）

- 看板 / 日历 / 筛选排序视图
- 公式、关联、rollup
- 行打开为子页面
- 数据库模板
