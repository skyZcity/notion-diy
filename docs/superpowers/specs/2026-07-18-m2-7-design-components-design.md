# M2-7 设计组件 — 设计

## 目标

Design 文档可定义命名组件；画布用 `instance` 节点引用组件；预览与 HTML 导出前展开为普通节点树。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | `DesignDocument` v5 + `components[]` | 与 designs/*.json 同文件 |
| 实例 | `type: instance` + `componentID` | renderer 不感知；展开后只剩 frame/text/rect |
| 展开时机 | 预览/导出前先组件再令牌 | 组件内 `$token` 仍可解析 |
| 尺寸 | 实例的 x/y/width/height 覆盖组件根 | 放置与缩放最小可用 |
| 编辑 | 预览栏组件列表 + 插入实例 | 不做完整组件工作室器 |

## 非目标

- 变体、覆盖属性、嵌套编辑器、跨文档组件库
