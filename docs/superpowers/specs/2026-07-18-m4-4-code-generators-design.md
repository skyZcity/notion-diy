# M4-4 可选代码生成器 — 设计

## 目标

从 `DesignDocument` 生成 **SwiftUI** 与 **React** 源码文本（非完整工程），可复制或导出为单文件。

## 决策

| 项 | 选择 | 理由 |
|----|------|------|
| 输入 | `presentationDocument(device:)` 后的树 | 与预览/HTML 导出一致；组件/令牌/响应式已展开 |
| 布局 | 绝对定位（frame + offset / left+top） | 与画板坐标模型直接对应；实现简单 |
| 位置 | `NotionDIYCore` 纯函数 | 无 SwiftUI 依赖；可被 ModelChecks 覆盖 |
| 导出 | `NSSavePanel` 写 `.swift` / `.tsx` | 与 HTML 目录导出区分；单文件即可 |

## API

```swift
public enum DesignSwiftUIGenerator {
    public static func generate(document: DesignDocument, device: DesignPreviewDevice) -> String
}

public enum DesignReactGenerator {
    public static func generate(document: DesignDocument, device: DesignPreviewDevice) -> String
}
```

## 节点映射

| Design 类型 | SwiftUI | React |
|-------------|---------|-------|
| `frame` | `ZStack` + 背景色 | `div` 容器 |
| `rect` | `RoundedRectangle` / `Rectangle` | `div` |
| `text` | `Text` | `div` 文本 |

`instance` 在 presentation 阶段已展开，生成器不处理。

## 非目标

- 完整 Xcode / Vite 工程脚手架
- 交互态（hover/press）、链接、多页路由
- 设计检查器或双向同步
