# M2-4 页间原型跳转设计

## 1. 目标

为 `DesignNode` 增加可选 `linkPageID`；预览中点击后切换到目标页（并显示其 Design）。导出 HTML 本轮：若带 `linkPageID`，写成同目录 `page-<uuid>.html` 多页导出的最小集——**为控制范围，M2-4 只做应用内跳转**；导出仍优先 `linkURL`，`linkPageID` 在导出中忽略（或写 `#page-<uuid>` 无跳转）。自动推荐：**应用内跳转优先；导出忽略 linkPageID**。

## 2. 决策

- 字段：`linkPageID: UUID?`
- 优先级：有 `linkPageID` 且目标页存在 → 页间跳转；否则回退 `linkURL`（M2-3）
- Schema：DesignDocument **v3**；读 1…3；加载时升到 3
- 预览：JS `post("openPage", { pageID })` → Store `selectPage(id)`（已有）
- 目标页无设计：仍切页，Design 区空态
- 目标页不存在：忽略点击（可 toast，本轮静默）
- Sample：不强制第二页；checks 用构造数据
- AI 整份替换可带 `linkPageID`

## 3. 验收

- ModelChecks：v2 解码升 v3；linkPageID round-trip；优先级（page 优于 url）
- UI：点击带 linkPageID 的节点 → selectedPageID 变化
- build + ModelChecks

## 4. 非目标

- 导出多页站点、返回栈/转场、热区编辑器
