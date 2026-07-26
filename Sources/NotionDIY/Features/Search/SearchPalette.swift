import Combine
import NotionDIYCore
import SwiftUI

@MainActor
private final class SearchPaletteModel: ObservableObject {
    @Published var query = ""
    @Published var selectedIndex = 0

    func reset() {
        query = ""
        selectedIndex = 0
    }
}

/// Global search overlay for pages and block content.
struct SearchPalette: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @StateObject private var model = SearchPaletteModel()

    private let maxVisibleItems = 8

    private var trimmedQuery: String {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hits: [SearchHit] {
        store.search(query: model.query)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { store.closeSearchPalette() }

            VStack(spacing: 0) {
                SearchPaletteField(
                    text: $model.query,
                    placeholder: L10n.tr("search.placeholder"),
                    onCancel: { store.closeSearchPalette() },
                    onMoveSelection: { moveSelection(by: $0) },
                    onConfirm: { selectCurrentHit() }
                )
                .font(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .onChange(of: model.query) { _, _ in
                    model.selectedIndex = 0
                }

                Divider()

                resultsList
            }
            .frame(maxWidth: 480)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 80)
            .padding(.horizontal, 24)
        }
        .onAppear {
            model.reset()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("menu.search"))
    }

    @ViewBuilder
    private var resultsList: some View {
        if trimmedQuery.isEmpty {
            Text(L10n.tr("search.emptyPrompt"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if hits.isEmpty {
            Text(L10n.tr("search.noResults", trimmedQuery))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollViewReader { proxy in
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(hits.enumerated()), id: \.offset) { index, hit in
                            hitRow(index: index, hit: hit)
                                .id(index)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: CGFloat(min(hits.count, maxVisibleItems)) * 52 + 12)
                .onChange(of: model.selectedIndex) { _, newValue in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }
    }

    private func hitRow(index: Int, hit: SearchHit) -> some View {
        let isSelected = index == model.selectedIndex
        return Button {
            store.selectSearchHit(hit)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: hit.kind == .pageTitle ? "doc.text" : "text.alignleft")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 16)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.pageTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text(hit.snippet)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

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

    private func moveSelection(by delta: Int) {
        guard !hits.isEmpty else { return }
        model.selectedIndex = min(max(model.selectedIndex + delta, 0), hits.count - 1)
    }

    private func selectCurrentHit() {
        guard hits.indices.contains(model.selectedIndex) else { return }
        store.selectSearchHit(hits[model.selectedIndex])
    }
}

/// AppKit-backed search field that receives initial focus when the palette opens.
private struct SearchPaletteField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onCancel: () -> Void
    let onMoveSelection: (Int) -> Void
    let onConfirm: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            text: $text,
            onCancel: onCancel,
            onMoveSelection: onMoveSelection,
            onConfirm: onConfirm
        )
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: "")
        field.placeholderString = placeholder
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.delegate = context.coordinator
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.onCancel = onCancel
        context.coordinator.onMoveSelection = onMoveSelection
        context.coordinator.onConfirm = onConfirm

        if field.stringValue != text {
            field.stringValue = text
        }
        if field.placeholderString != placeholder {
            field.placeholderString = placeholder
        }
        context.coordinator.focusIfNeeded(in: field)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding var text: String
        var onCancel: () -> Void
        var onMoveSelection: (Int) -> Void
        var onConfirm: () -> Void
        weak var field: NSTextField?
        private var didFocus = false

        init(
            text: Binding<String>,
            onCancel: @escaping () -> Void,
            onMoveSelection: @escaping (Int) -> Void,
            onConfirm: @escaping () -> Void
        ) {
            _text = text
            self.onCancel = onCancel
            self.onMoveSelection = onMoveSelection
            self.onConfirm = onConfirm
        }

        func focusIfNeeded(in field: NSTextField) {
            guard !didFocus else { return }
            didFocus = true
            DispatchQueue.main.async {
                field.window?.makeFirstResponder(field)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.cancelOperation(_:)):
                onCancel()
                return true
            case #selector(NSResponder.moveUp(_:)):
                onMoveSelection(-1)
                return true
            case #selector(NSResponder.moveDown(_:)):
                onMoveSelection(1)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                onConfirm()
                return true
            default:
                return false
            }
        }
    }
}
