# M2-8 组件变体 — 设计

## 目标

组件可定义命名变体；实例可选 `variantID`；预览/导出展开时使用对应变体树（缺省用组件默认 `root`）。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | `DesignDocument` v6；`DesignComponent.variants[]` | 兼容 v5（无 variants 时为空） |
| 默认 | 组件 `root` 仍为默认变体 | 旧实例无需改字段 |
| 实例 | 可选 `variantID` | 指向同一组件内变体 |
| 展开 | 解析器按 variant 选树再 remap | renderer 仍不感知组件 |

## 非目标

- 属性覆盖、响应式变体、跨组件共享变体、完整变体编辑器
