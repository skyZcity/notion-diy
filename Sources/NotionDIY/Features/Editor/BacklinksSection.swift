import NotionDIYCore
import SwiftUI

/// Lists pages that mention the current page, shown below the block editor content.
struct BacklinksSection: View {
    let refs: [BacklinkRef]
    let titleForPage: (UUID) -> String
    let onSelect: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("editor.backlinks", refs.count))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            if refs.isEmpty {
                Text(L10n.tr("editor.backlinksEmpty"))
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(refs.enumerated()), id: \.offset) { _, ref in
                        backlinkRow(ref)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("editor.backlinks", refs.count))
    }

    private func backlinkRow(_ ref: BacklinkRef) -> some View {
        Button {
            onSelect(ref.sourcePageID)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.turn.up.left")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(titleForPage(ref.sourcePageID))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                if !ref.snippet.isEmpty {
                    Text(ref.snippet)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
