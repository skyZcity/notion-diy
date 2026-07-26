import NotionDIYCore
import SwiftUI

/// Floating slash-command picker anchored under the focused block.
struct SlashCommandMenu: View {
    let items: [SlashCatalogItem]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    private let maxVisibleItems = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if items.isEmpty {
                Text(L10n.tr("slash.empty"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollViewReader { proxy in
                    WorkspaceScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.kind) { index, item in
                                slashRow(index: index, item: item)
                                    .id(index)
                            }
                        }
                        .padding(6)
                    }
                    .frame(maxHeight: CGFloat(min(items.count, maxVisibleItems)) * 36 + 12)
                    .onChange(of: selectedIndex) { _, newValue in
                        withAnimation(.easeInOut(duration: 0.12)) {
                            proxy.scrollTo(newValue, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(width: 260, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Slash commands")
    }

    private func slashRow(index: Int, item: SlashCatalogItem) -> some View {
        let isSelected = index == selectedIndex
        return Button {
            onSelect(index)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: iconName(for: item.kind))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 16)

                Text(L10n.tr(item.titleKey))
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func iconName(for kind: SlashBlockKind) -> String {
        switch kind {
        case .paragraph:
            return "paragraph"
        case .heading1, .heading2, .heading3:
            return "textformat.size"
        case .bulleted:
            return "list.bullet"
        case .numbered:
            return "list.number"
        case .task:
            return "checkmark.circle"
        case .quote:
            return "text.quote"
        case .code:
            return "chevron.left.forwardslash.chevron.right"
        case .designTask:
            return "sparkles"
        case .designAnnotation:
            return "pencil.and.outline"
        case .prototypeReference:
            return "cube.transparent"
        }
    }
}
