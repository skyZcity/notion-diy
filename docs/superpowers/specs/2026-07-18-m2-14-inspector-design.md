# M2-14 设计检查器 — 设计

## 目标

预览中点选节点，侧栏检查器可编辑 `fill` / `text` / `x` / `y` / `width` / `height` 并写回 `DesignDocument`。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 选中 | 无链接点击；有链接时 **Option+点击** 选中 | 与 M2-3/M2-4 导航并存 |
| Bridge | `selectNode { nodeID }` | 与 `openPage` / `openURL` 一致 |
| 高亮 | renderer `setSelectedNode` 蓝色 outline | 轻量反馈 |
| 写回 | `ProjectWorkspaceStore.updateDesignNode` | 复用 `apply` + `dirtyDesignIDs` |
| 查找 | `DesignDocument.findNode` / `replaceNode` | 纯函数可测 |
| Schema | **不 bump** | 仅编辑既有字段 |
| UI 状态 | `PreviewDeviceState`（`ObservableObject`） | 避免 `@State` / CLT 宏问题 |

## 范围

1. `renderer.js`：`data-node-id`、点击 post `selectNode`、可选 outline
2. `DesignWebView`：`onSelectNode`、`selectedNodeID` → `setSelectedNode`
3. `DesignPreviewPane`：选中时展示检查器表单
4. `ProjectWorkspaceStore`：`designNode(id:)`、`updateDesignNode(id:mutate:)`
5. 组件实例展开后保留实例根 `id`，便于选中实例节点

## 非目标

- 拖拽改位、多选、组件库内子节点编辑（展开后子树 ID 仍 remap）
- 编辑 `linkURL` / `responsive` / 令牌字段
- 云同步、schema v12

## 验收

- 点选 Title / Button 实例可改字段并刷新预览
- 带链接节点 Option+点击可选中
- `swift build && swift run NotionDIYModelChecks`
