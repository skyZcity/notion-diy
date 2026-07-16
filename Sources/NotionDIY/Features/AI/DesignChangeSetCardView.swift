import NotionDIYCore
import SwiftUI

struct PendingDesignChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var changeSet: DesignChangeSet
    var status: Status
    var wasEmpty: Bool
}

struct DesignChangeSetCardView: View {
    let pending: PendingDesignChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canApply: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("ai.designChangeset.title"))
                .font(.subheadline.weight(.semibold))

            Text(
                pending.wasEmpty
                    ? L10n.tr("ai.designChangeset.mode.create")
                    : L10n.tr("ai.designChangeset.mode.replace")
            )
            .font(.caption.weight(.medium))

            Text(L10n.tr("ai.designChangeset.documentName", pending.changeSet.document.name))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.tr("ai.designChangeset.nodeCount", nodeCount(pending.changeSet.document.root)))
                .font(.caption)
                .foregroundStyle(.secondary)

            statusLabel

            if pending.status == .pending || pending.status == .blockedPageMismatch {
                HStack(spacing: 8) {
                    Button(L10n.tr("ai.designChangeset.apply"), action: onApply)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canApply)

                    Button(L10n.tr("ai.designChangeset.dismiss"), action: onDismiss)
                        .buttonStyle(.bordered)
                }

                if pending.status == .blockedPageMismatch
                    || (pending.status == .pending && selectedPageID != pending.changeSet.pageID)
                {
                    Text(L10n.tr("ai.designChangeset.blocked"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: 260, alignment: .leading)
        .background(
            Color.primary.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1))
        )
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch pending.status {
        case .pending, .blockedPageMismatch:
            EmptyView()
        case .applied:
            Label(L10n.tr("ai.designChangeset.applied"), systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
        case .dismissed:
            Label(L10n.tr("ai.designChangeset.dismissed"), systemImage: "xmark.circle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func nodeCount(_ node: DesignNode) -> Int {
        1 + node.children.reduce(0) { $0 + nodeCount($1) }
    }
}
