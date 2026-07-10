import Foundation

enum L10n {
    private static let languageDefaultsKey = "notiondiy.appLanguage"

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        let table = resolvedTable()
        let format = table[key] ?? en[key] ?? key
        guard !args.isEmpty else { return format }
        return String(format: format, locale: resolvedLocale(), arguments: args)
    }

    private static func resolvedLanguageCode() -> String {
        let raw = UserDefaults.standard.string(forKey: languageDefaultsKey) ?? AppLanguage.system.rawValue
        switch AppLanguage(rawValue: raw) ?? .system {
        case .chinese:
            return "zh-Hans"
        case .english:
            return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("zh") ? "zh-Hans" : "en"
        }
    }

    private static func resolvedLocale() -> Locale {
        Locale(identifier: resolvedLanguageCode())
    }

    private static func resolvedTable() -> [String: String] {
        resolvedLanguageCode().hasPrefix("zh") ? zhHans : en
    }

    private static let en: [String: String] = [
        "app.name": "NotionDIY",
        "menu.newProject": "New Project",
        "menu.openProject": "Open Project",
        "menu.newSiblingPage": "New Sibling Page",
        "menu.newChildPage": "New Child Page",
        "menu.language": "Language",
        "language.system": "System",
        "panel.create.title": "New Project",
        "panel.create.message": "Choose where to save the new project package",
        "panel.create.prompt": "Create",
        "panel.create.nameLabel": "Project Name:",
        "panel.create.defaultName": "Untitled Project",
        "panel.open.title": "Open Project",
        "panel.open.message": "Choose a .notdiy project package",
        "panel.open.prompt": "Open",
        "panel.error.exists": "A file or folder already exists at that location. Choose a different name.",
        "panel.error.invalidPackage": "The selected item is not a valid .notdiy project package.",
        "panel.error.createFailed": "Could not create the project: %@",
        "panel.error.openFailed": "Could not open the project: %@",
        "empty.subtitle": "Create or open a local .notdiy project to start working with pages and prototypes.",
        "empty.create": "New Project",
        "empty.open": "Open Project",
        "empty.recent": "Recent Projects",
        "status.saved": "Saved",
        "status.saving": "Saving…",
        "status.failed": "Save failed: %@",
        "ai.title": "AI Designer",
        "ai.hint.page": "Current page: %@",
        "ai.hint.select": "Select a page, then describe the design you want.",
        "ai.placeholder": "Ask for a screen, component, or revision…",
        "ai.generate": "Generate",
        "ai.welcome": "I can help refine the current page and prototype. Describe the layout, components, or visual direction you want. Full AI provider wiring comes next; for now replies stay local.",
        "ai.localReply": "Got it. I’ll treat “%@” as design intent for page “%@”. Next milestone will turn this into structured design changes; for now the request is kept in this chat.",
        "ai.localReply.noPage": "Got it. I’ll keep “%@” as design intent. Select a page so later generation can use it as context.",
        "ai.emptyComposer": "Enter a design request first.",
        "flush.switchFailed": "Saving failed before switching or closing the project. Retry saving, or cancel to stay on the current project.",
        "flush.retry": "Retry",
        "flush.cancel": "Cancel",
        "menu.undo": "Undo",
        "menu.redo": "Redo",
        "editor.subtitle": "Block editor",
        "editor.empty": "This page has no content yet.",
        "editor.createFirst": "Add a paragraph",
        "editor.selectPage": "Select a page on the left to start editing.",
        "editor.noDocument": "This page has no editable content.",
        "editor.prototypeUnresolved": "Prototype reference unresolved",
        "editor.dragHandle": "Drag block",
        "editor.formatBar": "Text formatting",
        "editor.formatBold": "Bold",
        "editor.formatItalic": "Italic",
        "editor.formatCode": "Inline code",
        "editor.formatLink": "Link",
        "editor.linkPlaceholder": "https://example.com",
        "editor.linkApply": "Apply",
        "editor.linkRemove": "Remove",
        "editor.linkCancel": "Cancel",
        "editor.linkInvalid": "Enter a valid URL or path",
        "editor.mentionBroken": "Unknown page",
        "editor.mentionMenu": "Page mentions",
        "editor.mentionEmpty": "No matching pages",
        "editor.backlinks": "Backlinks · %d",
        "editor.backlinksEmpty": "No pages link here yet.",
        "slash.paragraph": "Paragraph",
        "slash.heading1": "Heading 1",
        "slash.heading2": "Heading 2",
        "slash.heading3": "Heading 3",
        "slash.bulleted": "Bulleted list",
        "slash.numbered": "Numbered list",
        "slash.task": "Task",
        "slash.quote": "Quote",
        "slash.code": "Code",
        "slash.designTask": "Design task",
        "slash.prototypeReference": "Prototype reference",
        "slash.empty": "No matching blocks",
        "block.paragraph": "Paragraph",
        "block.heading1": "Heading 1",
        "block.heading2": "Heading 2",
        "block.heading3": "Heading 3",
        "block.bulleted": "Bulleted list",
        "block.numbered": "Numbered list",
        "block.task": "Task",
        "block.quote": "Quote",
        "block.code": "Code",
        "block.designTask": "Design task",
        "block.prototypeReference": "Prototype reference"
    ]

    private static let zhHans: [String: String] = [
        "app.name": "NotionDIY",
        "menu.newProject": "新建项目",
        "menu.openProject": "打开项目",
        "menu.newSiblingPage": "新建同级页面",
        "menu.newChildPage": "新建子页面",
        "menu.language": "语言",
        "language.system": "跟随系统",
        "panel.create.title": "新建项目",
        "panel.create.message": "选择新项目包的保存位置",
        "panel.create.prompt": "创建",
        "panel.create.nameLabel": "项目名称：",
        "panel.create.defaultName": "未命名项目",
        "panel.open.title": "打开项目",
        "panel.open.message": "选择一个 .notdiy 项目包",
        "panel.open.prompt": "打开",
        "panel.error.exists": "该位置已存在同名文件或文件夹，请换一个名称。",
        "panel.error.invalidPackage": "所选内容不是有效的 .notdiy 项目包。",
        "panel.error.createFailed": "无法创建项目：%@",
        "panel.error.openFailed": "无法打开项目：%@",
        "empty.subtitle": "创建或打开本地 .notdiy 项目，开始页面与原型工作。",
        "empty.create": "新建项目",
        "empty.open": "打开项目",
        "empty.recent": "最近项目",
        "status.saved": "已保存",
        "status.saving": "保存中…",
        "status.failed": "保存失败：%@",
        "ai.title": "AI 设计师",
        "ai.hint.page": "当前页面：%@",
        "ai.hint.select": "选择一个页面后，可在此描述设计意图。",
        "ai.placeholder": "描述屏幕、组件或修改意见…",
        "ai.generate": "生成",
        "ai.welcome": "我可以根据当前页面帮你迭代原型。先描述布局、组件或视觉方向。完整 AI 服务接入会在后续里程碑完成；现在先提供可用的本地对话。",
        "ai.localReply": "收到。我会把「%@」作为页面「%@」的设计意图。下一阶段会把它转成结构化设计变更；当前先保存在对话里。",
        "ai.localReply.noPage": "收到。我会保留「%@」作为设计意图。请先选择一个页面，后续生成才能带上上下文。",
        "ai.emptyComposer": "请先输入设计需求。",
        "flush.switchFailed": "切换或关闭项目前保存失败。请重试保存，或取消以继续当前项目。",
        "flush.retry": "重试",
        "flush.cancel": "取消",
        "menu.undo": "撤销",
        "menu.redo": "重做",
        "editor.subtitle": "块编辑器",
        "editor.empty": "此页面还没有内容。",
        "editor.createFirst": "添加段落",
        "editor.selectPage": "在左侧选择一个页面以开始编辑。",
        "editor.noDocument": "此页面没有可编辑内容。",
        "editor.prototypeUnresolved": "原型引用未解析",
        "editor.dragHandle": "拖动块",
        "editor.formatBar": "文本格式",
        "editor.formatBold": "粗体",
        "editor.formatItalic": "斜体",
        "editor.formatCode": "行内代码",
        "editor.formatLink": "链接",
        "editor.linkPlaceholder": "https://example.com",
        "editor.linkApply": "应用",
        "editor.linkRemove": "移除",
        "editor.linkCancel": "取消",
        "editor.linkInvalid": "请输入有效的 URL 或路径",
        "editor.mentionBroken": "未知页面",
        "editor.mentionMenu": "页面提及",
        "editor.mentionEmpty": "没有匹配的页面",
        "editor.backlinks": "反向链接 · %d",
        "editor.backlinksEmpty": "还没有页面链接到这里。",
        "slash.paragraph": "段落",
        "slash.heading1": "标题 1",
        "slash.heading2": "标题 2",
        "slash.heading3": "标题 3",
        "slash.bulleted": "无序列表",
        "slash.numbered": "有序列表",
        "slash.task": "任务",
        "slash.quote": "引用",
        "slash.code": "代码",
        "slash.designTask": "设计任务",
        "slash.prototypeReference": "原型引用",
        "slash.empty": "无匹配块类型",
        "block.paragraph": "段落",
        "block.heading1": "标题 1",
        "block.heading2": "标题 2",
        "block.heading3": "标题 3",
        "block.bulleted": "无序列表",
        "block.numbered": "有序列表",
        "block.task": "任务",
        "block.quote": "引用",
        "block.code": "代码",
        "block.designTask": "AI 设计任务",
        "block.prototypeReference": "原型引用"
    ]
}
