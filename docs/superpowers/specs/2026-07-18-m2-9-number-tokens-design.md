# M2-9 数字/间距令牌 — 设计

## 目标

Design 文档可定义命名数字令牌；节点可通过 `widthToken` 等字段引用 `$name`；预览/导出解析为具体数值。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| Schema | v7 + `numberTokens[]` | 与颜色令牌并列 |
| 引用字段 | `xToken`/`yToken`/`widthToken`/`heightToken`/`fontSizeToken`/`cornerRadiusToken` | 保留 Double 字面量兼容旧文档 |
| 解析 | 组件展开后再解析颜色与数字 | 实例上的 token 覆盖会传到展开根 |
| 导出 | 解析后清空 `*Token` 字段 | renderer 只吃数字 |

## 非目标

- 主题切换、响应式断点令牌、表达式运算
