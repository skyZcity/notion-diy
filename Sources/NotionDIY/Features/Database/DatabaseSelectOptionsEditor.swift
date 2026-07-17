import NotionDIYCore
import SwiftUI

@MainActor
private final class SelectOptionsEditorModel: ObservableObject {
    @Published var draftName = ""
    @Published var renameDrafts: [UUID: String] = [:]
}

/// Sheet editor for a select property's options.
struct DatabaseSelectOptionsEditor: View {
    @ObservedObject var store: ProjectWorkspaceStore
    let property: DatabaseProperty
    @StateObject private var ui = SelectOptionsEditorModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("编辑选项 · \(property.name)")
                    .font(.headline)
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            List {
                ForEach(currentOptions) { option in
                    HStack {
                        TextField(
                            "选项名",
                            text: Binding(
                                get: { ui.renameDrafts[option.id] ?? option.name },
                                set: { ui.renameDrafts[option.id] = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        Button("保存") {
                            let name = ui.renameDrafts[option.id] ?? option.name
                            store.renameSelectOption(
                                propertyID: property.id,
                                optionID: option.id,
                                name: name
                            )
                        }
                        .buttonStyle(.borderless)
                        Button("删除", role: .destructive) {
                            store.deleteSelectOption(propertyID: property.id, optionID: option.id)
                            ui.renameDrafts[option.id] = nil
                        }
                        .buttonStyle(.borderless)
                        .disabled(currentOptions.count <= 1)
                    }
                }
            }
            .frame(minHeight: 180)

            HStack {
                TextField("新选项", text: Binding(
                    get: { ui.draftName },
                    set: { ui.draftName = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                Button("添加") {
                    store.addSelectOption(propertyID: property.id, name: ui.draftName)
                    ui.draftName = ""
                }
                .disabled(ui.draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 420, minHeight: 320)
    }

    private var currentOptions: [DatabaseSelectOption] {
        store.selectedDatabaseDocument?
            .properties.first(where: { $0.id == property.id })?
            .sortedOptions ?? property.sortedOptions
    }
}
