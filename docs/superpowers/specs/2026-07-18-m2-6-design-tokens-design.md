# M2-6 设计令牌 — 设计

## 目标

Design 文档可定义命名颜色令牌；节点 `fill` 可用 `$tokenName` 引用；预览与 HTML 导出解析为具体色值。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | `DesignDocument` v4 + `tokens[]` | 与 designs/*.json 同文件 |
| 引用 | `fill: "$accent"` | 不改节点结构，兼容字面量 `#hex` |
| 解析时机 | 预览/导出前 `DesignTokenResolver` | renderer 无需感知令牌 |
| 编辑 | 预览栏简易令牌列表 | 最小可用，不做完整令牌工作室器 |

## 非目标

- 组件/变体、语义色阶、暗色主题切换、数字/间距令牌 UI
