# P2 JSON 契约与编译管线设计

日期：2026-07-27  
状态：已实施

对应进度文档：`docs/2026-07-26-project-progress-and-optimization.md`

## 1. 背景

当前 `propose_design_document` 要求模型直接生成完整的持久化
`DesignDocument`。模型必须同时维护 UUID、schemaVersion、递归节点树、组件与变体
引用以及大量几何属性，但工具 Schema 只约束了少量顶层字段。

现有解码链通过补括号、截取平衡前缀、移动属性、补默认几何、转换节点类型、
重写 UUID 和降级 instance 等方式提高了解码成功率。这些修复能够恢复部分样本，
但也可能改变节点树、几何或组件语义，且当前成功结果没有向用户说明发生了什么。

P2 的目标是把该流程从“尽量修到能解码”升级为“可解释、可度量、可拒绝”。

## 2. 已确认的产品决策

1. 采用渐进兼容策略：
   - 新的 AI 生成路径使用紧凑 Design IR；
   - 旧的完整 `DesignDocument JSON` 继续作为历史兼容输入。
2. 采用一次性重构方案：工具契约、IR 编译器、旧 JSON 兼容、四态结果、修复报告和
   测试迁移在同一个 P2 开发周期完成。
3. 保持本地优先：
   - 解析统计只保存在本地；
   - 用户点击应用前，不把提案写入项目数据；
   - JSON 失败后不自动改用 HTML。
4. 持久化输出仍为现有 `DesignDocument schemaVersion 12`，本次不迁移用户项目文件。

## 3. 目标与非目标

### 3.1 目标

- 为新 AI 生成路径提供紧凑、完整、机器可校验的 Design IR Schema。
- 把 UUID 分配、引用解析、默认值和范围验证移入客户端编译器。
- 统一产生 `strict`、`normalized`、`recovered`、`rejected` 四种解析状态。
- 对每次标准化或恢复生成结构化 diagnostics。
- 对存在语义歧义或数据丢失风险的输入明确拒绝。
- 继续读取现有完整 DesignDocument tool arguments 和真实 fixtures。
- 用 golden semantic snapshot 验证节点树、文字、几何、颜色和引用未被意外改变。
- 将 HTML fallback 变为用户可见、用户主动选择的路径。

### 3.2 非目标

- 不改变 `DesignDocument` 的本地持久化结构或 schemaVersion。
- 不增加云同步、账号、协作或外部遥测。
- 不把 HTML 设为默认设计格式。
- 不在 P2 扩展新的渲染节点类型。
- 不保留会静默丢弃节点或猜测组件语义的旧修复行为。

## 4. 总体架构

```text
AI 工具参数
   ↓
输入格式识别
   ├─ 新 Design IR → 严格解码 → IR 编译器
   └─ 旧 DesignDocument → 兼容解码 → 受控标准化/恢复
   ↓
统一语义校验
   ↓
strict / normalized / recovered / rejected
   ↓
提案卡片 → 用户确认 → 应用
```

新 AI 工具契约只向模型暴露 Design IR。兼容解码器仍识别旧的
`{ "pageID": "...", "document": { ... } }` 结构，包括历史上出现过的
`document` JSON 字符串，但后者必须记录为恢复行为。

两个输入分支最终都返回统一的 `DesignDecodeOutcome`，提案界面不再通过“是否抛错”
来推断结果是否可靠。

## 5. Design IR v1

### 5.1 顶层结构

```json
{
  "version": 1,
  "pageID": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
  "name": "Landing",
  "viewport": {
    "width": 390,
    "height": 844
  },
  "root": "screen",
  "nodes": [
    {
      "key": "screen",
      "kind": "frame",
      "layout": {
        "x": 0,
        "y": 0,
        "width": 390,
        "height": 844
      },
      "style": {
        "fill": "#F5F5F7"
      },
      "children": ["title"]
    },
    {
      "key": "title",
      "kind": "text",
      "text": "Hello",
      "layout": {
        "x": 24,
        "y": 48,
        "width": 342,
        "height": 44
      }
    }
  ]
}
```

### 5.2 设计原则

- 节点使用扁平表，父子关系通过 `children` key 数组表达，减少深层递归输出和流式
  截断风险。
- `key` 是单次 IR 文档内的人类可读稳定标识；模型不生成节点 UUID。
- `kind` 只允许 `frame`、`text`、`rect`、`instance`。
- `layout`、`style`、文字、链接和响应式覆盖按职责分组。
- 顶层可选支持颜色令牌、数值令牌、组件和组件变体；这些对象也使用 key 引用。
- 所有对象默认 `additionalProperties: false`，避免拼写错误被静默忽略。
- `pageID` 仍为必填，用于防止提案应用到错误页面。
- `version` 是 IR 契约版本，不等同于持久化 `DesignDocument.schemaVersion`。

### 5.3 引用规则

- `root` 必须引用一个 `frame` 节点。
- `children` 中的每个 key 必须存在且只能拥有一个父节点。
- instance 必须引用存在的 component key；variant key 必须属于对应 component。
- 页面链接继续使用页面 UUID，避免仅凭标题产生歧义。
- 未被 root、组件或变体引用的孤立节点视为错误，而不是静默丢弃。
- 重复 key、未知引用、多父节点和引用环均直接拒绝。

## 6. IR 编译器

编译器按以下阶段运行：

1. **Schema 校验**
   - 校验必填字段、字段类型、枚举、对象结构和额外字段。
2. **无歧义标准化**
   - 数字字符串转换为 Double；
   - 已登记的枚举别名转换为规范枚举；
   - 去除 BOM、NUL 和无语义首尾空白。
3. **索引与图校验**
   - 建立节点、组件和变体 key 索引；
   - 检查重复、未知引用、多父节点、孤立节点和环。
4. **确定性标识分配**
   - 以 `pageID + 对象类型 + key` 为命名空间输入生成稳定 UUID；
   - 相同 pageID、对象类型和 key 必须始终得到相同 UUID；
   - 不使用遍历顺序解决冲突。
5. **领域模型编译**
   - 将 IR 字段映射为 `DesignNode`、token、component、variant 和
     `DesignDocument`；
   - 应用文档明确规定的默认值；
   - 默认值必须生成 diagnostic，除非该默认值属于 IR Schema 的固定语义。
6. **现有业务校验**
   - 使用 `DesignChangeSetValidator` 和 `DesignDocument.validate` 做最终校验。

编译器不得执行括号补全、平衡前缀截取、节点类型猜测、instance 降级或默认整屏几何。

## 7. 旧 JSON 兼容路径

旧完整 DesignDocument 输入继续被识别，但修复规则按风险重新分类：

### 7.1 可安全标准化

- 去 BOM/NUL；
- 去末尾逗号；
- 数字字符串转换为数值；
- 已登记的枚举同义词映射；
- 标准 UUID 大小写和表现形式规范化。

### 7.2 可恢复但必须报告

- `document` 为可完整解析的嵌套 JSON 字符串；
- 明确可推导且不改变层级的缺省字段；
- 历史字段名到当前字段名的一对一迁移。

恢复结果必须保留原值、新值、字段路径和原因，并在应用前向用户显示。

### 7.3 必须拒绝

- JSON 截断或只能通过补闭合括号解析；
- 只能截取平衡前缀；
- 修复会丢失后半段对象或节点；
- 重复 ID 导致引用目标不明确；
- 移动孤立属性或猜测新的父子关系；
- 自动改变节点 type；
- instance 降级为 frame/rect；
- 非对称圆角压缩为单值；
- 缺失关键几何时填充 390×844 等猜测值。

## 8. 统一结果与 diagnostics

统一结果建议为：

```swift
struct DesignDecodeOutcome {
    let source: DesignInputSource
    let disposition: DesignDecodeDisposition
    let changeSet: DesignChangeSet?
    let diagnostics: [DesignDecodeDiagnostic]
    let metrics: DesignDecodeMetrics
}
```

状态语义：

- `strict`：输入完全符合 Schema，未发生标准化或修复。
- `normalized`：只发生无歧义转换，结果可直接应用。
- `recovered`：发生了明确、可追踪且不丢失主要语义的兼容恢复，必须展示报告并由
  用户明确确认。
- `rejected`：输入不完整、引用有歧义、结构非法或修复可能改变主要语义，不产生可
  应用的 `DesignChangeSet`。

每条 diagnostic 至少包含：

- 稳定代码；
- 严重级别；
- JSON 字段路径；
- 简短用户说明；
- 修复前值和修复后值（适用时）；
- 处理原因。

diagnostics 不包含 API key、完整对话或不必要的用户内容。

## 9. 提案界面

- `strict`：显示绿色“格式已验证”，沿用正常应用流程。
- `normalized`：显示中性“已标准化”，提供可展开的转换明细。
- `recovered`：显示黄色“已修复 N 项”，默认展示摘要，可展开查看逐项明细；主按钮
  文案为“确认修复并应用”。
- `rejected`：不创建可应用提案，显示主要拒绝原因和诊断摘要。

rejected 状态提供两个明确动作：

1. “重新生成结构化设计”；
2. “改用 HTML 预览”。

系统不得在 JSON 失败后自动请求或应用 HTML。用户点击应用之前，任何解析结果都不得
写入项目数据。

普通结构化设计请求也不得把 HTML 作为“JSON 不实用时”的隐式出口。HTML 工具只在
以下模式开放：

- 用户明确要求 HTML 预览；
- 当前页面已经使用 HTML；
- 用户主动进入 JSON / HTML 双格式比较；
- 用户在 rejected 卡片上主动选择“改用 HTML 预览”。

## 10. 本地指标

模型检查基于 fixtures 汇总：

- strict 通过率；
- normalized 比例；
- recovered 比例；
- rejected 比例；
- 每种 diagnostic 的出现次数。

指标用于开发验证和回归比较，仅保存在本地，不上传 fixtures 或项目内容。

## 11. 测试策略

### 11.1 Schema 与编译器检查

- Design IR 最小合法样本；
- 完整 token、component、variant、link 和 responsive 样本；
- `additionalProperties`、缺失字段和类型错误；
- 确定性 UUID；
- 重复 key、未知引用、多父节点、孤立节点和引用环；
- 非法范围和根节点类型。

### 11.2 兼容解码检查

- 严格旧 DesignDocument 不进入 repair；
- 每项安全标准化产生预期状态与 diagnostic；
- 每项允许恢复产生可见报告；
- 截断、平衡前缀、重复 ID 歧义和语义降级必须 rejected；
- 现有真实 fixtures 按新的风险边界建立明确预期。

### 11.3 Golden semantic snapshot

关键 fixtures 保存稳定的语义快照，至少覆盖：

- 节点数量、key/UUID、父子层级和遍历顺序；
- 关键文字；
- x、y、width、height；
- fill、stroke、opacity、cornerRadius；
- component、variant 和页面链接引用。

渲染快照用于覆盖编译后视觉结果，不以“能够 decode”代替语义一致性断言。

### 11.4 界面与集成验证

- 四种状态的提案卡片和按钮权限；
- recovered 报告的展开与确认应用；
- rejected 的两个后续动作；
- `swift build`；
- `swift run NotionDIYModelChecks`；
- 应用启动检查；
- 桌面尺寸和窄窗口下的修复报告布局。

## 12. 实施边界

虽然选择一次性重构，仍按以下可审查提交边界组织：

1. Design IR 领域模型与完整工具 Schema；
2. IR 编译器及确定性 UUID；
3. 四态 outcome、diagnostics 与旧 JSON 兼容解码；
4. 提案卡片、拒绝态动作与 HTML 显式 fallback；
5. fixtures、golden semantic snapshot、指标与进度文档更新。

所有提交在同一个 P2 功能分支完成，并在最终合并前统一通过验证。

## 13. 完成标准

- 新 AI 工具不再要求模型生成 UUID 或持久化 schemaVersion。
- 严格样本直接通过且不进入 repair。
- 真实 fixtures 有明确的 strict、normalized、recovered、rejected 统计。
- recovered 提案可查看逐项修改明细，且必须由用户明确确认。
- 截断 JSON 和语义有歧义的输入不再静默修复后直接应用。
- 旧完整 DesignDocument 样本按声明的兼容边界继续工作。
- 关键 fixtures 的节点树、文字、几何、引用和渲染结果稳定。
- HTML fallback 只能由用户主动选择。
- 普通结构化请求不暴露 HTML 工具，也不提示模型在 JSON 困难时自行切换 HTML。

## 14. 实施证据

截至 2026-07-28，Design IR v1 契约、确定性编译器、安全旧文档兼容边界、四态
outcome、diagnostics、提案卡片和显式 HTML fallback 已完成实现。

主要提交：

- `6cb79a5`：Design decode outcome 基础模型；
- `805838c`：Design IR v1 工具契约；
- `cada840`：确定性 Design IR 编译器；
- `5fac1ef`：可解释的四态解码与安全旧文档边界；
- `a88c937`：fixture 四态矩阵与 golden semantic snapshot；
- `900b783`：聊天提案流程消费统一 outcome；
- `d24f867`：rejected 重试与 HTML fallback 上下文保护；
- `54a8600`、`c55e0a3`：所有结构化提示统一到 Design IR v1；
- `10f0643`、`4b071ac`、`24b6a94`：四态卡片、诊断展开、拒绝态动作与布局修正；
- `16f38de`：清理仍要求模型生成 `DesignDocument` 的旧产品文案；
- `67fd016`：让新旧提案卡片的全部动作进入 macOS 全键盘焦点链；
- `fe7fc20`：恢复裸 SwiftPM 应用在窗口挂载后的异步前台激活；
- `b9ee8b6`：按 IR token key 校验绑定并编译为持久化 token name，拒绝重复和未知引用；
- `947a1e5`：为 typed Design IR 解码失败生成稳定的 `schema.decodeFailure` 路径诊断；
- `5237b6f`：集中管理 AI 设计请求模式，阻止普通结构化请求隐式切换 HTML；
- `c1ca995`：补齐 HTML 否定意图与入站工具白名单、token name 空白标准化，以及
  非有限数字字符串的防崩溃边界；
- `e89d31b`：以否定范围收口 HTML 意图、修复混合 tool call 假失败，并统一 rejected
  diagnostics 与 metrics，补齐 legacy/repair 非有限数字回归覆盖；
- `0c4cd33`：按分句和最后一条明确指令解析 HTML 意图，避免跨分句否定误判并兼容
  macOS 智能弯引号；
- `0a01472`：补齐 ASCII 句号分句和“避免使用 / 无需使用 / 不想用 HTML”等中文
  否定动作。

自动化验证结果：

- `swift build`：通过；
- `swift run NotionDIYModelChecks`：通过；
- fixture 四态统计：`strict=2 normalized=1 recovered=1 rejected=11 total=15`；
- golden snapshot：
  - `design-ir-strict.semantic.json`；
  - `deepseek-design-args-repaired.semantic.json`；
- 禁止行为检索确认：设计解码不调用截断/平衡前缀修复；
  `pendingHTMLFallbackPrompt` 不存在；`requestHTMLDesignFallback` 仅由 rejected 卡片显式
  HTML 动作路径调用；普通结构化模式的工具清单不包含 `propose_design_html`。

独立复审覆盖 token 引用、typed decode 错误路径和 AI 工具路由。复审发现的 3 个重要
问题均增加聚焦模型检查并修复；Mimo CLI 整分支复审因外部代码传输未获授权而未执行，
最终使用内部 Codex 子智能体完成只读审查。二次复审进一步覆盖否定 HTML 意图、未声明
tool call、token name 空白、normalized decode failure 和 `nan` / `inf` / `1e309`
非有限数字字符串；这些边界均已纳入 ModelChecks。

界面验收结果：

- `Scripts/check-app-launch.sh` 通过，应用窗口可见且处于前台；
- 1440×900 与 900×700 下，四态卡片折叠/展开、长 diagnostics 换行、recovered
  确认式应用文案、rejected 三动作，以及旧 block/HTML 卡片布局均通过；
- macOS 全键盘 Tab 焦点实测覆盖两个 diagnostics disclosure、新四态卡片全部动作，
  以及旧 block/HTML 卡片动作；
- 截图保存在未提交的 `.tmp/p2-visual-checks/`，包括桌面/窄窗折叠、展开和键盘焦点证据。
