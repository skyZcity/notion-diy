import NotionDIYCore
import SwiftUI

struct PageOverviewPane: View {
    @ObservedObject var store: ProjectWorkspaceStore

    private var items: [PageOverviewItem] {
        store.pageOverviewItems
    }

    private let columns = [
        GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.tr("design.overview.title"))
                    .font(.headline)
                Spacer()
                Button {
                    store.closePageOverview()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(L10n.tr("design.overview.close"))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if items.isEmpty {
                Text(L10n.tr("design.empty"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WorkspaceScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items) { item in
                            Button {
                                store.selectPageFromOverview(item.id)
                            } label: {
                                overviewCard(item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .background(WorkspaceChrome.contentBackground)
    }

    private func overviewCard(_ item: PageOverviewItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(item.title.isEmpty ? "—" : item.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if item.hasIssue {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help(L10n.tr("design.overview.issue"))
                }
            }

            Text(item.breadcrumb)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(designBadge(for: item.designKind))
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(badgeColor(for: item.designKind).opacity(0.15), in: Capsule())
                .foregroundStyle(badgeColor(for: item.designKind))
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(WorkspaceChrome.secondaryFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func designBadge(for kind: PageDesignKind) -> String {
        switch kind {
        case .none:
            return L10n.tr("design.overview.noDesign")
        case .structured:
            return L10n.tr("design.overview.jsonDesign")
        case .html:
            return L10n.tr("design.overview.htmlDesign")
        }
    }

    private func badgeColor(for kind: PageDesignKind) -> Color {
        switch kind {
        case .none:
            return .secondary
        case .structured:
            return .accentColor
        case .html:
            return .orange
        }
    }
}
