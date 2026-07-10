import Foundation

public struct ChatMessage: Identifiable, Equatable, Sendable {
    public enum Role: String, Sendable {
        case user
        case assistant
    }

    public let id: UUID
    public var role: Role
    public var body: String
    public var timestamp: Date

    public init(id: UUID = UUID(), role: Role, body: String, timestamp: Date = .now) {
        self.id = id
        self.role = role
        self.body = body
        self.timestamp = timestamp
    }
}

public struct PrototypeFile: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case folder
        case screen
        case component
        case asset
    }

    public let id: UUID
    public var name: String
    public var kind: Kind
    public var children: [PrototypeFile]

    public init(id: UUID = UUID(), name: String, kind: Kind, children: [PrototypeFile] = []) {
        self.id = id
        self.name = name
        self.kind = kind
        self.children = children
    }

    public var leafCount: Int {
        if children.isEmpty {
            return 1
        }
        return children.reduce(0) { $0 + $1.leafCount }
    }

    public var outlineChildren: [PrototypeFile]? {
        children.isEmpty ? nil : children
    }
}

public struct PrototypeElement: Identifiable, Equatable, Sendable {
    public enum ElementKind: String, Sendable {
        case window
        case sidebar
        case toolbar
        case card
        case control
    }

    public let id: UUID
    public var title: String
    public var subtitle: String
    public var kind: ElementKind

    public init(id: UUID = UUID(), title: String, subtitle: String, kind: ElementKind) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
    }
}

public struct PrototypeWorkspace: Equatable, Sendable {
    public var title: String
    public var messages: [ChatMessage]
    public var files: [PrototypeFile]
    public var elements: [PrototypeElement]

    public init(title: String, messages: [ChatMessage], files: [PrototypeFile], elements: [PrototypeElement]) {
        self.title = title
        self.messages = messages
        self.files = files
        self.elements = elements
    }

    public static let sample = PrototypeWorkspace(
        title: "Design Draft 01",
        messages: [
            ChatMessage(role: .assistant, body: "我已经准备好根据你的描述生成 macOS 原型。先描述屏幕目标、关键控件和你想要的视觉气质。"),
            ChatMessage(role: .user, body: "做一个左侧 AI 聊天、右侧预览和文件树的 Liquid Glass 设计工具。")
        ],
        files: [
            PrototypeFile(name: "Prototype", kind: .folder, children: [
                PrototypeFile(name: "Workspace.swiftui", kind: .screen),
                PrototypeFile(name: "AIChatPanel.swiftui", kind: .component),
                PrototypeFile(name: "GlassToolbar.swiftui", kind: .component)
            ]),
            PrototypeFile(name: "Assets", kind: .folder, children: [
                PrototypeFile(name: "material-reference.heic", kind: .asset)
            ])
        ],
        elements: [
            PrototypeElement(title: "AI Prompt Rail", subtitle: "Capture intent, constraints, and design revisions", kind: .sidebar),
            PrototypeElement(title: "Prototype Canvas", subtitle: "Live preview with native macOS chrome", kind: .window),
            PrototypeElement(title: "File Outline", subtitle: "Generated screens, components, and assets", kind: .sidebar),
            PrototypeElement(title: "Inspector Chips", subtitle: "Spacing, material, color, and export controls", kind: .toolbar)
        ]
    )
}