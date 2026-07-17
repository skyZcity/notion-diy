# M4-1 本地模板 — 设计

## 目标

把当前页面（块）或数据库（schema）另存为项目内模板，并可从模板新建页面/数据库页。纯本地 `templates/`，无云同步。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 存储 | `templates/<id>.json` | 与 designs/databases 一致 |
| Manifest | 不 bump | folder-only |
| 种类 | `page` / `database` | 覆盖主工作流 |
| 数据库模板 | 保存 schema+views，**不含行** | 避免脏样本数据 |
| 应用时 | 全量重映射 UUID | 避免 ID 冲突 |
| UI | 侧栏右键「另存为模板」；顶栏「从模板新建」菜单 | 最小入口 |

## 模型

```text
TemplateDocument { schemaVersion=1, id, name, kind, blocks, database?, createdAt, updatedAt }
TemplateMaterializer.remapBlocks / remapDatabase
```

## 非目标

- 全局用户级模板库、模板市场、带 Design 画板的模板、导入导出 zip
