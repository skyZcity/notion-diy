import NotionDIYCore
import SwiftUI

struct PendingChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var changeSet: BlockChangeSet
    var status: Status
}

struct ChangeSetCardView: View {
    let pending: PendingChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canApply: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("ai.changeset.title"))
                .font(.subheadline.weight(.semibold))

            ForEach(Array(pending.changeSet.operations.enumerated()), id: \.offset) { _, operation in
                Text(operationSummary(operation))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            statusLabel

            if pending.status == .pending || pending.status == .blockedPageMismatch {
                HStack(spacing: 8) {
                    Button(L10n.tr("ai.changeset.apply"), action: onApply)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canApply)

                    Button(L10n.tr("ai.changeset.dismiss"), action: onDismiss)
                        .buttonStyle(.bordered)
                }

                if pending.status == .blockedPageMismatch
                    || (pending.status == .pending && selectedPageID != pending.changeSet.pageID)
                {
                    Text(L10n.tr("ai.changeset.blocked"))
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
            Label(L10n.tr("ai.changeset.applied"), systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
        case .dismissed:
            Label(L10n.tr("ai.changeset.dismissed"), systemImage: "xmark.circle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func operationSummary(_ operation: BlockChangeOperation) -> String {
        switch operation {
        case .insertParagraph(_, let plain):
            return L10n.tr("ai.changeset.op.insertParagraph", Self.preview(plain))
        case .insertHeading(let level, _, let plain):
            return L10n.tr("ai.changeset.op.insertHeading", level, Self.preview(plain))
        case .updateBlockPlain(_, let plain):
            return L10n.tr("ai.changeset.op.updateBlock", Self.preview(plain))
        }
    }

    private static func preview(_ text: String, maxLength: Int = 60) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxLength else { return trimmed }
        return String(trimmed.prefix(maxLength)) + "…"
    }
}
