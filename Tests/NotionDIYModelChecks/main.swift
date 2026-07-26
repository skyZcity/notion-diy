import NotionDIYCore
import NotionDIYEditor

let fileTree = PrototypeFile(name: "Root", kind: .folder, children: [
    PrototypeFile(name: "Screen", kind: .screen),
    PrototypeFile(name: "Components", kind: .folder, children: [
        PrototypeFile(name: "Button", kind: .component),
        PrototypeFile(name: "Toolbar", kind: .component)
    ])
])

precondition(fileTree.leafCount == 3, "Nested file tree should count leaf nodes")
precondition(fileTree.outlineChildren?.count == 2, "Folder should expose outline children")

let workspace = PrototypeWorkspace.sample
precondition(workspace.messages.contains { $0.body.contains("Liquid Glass") }, "Sample chat should include the requested visual direction")
precondition(workspace.elements.contains { $0.title == "Prototype Canvas" }, "Sample workspace should include a prototype canvas")
precondition(workspace.files.reduce(0) { $0 + $1.leafCount } == 4, "Sample workspace should include generated file leaves")

try runProjectModelChecks()
try runWorkspaceLayoutPreferencesChecks()
try runWorkspaceInteractionChecks()
try await runPersistenceChecks()
try await runAutosaveChecks()
try runBlockEditorChecks()
try runBlockRedoChecks()
try runBlockDropChecks()
try runRichTextChecks()
try runMentionChecks()
try runSearchChecks()
try await runAIProviderChecks()
try runChangeSetChecks()
try runDesignIRChecks()
try runDesignSemanticSnapshotChecks()
try runDesignChangeSetChecks()
try runDesignTreeEditingChecks()
try runDesignChecks()
try runDesignLocalUndoChecks()
try runDesignRedoChecks()
try runDesignExportChecks()
try runDesignGeneratorChecks()
try runDatabaseChecks()
try runTemplateChecks()
try runPluginChecks()
try runComponentLibraryChecks()
try runAppBundleChecks()
runRichTextCodecChecks()

print("Model checks passed")
