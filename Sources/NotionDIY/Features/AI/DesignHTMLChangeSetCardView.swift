import NotionDIYCore
import SwiftUI

struct PendingDesignHTMLChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var changeSet: DesignHTMLChangeSet
    var status: Status
}

struct DesignHTMLChangeSetCardView: View {
    let pending: PendingDesignHTMLChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canAct: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
        ChromeCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.tr("ai.designHTML.title"))
                    .font(.subheadline.weight(.semibold))

                Text(L10n.tr("ai.designHTML.mode"))
                    .font(.caption.weight(.medium))

                Text(L10n.tr("ai.designHTML.name", pending.changeSet.name))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(L10n.tr("ai.designHTML.savable"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                statusLabel

                if pending.status == .pending || pending.status == .blockedPageMismatch {
                    HStack(spacing: 8) {
                        Button(L10n.tr("ai.designHTML.apply"), action: onApply)
                            .buttonStyle(.borderedProminent)
                            .disabled(!canAct)
                        Button(L10n.tr("ai.designHTML.dismiss"), action: onDismiss)
                            .buttonStyle(.bordered)
                    }

                    if !canAct {
                        Text(L10n.tr("ai.designHTML.blocked"))
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: 260, alignment: .leading)
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch pending.status {
        case .pending, .blockedPageMismatch:
            EmptyView()
        case .applied:
            Label(L10n.tr("ai.designHTML.applied"), systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
        case .dismissed:
            Label(L10n.tr("ai.designHTML.dismissed"), systemImage: "xmark.circle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}
