import NotionDIYCore
import SwiftUI

/// Read-only recursive preview of a page's block tree, or a diagnostic card for damaged pages.
struct BlockStructurePreview: View {
    let pageID: UUID?
    let pageTitle: String?
    let document: PageDocument?
    let issue: ProjectIssue?

    var body: some View {
        GlassPanel {
            Group {
                if let pageID, let issue {
                    issueDiagnosis(pageID: pageID, issue: issue)
                } else if let document {
                    blockTree(for: document)
                } else if pageID != nil {
                    emptySelectionHint(message: "此页面还没有可预览的内容。")
                } else {
                    emptySelectionHint(message: "在左侧选择一个页面以查看块结构。")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if issue != nil {
            return "问题页面诊断"
        }
        if let pageTitle {
            return "块结构预览：\(pageTitle)"
        }
        return "块结构预览"
    }

    @ViewBuilder
    private func blockTree(for document: PageDocument) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(title: pageTitle ?? "页面", subtitle: "只读块结构预览")

            if document.blocks.isEmpty {
                Text("此页面还没有内容")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 8)
            } else {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(document.blocks) { block in
                            BlockPreviewRow(block: block, depth: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func issueDiagnosis(pageID: UUID, issue: ProjectIssue) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(title: pageTitle ?? "问题页面", subtitle: "只读诊断")

            VStack(alignment: .leading, spacing: 12) {
                Label(issue.diagnosisTitle, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(.red)

                Text(issue.diagnosisDescription)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                LabeledContent("页面 ID") {
                    Text(pageID.uuidString)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }

                Text("此页面为只读诊断视图，不会写入或覆盖损坏的页面文件。其他健康页面仍可正常编辑与保存。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.red.opacity(0.25), lineWidth: 1)
            }

            Spacer(minLength: 0)
        }
    }

    private func header(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func emptySelectionHint(message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("预览")
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Block row

private struct BlockPreviewRow: View {
    let block: Block
    let depth: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text(block.content.typeLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.07), in: Capsule())

                VStack(alignment: .leading, spacing: 4) {
                    Text(block.content.summaryText)
                        .font(.callout)
                        .foregroundStyle(block.content.summaryText.isEmpty ? .tertiary : .primary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if case .prototypeReference(_, let isResolved) = block.content, !isResolved {
                        Label("原型引用未解析", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(.leading, CGFloat(depth) * 18)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(block.content.typeLabel)：\(block.content.summaryText)")

            ForEach(block.children) { child in
                BlockPreviewRow(block: child, depth: depth + 1)
            }
        }
    }
}

// MARK: - Display helpers

private extension BlockContent {
    var typeLabel: String {
        switch self {
        case .paragraph:
            return "段落"
        case .heading(let level, _):
            return "标题 \(level.rawValue)"
        case .bulletedListItem:
            return "无序列表"
        case .numberedListItem:
            return "有序列表"
        case .task:
            return "任务"
        case .quote:
            return "引用"
        case .code:
            return "代码"
        case .designTask:
            return "AI 设计任务"
        case .designAnnotation:
            return "设计标注"
        case .prototypeReference:
            return "原型引用"
        }
    }

    var summaryText: String {
        switch self {
        case .paragraph, .heading, .bulletedListItem, .numberedListItem, .quote:
            return plainString.isEmpty ? "（空）" : plainString
        case .task(_, let isCompleted):
            let prefix = isCompleted ? "✓ " : "○ "
            let body = plainString.isEmpty ? "（空任务）" : plainString
            return prefix + body
        case .code(let language, _):
            let langPrefix: String
            if let language, !language.isEmpty {
                langPrefix = "[\(language)] "
            } else {
                langPrefix = ""
            }
            let body = plainString.isEmpty ? "（空代码）" : plainString
            return langPrefix + body
        case .designTask:
            return plainString.isEmpty ? "（空提示）" : plainString
        case .designAnnotation:
            return plainString.isEmpty ? "（空标注）" : plainString
        case .prototypeReference(let designDocumentID, let isResolved):
            let status = isResolved ? "已解析" : "未解析"
            return "\(status) · \(designDocumentID.uuidString)"
        }
    }
}

private extension ProjectIssue {
    var diagnosisTitle: String {
        switch self {
        case .missingDocument:
            return "页面文件缺失"
        case .decodeFailed:
            return "页面无法解码"
        case .validationFailed:
            return "页面校验失败"
        }
    }

    var diagnosisDescription: String {
        switch self {
        case .missingDocument:
            return "找不到该页面的 JSON 文件，因此无法加载块内容。"
        case .decodeFailed(let message):
            return message.isEmpty ? "页面 JSON 解码失败。" : message
        case .validationFailed(let error):
            return error.diagnosisDescription
        }
    }
}

private extension ProjectDomainError {
    var diagnosisDescription: String {
        switch self {
        case .targetNotFound:
            return "页面内容引用了不存在的目标。"
        case .duplicateID:
            return "页面内容包含重复的块 ID。"
        case .cycleDetected:
            return "页面内容存在循环引用。"
        case .invalidPosition:
            return "页面内容包含无效的位置信息。"
        case .emptyTitle:
            return "页面标题为空。"
        }
    }
}
