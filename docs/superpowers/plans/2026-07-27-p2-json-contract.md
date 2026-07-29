# P2 JSON Contract and Compiler Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace direct AI-authored `DesignDocument` output with a compact Design IR compiler while preserving safe legacy input, exposing strict/normalized/recovered/rejected outcomes, and making all repairs or fallback choices visible to the user.

**Architecture:** `propose_design_document` will advertise only Design IR v1. `DesignChangeSetDecoding` will classify the input, route new IR through a strict validator/compiler, route legacy `{pageID, document}` through a conservative compatibility decoder, and return one typed `DesignDecodeOutcome`. The existing persisted `DesignDocument schemaVersion 12` remains unchanged; the chat store and proposal card consume outcomes and never auto-request HTML after a rejection.

**Tech Stack:** Swift 6, SwiftUI, Foundation `JSONSerialization`/`JSONDecoder`, CryptoKit SHA-256 through the existing `AIJSONUUIDRepair.stableUUID`, executable model checks, existing macOS app launch script.

## Global Constraints

- Keep persisted output at `DesignDocument.currentSchemaVersion == 12`; do not add a storage migration.
- New AI requests use Design IR v1 and do not ask the model for UUIDs or `schemaVersion`.
- Legacy complete `DesignDocument` arguments remain readable only within the safe compatibility boundary.
- Truncated JSON, balanced-prefix extraction, guessed hierarchy, guessed geometry, node-type changes, instance demotion, duplicate-ID ambiguity, and lossy corner-radius conversion are rejected.
- `strict` and `normalized` outcomes may be applied normally; `recovered` uses the explicit “confirm repair and apply” action; `rejected` never contains an applicable change set.
- HTML fallback is triggered only by an explicit user action.
- Do not add dependencies, cloud persistence, external telemetry, accounts, sync, or collaboration.
- Keep `AIToolArgumentsJSONRepair` behavior available to existing non-design tool paths; do not globally remove block-change recovery behavior in this work.
- Add or update executable checks in `Tests/NotionDIYModelChecks/`; do not rely on XCTest or Swift Testing.
- Validate `swift build`, `swift run NotionDIYModelChecks`, `Scripts/check-app-launch.sh`, and `git diff --check`.
- Validate the proposal report at a desktop-sized window and a narrow window.
- Codex remains the task supervisor and final reviewer. If Mimo CLI executes a task, use `--pure`, retain normal permission checks, never use `--dangerously-skip-permissions`, send only that task’s bounded files/context, and obtain the user’s explicit provider/model choice before the first model-backed Mimo invocation.

## File Map

### Core files to create

- `Sources/NotionDIYCore/Domain/DesignDecodeOutcome.swift`
  - Public source, disposition, diagnostic, metrics, and outcome value types.
- `Sources/NotionDIYCore/Domain/DesignIR.swift`
  - Codable Design IR v1 input types only; no compilation logic.
- `Sources/NotionDIYCore/Domain/DesignIRSchema.swift`
  - Complete tool JSON Schema and local allowed-key/type validation.
- `Sources/NotionDIYCore/Domain/DesignIRCompiler.swift`
  - Graph validation, deterministic UUID allocation, and conversion to `DesignChangeSet`.
- `Sources/NotionDIYCore/Domain/LegacyDesignDocumentDecoder.swift`
  - Conservative legacy compatibility path and provenance-bearing diagnostics.
### Core files to modify

- `Sources/NotionDIYCore/Domain/AIProvider.swift`
  - Replace the loose `document` schema with `DesignIRSchema.parametersJSONSchema`.
- `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
  - Add `decodeOutcome(fromArgumentsJSON:)`, input routing, conservative syntax normalization, and a throwing compatibility wrapper.
- `Sources/NotionDIYCore/Domain/DesignChangeSetDecodeError.swift`
  - Add a rejected-outcome error carrying a concise diagnostic summary.

### App files to modify

- `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`
  - Store and render the full decode outcome, disposition badge, repair disclosure, and rejected actions.
- `Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift`
  - Allow a custom primary action label and cards with no apply action.
- `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
  - Consume outcomes, remove automatic fallback, and expose explicit structured retry/HTML actions.
- `Sources/NotionDIY/Localization/L10n.swift`
  - Add English and Simplified Chinese copy for all four states, diagnostics disclosure, retry, and HTML fallback.

### Checks and fixtures to create

- `Tests/NotionDIYModelChecks/DesignIRChecks.swift`
  - IR Schema, decoding, graph, compiler, deterministic UUID, and outcome checks.
- `Tests/NotionDIYModelChecks/DesignSemanticSnapshotChecks.swift`
  - Fixture expectation matrix, semantic snapshot comparison, and local rate summary.
- `Tests/NotionDIYModelChecks/DesignSemanticSnapshot.swift`
  - Test-only stable, Codable semantic projection.
- `Tests/NotionDIYModelChecks/Fixtures/design-ir-strict.json`
- `Tests/NotionDIYModelChecks/Fixtures/design-ir-normalized.json`
- `Tests/NotionDIYModelChecks/Fixtures/design-legacy-nested-document.json`
- `Tests/NotionDIYModelChecks/Fixtures/design-ir-truncated.json`
- `Tests/NotionDIYModelChecks/Fixtures/Snapshots/design-ir-strict.semantic.json`
- `Tests/NotionDIYModelChecks/Fixtures/Snapshots/longcat-design.semantic.json`

### Checks and documentation to modify

- `Tests/NotionDIYModelChecks/main.swift`
  - Register the new check groups.
- `Tests/NotionDIYModelChecks/AIProviderChecks.swift`
  - Assert the Design IR tool contract.
- `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`
  - Migrate repair-success expectations to explicit outcome expectations.
- `docs/2026-07-26-project-progress-and-optimization.md`
  - Record P2 implementation status and measured fixture disposition rates.

---

### Task 1: Introduce the typed decode outcome and conservative JSON boundary

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignDecodeOutcome.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignChangeSetDecodeError.swift`
- Create: `Tests/NotionDIYModelChecks/DesignIRChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`

**Interfaces:**
- Produces:
  - `DesignInputSource`
  - `DesignDecodeDisposition`
  - `DesignDiagnosticSeverity`
  - `DesignDecodeDiagnostic`
  - `DesignDecodeMetrics`
  - `DesignDecodeOutcome`
  - `DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON:) -> DesignDecodeOutcome`
- Consumes: existing `DesignChangeSet`, `DesignChangeSetDecodeError`, `JSONSerialization`.

- [ ] **Step 1: Register failing outcome checks**

Add `try runDesignIRChecks()` immediately before `try runDesignChangeSetChecks()` in
`Tests/NotionDIYModelChecks/main.swift`.

Create `Tests/NotionDIYModelChecks/DesignIRChecks.swift` with the first checks:

```swift
import Foundation
import NotionDIYCore

func runDesignIRChecks() throws {
    try checkRejectedOutcomeHasNoChangeSet()
    try checkTruncatedDesignJSONIsRejected()
}

private func checkRejectedOutcomeHasNoChangeSet() throws {
    let outcome = DesignDecodeOutcome.rejected(
        source: .unknown,
        diagnostics: [
            DesignDecodeDiagnostic(
                code: "json.truncated",
                severity: .error,
                path: "$",
                message: "The JSON input is truncated."
            )
        ]
    )
    try check(outcome.disposition == .rejected, "Rejected outcome should report rejected")
    try check(outcome.changeSet == nil, "Rejected outcome must not contain a change set")
    try check(outcome.metrics.errorCount == 1, "Rejected outcome should count errors")
}

private func checkTruncatedDesignJSONIsRejected() throws {
    let outcome = DesignChangeSetDecoding.decodeOutcome(
        fromArgumentsJSON: #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000d201""#
    )
    try check(outcome.disposition == .rejected, "Truncated design JSON must be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "json.truncated" },
        "Truncated input should expose json.truncated"
    )
}
```

- [ ] **Step 2: Run the checks and verify the new API is missing**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `DesignDecodeOutcome` and
`DesignChangeSetDecoding.decodeOutcome` do not exist.

- [ ] **Step 3: Add the public outcome model**

Create `Sources/NotionDIYCore/Domain/DesignDecodeOutcome.swift` with these public shapes:

```swift
import Foundation

public enum DesignInputSource: String, Equatable, Sendable, Codable {
    case designIR
    case legacyDocument
    case unknown
}

public enum DesignDecodeDisposition: String, Equatable, Sendable, Codable {
    case strict
    case normalized
    case recovered
    case rejected
}

public enum DesignDiagnosticSeverity: String, Equatable, Sendable, Codable {
    case info
    case warning
    case error
}

public struct DesignDecodeDiagnostic: Equatable, Sendable, Codable {
    public let code: String
    public let severity: DesignDiagnosticSeverity
    public let path: String
    public let message: String
    public let before: String?
    public let after: String?

    public init(
        code: String,
        severity: DesignDiagnosticSeverity,
        path: String,
        message: String,
        before: String? = nil,
        after: String? = nil
    ) {
        self.code = code
        self.severity = severity
        self.path = path
        self.message = message
        self.before = before
        self.after = after
    }
}

public struct DesignDecodeMetrics: Equatable, Sendable, Codable {
    public let nodeCount: Int
    public let normalizationCount: Int
    public let recoveryCount: Int
    public let errorCount: Int
}

public struct DesignDecodeOutcome: Equatable, Sendable {
    public let source: DesignInputSource
    public let disposition: DesignDecodeDisposition
    public let changeSet: DesignChangeSet?
    public let diagnostics: [DesignDecodeDiagnostic]
    public let metrics: DesignDecodeMetrics

    public var canApply: Bool {
        disposition != .rejected && changeSet != nil
    }

    public var requiresRepairConfirmation: Bool {
        disposition == .recovered
    }

    public static func rejected(
        source: DesignInputSource,
        diagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome {
        DesignDecodeOutcome(
            source: source,
            disposition: .rejected,
            changeSet: nil,
            diagnostics: diagnostics,
            metrics: DesignDecodeMetrics(
                nodeCount: 0,
                normalizationCount: diagnostics.filter { $0.severity == .info }.count,
                recoveryCount: diagnostics.filter { $0.severity == .warning }.count,
                errorCount: diagnostics.filter { $0.severity == .error }.count
            )
        )
    }
}
```

Add these public initializers so the compiler and legacy decoder can construct successful
outcomes:

```swift
public init(
    nodeCount: Int,
    normalizationCount: Int,
    recoveryCount: Int,
    errorCount: Int
) {
    self.nodeCount = nodeCount
    self.normalizationCount = normalizationCount
    self.recoveryCount = recoveryCount
    self.errorCount = errorCount
}

public init(
    source: DesignInputSource,
    disposition: DesignDecodeDisposition,
    changeSet: DesignChangeSet?,
    diagnostics: [DesignDecodeDiagnostic],
    metrics: DesignDecodeMetrics
) {
    self.source = source
    self.disposition = disposition
    self.changeSet = changeSet
    self.diagnostics = diagnostics
    self.metrics = metrics
}
```

- [ ] **Step 4: Add a conservative top-level JSON classifier**

In `DesignChangeSetDecoding.swift`, add `decodeOutcome` before the existing throwing method.
The first implementation only sanitizes BOM/NUL/outer whitespace, detects a missing final
object closure as `json.truncated`, parses a complete top-level object with
`JSONSerialization`, and returns `json.invalid` or `input.unsupported` for other input.

Use these stable diagnostic codes:

```swift
private enum DiagnosticCode {
    static let truncated = "json.truncated"
    static let invalid = "json.invalid"
    static let unsupported = "input.unsupported"
}
```

Do not call `AIToolArgumentsJSONRepair.parse` in `decodeOutcome`; it is allowed to create
structural repair candidates that P2 must reject.

Keep `decode(fromArgumentsJSON:)` temporarily unchanged so existing checks compile. Add
`case rejected(String)` to `DesignChangeSetDecodeError` and format it as the supplied
diagnostic summary; Task 4 will redirect the throwing wrapper to `decodeOutcome`.

- [ ] **Step 5: Run the focused executable checks**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: `Model checks passed`.

- [ ] **Step 6: Commit the outcome boundary**

```bash
git add Sources/NotionDIYCore/Domain/DesignDecodeOutcome.swift Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift Sources/NotionDIYCore/Domain/DesignChangeSetDecodeError.swift Tests/NotionDIYModelChecks/DesignIRChecks.swift Tests/NotionDIYModelChecks/main.swift
git commit -m "feat: add design decode outcomes"
```

---

### Task 2: Define Design IR v1 and replace the AI tool contract

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignIR.swift`
- Create: `Sources/NotionDIYCore/Domain/DesignIRSchema.swift`
- Modify: `Sources/NotionDIYCore/Domain/AIProvider.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignIRChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/AIProviderChecks.swift`
- Create: `Tests/NotionDIYModelChecks/Fixtures/design-ir-strict.json`
- Create: `Tests/NotionDIYModelChecks/Fixtures/design-ir-normalized.json`

**Interfaces:**
- Consumes: Task 1 diagnostics.
- Produces:
  - `DesignIR`, `DesignIRNode`, and the grouped IR value types.
  - `DesignIRSchema.parametersJSONSchema: String`.
  - `DesignIRSchema.validateJSONObject(_:) -> [DesignDecodeDiagnostic]`.

- [ ] **Step 1: Add failing IR and tool-schema checks**

Extend `runDesignIRChecks()` with:

```swift
try checkStrictDesignIRDecodes()
try checkDesignIRRejectsUnknownTopLevelField()
try checkDesignIRRejectsUnknownNodeKind()
```

Implement the checks with this minimum valid fixture:

```json
{
  "version": 1,
  "pageID": "00000000-0000-0000-0000-00000000D201",
  "name": "Landing",
  "viewport": { "width": 390, "height": 844 },
  "root": "screen",
  "nodes": [
    {
      "key": "screen",
      "kind": "frame",
      "layout": { "x": 0, "y": 0, "width": 390, "height": 844 },
      "style": { "fill": "#F5F5F7" },
      "children": ["title"]
    },
    {
      "key": "title",
      "kind": "text",
      "text": "Hello",
      "layout": { "x": 24, "y": 48, "width": 342, "height": 44 }
    }
  ]
}
```

Update `checkProposeDesignDocumentToolDefinition()` in
`Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift` and the tool checks in
`AIProviderChecks.swift` to assert:

```swift
try check(schema.contains(#""version""#), "Design tool should require IR version")
try check(schema.contains(#""nodes""#), "Design tool should expose flat IR nodes")
try check(schema.contains(#""additionalProperties": false"#), "IR objects should reject extra fields")
try check(!schema.contains(#""document""#), "New tool schema must not advertise legacy document")
try check(!schema.contains(#""schemaVersion""#), "The model must not emit storage schemaVersion")
```

- [ ] **Step 2: Run checks and verify IR symbols are missing**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `DesignIR` and `DesignIRSchema` do not exist.

- [ ] **Step 3: Add focused Codable IR types**

Create `DesignIR.swift` with these responsibilities and property names:

```swift
public struct DesignIR: Equatable, Sendable, Codable {
    public let version: Int
    public let pageID: UUID
    public let name: String
    public let viewport: DesignIRViewport
    public let root: String
    public let nodes: [DesignIRNode]
    public let colorTokens: [DesignIRColorToken]
    public let numberTokens: [DesignIRNumberToken]
    public let components: [DesignIRComponent]
}

public enum DesignIRNodeKind: String, Equatable, Sendable, Codable {
    case frame
    case text
    case rect
    case instance
}

public struct DesignIRNode: Equatable, Sendable, Codable {
    public let key: String
    public let kind: DesignIRNodeKind
    public let name: String?
    public let layout: DesignIRLayout
    public let text: String?
    public let typography: DesignIRTypography?
    public let style: DesignIRStyle?
    public let interaction: DesignIRInteraction?
    public let instance: DesignIRInstanceReference?
    public let numberBindings: DesignIRNumberBindings?
    public let responsive: DesignResponsiveOverrides?
    public let children: [String]
}
```

Also define:

- `DesignIRViewport(width: Double, height: Double)`;
- `DesignIRLayout(x:y:width:height:)`;
- `DesignIRTypography(fontSize:fontWeight:textAlign:fontFamily:)`;
- `DesignIRStyle(fill:hoverFill:pressFill:transitionMs:opacity:stroke:strokeWidth:cornerRadius:)`;
- `DesignIRInteraction(linkURL:linkPageID:)`;
- `DesignIRInstanceReference(component:variant:)`;
- `DesignIRNumberBindings(x:y:width:height:fontSize:cornerRadius:)`;
- `DesignIRColorToken(key:name:color:)`;
- `DesignIRNumberToken(key:name:value:)`;
- `DesignIRComponentVariant(key:name:root:)`;
- `DesignIRComponent(key:name:root:variants:)`.

Use custom `init(from:)` only to default absent arrays to `[]`. Do not normalize unknown enum
values inside Codable; unknown `kind` must fail.

- [ ] **Step 4: Add the complete provider and local Schema**

Create `DesignIRSchema.swift`. `parametersJSONSchema` must describe every property in the
types above, require `version`, `pageID`, `name`, `viewport`, `root`, and `nodes`, use
`"const": 1` for version, use the four exact node kinds, and set
`"additionalProperties": false` on the top level and every nested object.

Implement `validateJSONObject(_:)` as a recursive allowed-key validator before Codable
decoding. Use JSON paths such as `$.nodes[1].layout.width`. Return:

- `schema.unknownField` for an extra key;
- `schema.missingField` for a required key;
- `schema.typeMismatch` for a wrong JSON type;
- `schema.unsupportedVersion` when version is not `1`;
- `schema.unknownKind` for a node kind outside the four allowed values.

Keep the validator dependency-free and deterministic; return diagnostics in JSON path order.

Replace the literal schema in `AIProvider.swift`:

```swift
public static let proposeDesignDocument = AIToolDefinition(
    name: "propose_design_document",
    description: "Propose editable Design IR v1 for the current page. Use readable keys; do not generate UUIDs or schemaVersion. Every visible copy node must use kind text and provide text.",
    parametersJSONSchema: DesignIRSchema.parametersJSONSchema
)
```

- [ ] **Step 5: Add the normalized fixture**

Create `design-ir-normalized.json` from the strict fixture with `"390"`, `"844"`, and
`"24"` numeric strings and `"container"` as the root node kind. This fixture must not decode
strictly; Task 4 will give it `normalized` disposition through the explicit alias and numeric
normalizer.

- [ ] **Step 6: Run checks**

Run:

```bash
swift run NotionDIYModelChecks
swift build
```

Expected: both commands pass.

- [ ] **Step 7: Commit the IR contract**

```bash
git add Sources/NotionDIYCore/Domain/DesignIR.swift Sources/NotionDIYCore/Domain/DesignIRSchema.swift Sources/NotionDIYCore/Domain/AIProvider.swift Tests/NotionDIYModelChecks/DesignIRChecks.swift Tests/NotionDIYModelChecks/AIProviderChecks.swift Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift Tests/NotionDIYModelChecks/Fixtures/design-ir-strict.json Tests/NotionDIYModelChecks/Fixtures/design-ir-normalized.json
git commit -m "feat: define design IR contract"
```

---

### Task 3: Compile Design IR into a deterministic DesignDocument

**Files:**
- Create: `Sources/NotionDIYCore/Domain/DesignIRCompiler.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignIRChecks.swift`

**Interfaces:**
- Consumes: `DesignIR`, Task 1 diagnostics, existing `DesignDocument`,
  `DesignChangeSetValidator`, and `AIJSONUUIDRepair.stableUUID(from:)`.
- Produces:

```swift
public enum DesignIRCompiler {
    public static func compile(
        _ ir: DesignIR,
        diagnostics: [DesignDecodeDiagnostic] = []
    ) -> DesignDecodeOutcome
}
```

- [ ] **Step 1: Add failing compiler success checks**

Add checks that decode `design-ir-strict.json`, call `DesignIRCompiler.compile`, and assert:

```swift
try check(outcome.source == .designIR, "Compiled IR should report designIR source")
try check(outcome.disposition == .strict, "Strict IR should remain strict")
guard let changeSet = outcome.changeSet else {
    throw CheckFailure(description: "Strict IR should compile")
}
try check(changeSet.document.root.type == .frame, "IR root should compile as frame")
try check(changeSet.document.root.children.first?.text == "Hello", "Text should be preserved")
try check(changeSet.document.schemaVersion == 12, "Compiler should emit schema 12")
```

Decode and compile the same fixture twice and assert document IDs and every node ID are equal.

- [ ] **Step 2: Run checks and verify the compiler is missing**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `DesignIRCompiler` does not exist.

- [ ] **Step 3: Implement deterministic identifiers**

In `DesignIRCompiler.swift`, centralize namespace allocation:

```swift
private static func identifier(
    pageID: UUID,
    category: String,
    key: String
) -> UUID {
    AIJSONUUIDRepair.stableUUID(
        from: "design-ir-v1:\(pageID.uuidString.lowercased()):\(category):\(key)"
    )
}
```

Use categories `document`, `node`, `color-token`, `number-token`, `component`, and
`variant`. Reject duplicate keys before allocating IDs; never append traversal indexes to
resolve collisions.

- [ ] **Step 4: Add failing graph checks**

Add table-driven checks for:

- duplicate node key → `graph.duplicateKey`;
- missing root → `graph.unknownRoot`;
- root kind text → `graph.rootNotFrame`;
- unknown child → `graph.unknownNode`;
- node with two parents → `graph.multipleParents`;
- child cycle → `graph.cycle`;
- unowned node → `graph.orphanNode`;
- instance without reference → `graph.instanceReferenceMissing`;
- unknown component → `graph.unknownComponent`;
- variant not owned by component → `graph.unknownVariant`;
- component reference cycle → `graph.componentCycle`.

Each case must assert `.rejected`, `changeSet == nil`, and the exact diagnostic code.

- [ ] **Step 5: Implement graph validation before recursive construction**

Build dictionaries keyed by trimmed key, component key, and `(component, variant)` pair.
Reject empty keys. Traverse independently from the document root, each component root, and
each variant root. Track visiting/visited sets to detect cycles, and an owner map to reject
nodes reached from multiple roots or parents.

Sort diagnostics by `(path, code)` before returning so fixture output remains stable.

- [ ] **Step 6: Compile all supported domain fields**

Map IR values as follows:

```swift
DesignIRNodeKind.frame    -> DesignNodeType.frame
DesignIRNodeKind.text     -> DesignNodeType.text
DesignIRNodeKind.rect     -> DesignNodeType.rect
DesignIRNodeKind.instance -> DesignNodeType.instance
```

- `layout` maps to x/y/width/height;
- `typography` maps to fontSize/fontWeight/textAlign/fontFamily;
- `style` maps to fill/hoverFill/pressFill/transitionMs/opacity/stroke/strokeWidth/cornerRadius;
- `interaction` maps to linkURL/linkPageID;
- `numberBindings` maps to the six `*Token` fields and prefixes bare token keys with `$`;
- `responsive` maps directly;
- `children` recursively maps in declared order;
- instance component/variant keys map to deterministic component/variant UUIDs;
- tokens and component variants preserve declared order.

Reject negative width/height, non-finite values, opacity outside `0...1`, negative
strokeWidth/cornerRadius, text nodes without text, and non-instance nodes carrying an
instance reference. Use diagnostic codes prefixed by `value.`.

Construct:

```swift
let document = DesignDocument(
    schemaVersion: DesignDocument.currentSchemaVersion,
    id: identifier(pageID: ir.pageID, category: "document", key: ir.name),
    pageID: ir.pageID,
    name: ir.name,
    tokens: compiledColorTokens,
    numberTokens: compiledNumberTokens,
    components: compiledComponents,
    root: compiledRoot
)
let changeSet = DesignChangeSet(pageID: ir.pageID, document: document)
```

Run `DesignChangeSetValidator.validate` before returning success. Translate validation
failures to `domain.validation` errors instead of returning an invalid change set.

- [ ] **Step 7: Run compiler checks**

Run:

```bash
swift run NotionDIYModelChecks
swift build
```

Expected: both commands pass.

- [ ] **Step 8: Commit the compiler**

```bash
git add Sources/NotionDIYCore/Domain/DesignIRCompiler.swift Tests/NotionDIYModelChecks/DesignIRChecks.swift
git commit -m "feat: compile design IR deterministically"
```

---

### Task 4: Build the four-state decoder and safe legacy compatibility path

**Files:**
- Create: `Sources/NotionDIYCore/Domain/LegacyDesignDocumentDecoder.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift`
- Modify: `Sources/NotionDIYCore/Domain/DesignChangeSetDecodeError.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignIRChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`
- Create: `Tests/NotionDIYModelChecks/Fixtures/design-legacy-nested-document.json`
- Create: `Tests/NotionDIYModelChecks/Fixtures/design-ir-truncated.json`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces:

```swift
public enum LegacyDesignDocumentDecoder {
    public static func decode(
        object: [String: Any],
        syntaxDiagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome
}

public enum DesignChangeSetDecoding {
    public static func decodeOutcome(fromArgumentsJSON json: String) -> DesignDecodeOutcome
    public static func decode(fromArgumentsJSON json: String) throws -> DesignChangeSet
}
```

- [ ] **Step 1: Add failing disposition checks**

Cover the following matrix in `DesignIRChecks.swift`:

| Input | Expected source | Expected disposition | Required diagnostic |
|---|---|---|---|
| strict IR fixture | `designIR` | `strict` | none |
| numeric strings + `container` alias | `designIR` | `normalized` | `normalize.numberString`, `normalize.kindAlias` |
| full legacy object | `legacyDocument` | `strict` | none |
| full nested document string | `legacyDocument` | `recovered` | `legacy.nestedDocumentString` |
| trailing comma on complete object | detected source | `normalized` | `normalize.trailingComma` |
| truncated IR fixture | `designIR` or `unknown` | `rejected` | `json.truncated` |
| balanced valid prefix plus damaged suffix | detected source | `rejected` | `json.invalid` |
| legacy non-UUID ID | `legacyDocument` | `rejected` | `legacy.invalidUUID` |
| legacy duplicate ID | `legacyDocument` | `rejected` | `legacy.duplicateID` |
| legacy corner-radius array | `legacyDocument` | `rejected` | `legacy.lossyCornerRadius` |

- [ ] **Step 2: Run checks and observe the incomplete pipeline**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: new disposition checks fail because routing, normalization, and legacy policy are
not implemented.

- [ ] **Step 3: Implement conservative syntax normalization**

In `DesignChangeSetDecoding.swift`, implement this fixed order:

1. trim whitespace;
2. remove BOM and NUL, recording `normalize.sanitizedText`;
3. reject empty input;
4. if the last non-whitespace character is not `}`, reject as `json.truncated`;
5. try exact `JSONSerialization`;
6. if exact parsing fails, remove only commas followed by `}` or `]` while outside strings,
   record `normalize.trailingComma`, and retry;
7. if parsing still fails, reject as `json.invalid`.

Do not extract a substring, append closures, move properties, or inspect a balanced prefix.

Route objects containing a top-level `document` key to `LegacyDesignDocumentDecoder`; route
objects containing `version`, `root`, and `nodes` through `DesignIRSchema` and
`DesignIRCompiler`; reject other shapes as `input.unsupported`.

- [ ] **Step 4: Implement explicit IR normalizations**

Try strict Schema validation and typed decoding first. If strict decode fails, create one
normalized copy that:

- converts numeric strings only at documented numeric fields;
- maps `container`, `group`, `stack`, and `screen` to `frame`;
- maps `label`, `title`, `paragraph`, and `caption` to `text`;
- maps `rectangle`, `box`, `button`, `shape`, `circle`, `ellipse`, `image`, and `icon` to
  `rect`.

Record each conversion with JSON path, before, and after. Do not normalize any unregistered
kind. A successful normalized compile returns `.normalized`.

- [ ] **Step 5: Implement conservative legacy decoding**

`LegacyDesignDocumentDecoder` must:

1. require top-level `pageID` and `document`;
2. accept `document` as an object for strict/normalized paths;
3. accept `document` as a string only when the entire string parses to one object, recording
   `legacy.nestedDocumentString` and returning at least `.recovered`;
4. inspect the raw tree before `JSONDecoder` and reject:
   - non-UUID values at `id`, `pageID`, `componentID`, `variantID`, or `linkPageID`;
   - duplicate node, component, variant, or token IDs;
   - node types outside `frame`, `text`, `rect`, `instance`;
   - missing node geometry or children;
   - object/array corner radii;
   - unresolved instance references;
5. apply only numeric-string and registered-enum normalizations with diagnostics;
6. decode `DesignChangeSet` and run `DesignChangeSetValidator`.

Do not call `AIJSONUUIDRepair.repair` because it combines safe conversions with geometry,
type, UUID, and hierarchy guesses.

- [ ] **Step 6: Redirect the throwing compatibility wrapper**

Replace the body of `decode(fromArgumentsJSON:)` with:

```swift
let outcome = decodeOutcome(fromArgumentsJSON: json)
guard let changeSet = outcome.changeSet else {
    let summary = outcome.diagnostics
        .map { "\($0.path): \($0.message)" }
        .joined(separator: " ")
    throw DesignChangeSetDecodeError.rejected(summary)
}
return changeSet
```

This preserves callers that still need throwing behavior without hiding the outcome.

- [ ] **Step 7: Migrate old repair assertions**

In `DesignChangeSetChecks.swift`, change tests that previously expected lossy repairs to
assert `.rejected` with the exact policy diagnostic. Keep strict valid-document round trips
and safe numeric-string normalization checks. Do not delete fixtures that document rejected
provider behavior.

- [ ] **Step 8: Run the full core checks**

Run:

```bash
swift run NotionDIYModelChecks
swift build
```

Expected: both commands pass and truncated fixtures are rejected.

- [ ] **Step 9: Commit the four-state decoder**

```bash
git add Sources/NotionDIYCore/Domain/LegacyDesignDocumentDecoder.swift Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift Sources/NotionDIYCore/Domain/DesignChangeSetDecodeError.swift Tests/NotionDIYModelChecks/DesignIRChecks.swift Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift Tests/NotionDIYModelChecks/Fixtures/design-legacy-nested-document.json Tests/NotionDIYModelChecks/Fixtures/design-ir-truncated.json
git commit -m "feat: enforce explainable design decoding"
```

---

### Task 5: Add semantic fixture snapshots and disposition metrics

**Files:**
- Create: `Tests/NotionDIYModelChecks/DesignSemanticSnapshot.swift`
- Create: `Tests/NotionDIYModelChecks/DesignSemanticSnapshotChecks.swift`
- Modify: `Tests/NotionDIYModelChecks/main.swift`
- Create: `Tests/NotionDIYModelChecks/Fixtures/Snapshots/design-ir-strict.semantic.json`
- Create: `Tests/NotionDIYModelChecks/Fixtures/Snapshots/longcat-design.semantic.json`
- Modify: `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift`

**Interfaces:**
- Consumes: `DesignDecodeOutcome`.
- Produces:

```swift
struct DesignSemanticSnapshot: Equatable, Sendable, Codable {
    let documentName: String
    let pageID: UUID
    let nodes: [DesignSemanticNodeSnapshot]
    let componentReferences: [DesignSemanticComponentReference]

    static func make(from document: DesignDocument) -> DesignSemanticSnapshot
}
```

- [ ] **Step 1: Add failing stable snapshot checks**

Register `try runDesignSemanticSnapshotChecks()` after `runDesignIRChecks()`.

The checks must:

- compile `design-ir-strict.json`;
- create a `DesignSemanticSnapshot`;
- encode with `.prettyPrinted` and `.sortedKeys`;
- compare the normalized trailing-newline form with
  `Fixtures/Snapshots/design-ir-strict.semantic.json`;
- repeat the comparison after a second compile;
- assert the two encoded snapshots are byte-identical.

- [ ] **Step 2: Run checks and verify snapshot types are missing**

Run:

```bash
swift run NotionDIYModelChecks
```

Expected: compilation fails because `DesignSemanticSnapshot` does not exist.

- [ ] **Step 3: Implement the semantic projection**

Flatten each document, component root, and variant root in declared depth-first order.
Each node snapshot contains:

```swift
struct DesignSemanticNodeSnapshot: Equatable, Sendable, Codable {
    let path: String
    let id: UUID
    let type: DesignNodeType
    let name: String?
    let text: String?
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let fill: String?
    let stroke: String?
    let opacity: Double?
    let cornerRadius: Double?
    let componentID: UUID?
    let variantID: UUID?
}
```

Use paths such as `root`, `root/0`, `components/0/root`, and
`components/0/variants/0/root`. Do not include timestamps, dictionary iteration order, or
renderer-generated IDs.

- [ ] **Step 4: Add explicit fixture expectation and metric checks**

Create a fixed expectation table in `DesignSemanticSnapshotChecks.swift` for every existing
design fixture. Invalid/truncated fixtures must be expected as `.rejected`; valid fixtures
must declare their actual strict/normalized/recovered/rejected result after Task 4 policy.

Calculate counts with:

```swift
let counts = Dictionary(grouping: outcomes, by: \.disposition).mapValues(\.count)
let total = outcomes.count
print(
    "Design fixture outcomes: strict=\(counts[.strict, default: 0]) " +
    "normalized=\(counts[.normalized, default: 0]) " +
    "recovered=\(counts[.recovered, default: 0]) " +
    "rejected=\(counts[.rejected, default: 0]) total=\(total)"
)
```

Assert the exact expected disposition for each named fixture so rate changes require a
reviewed test update.

- [ ] **Step 5: Add golden files from reviewed semantic output**

Generate the two candidate projections through a temporary local invocation of the
production `DesignSemanticSnapshot.make` API, inspect the node counts, text, geometry,
styles, and component references, then add the reviewed JSON files with one trailing
newline. Do not add an automatic “update golden” mode to the production app.

If `longcat-design-args.json` is rejected under the safe policy, use the first existing
strict legacy fixture instead and name the snapshot after that fixture; keep the
expectation matrix entry for LongCat.

- [ ] **Step 6: Run regression checks**

Run:

```bash
swift run NotionDIYModelChecks
git diff --check
```

Expected: checks pass, print the exact four-state fixture counts, and both golden snapshots
match.

- [ ] **Step 7: Commit snapshots and metrics**

```bash
git add Tests/NotionDIYModelChecks/DesignSemanticSnapshot.swift Tests/NotionDIYModelChecks/DesignSemanticSnapshotChecks.swift Tests/NotionDIYModelChecks/main.swift Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift Tests/NotionDIYModelChecks/Fixtures/Snapshots
git commit -m "test: add design semantic fixture snapshots"
```

---

### Task 6: Integrate outcomes and explicit fallback actions in the chat store

**Files:**
- Modify: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Modify: `Tests/NotionDIYModelChecks/DesignIRChecks.swift`

**Interfaces:**
- Consumes: `DesignDecodeOutcome`.
- Produces:

```swift
struct PendingDesignChangeSet: Identifiable, Equatable {
    var id: UUID
    var outcome: DesignDecodeOutcome
    var status: Status
    var wasEmpty: Bool

    var changeSet: DesignChangeSet? { outcome.changeSet }
}
```

`AIChatStore` adds:

```swift
func retryRejectedDesign(messageID: UUID)
func requestHTMLForRejectedDesign(messageID: UUID)
```

- [ ] **Step 1: Add failing store-facing policy checks**

Use the pure outcome decisions added to `DesignDecodeOutcome` so executable checks can
exercise the policy without importing the app executable:

```swift
try check(strictOutcome.canApply, "Strict outcome should be applicable")
try check(normalizedOutcome.canApply, "Normalized outcome should be applicable")
try check(recoveredOutcome.canApply, "Recovered outcome should remain applicable")
try check(
    recoveredOutcome.requiresRepairConfirmation,
    "Recovered outcome should require confirmation"
)
try check(!rejectedOutcome.canApply, "Rejected outcome must not be applicable")
```

Add checks for all four dispositions and assert rejected is never applicable while recovered
requires the confirmation label.

- [ ] **Step 2: Verify the current automatic-fallback guard fails**

Run:

```bash
swift run NotionDIYModelChecks
if rg -n "pendingHTMLFallbackPrompt" Sources/NotionDIY/Features/Prototype/AIChatPanel.swift; then
  echo "Automatic HTML fallback is still present"
  exit 1
fi
```

Expected: model checks pass, then the source guard exits 1 because the current automatic HTML
fallback is still present.

- [ ] **Step 3: Store the full outcome**

Change `PendingDesignChangeSet` to own `outcome`, add the computed optional `changeSet`, and
update:

- page-mismatch synchronization;
- active proposal lookup;
- apply/dismiss methods;
- preview selection;
- tool-call result handling.

`processDesignToolCall` must always call `decodeOutcome`. For strict, normalized, and
recovered results, run the current page validation and create a pending card. For rejected
results, create a pending rejected card with no applicable change set rather than reducing
it to a generic chat error.

- [ ] **Step 4: Remove automatic HTML fallback**

Delete `pendingHTMLFallbackPrompt` and the post-tool-call branch that calls
`requestHTMLDesignFallback` automatically. Keep `lastUserDesignPrompt`.

Record enough local context with each rejected card to retry the same user intent. The two
explicit methods behave as follows:

- `retryRejectedDesign` dismisses the rejected card and calls the normal structured
  `beginSend` path with the original prompt and current page;
- `requestHTMLForRejectedDesign` dismisses the rejected card and calls the existing
  `requestHTMLDesignFallback` only after the button action.

Guard both actions against page mismatch, missing page, missing settings, and an active send.

- [ ] **Step 5: Update system instructions to request IR**

Replace references to “full DesignDocument” in the structured design system prompt and dual
comparison prompt with:

```text
Call propose_design_document with Design IR v1 for the current page.
Use readable unique keys and flat nodes. Do not generate UUIDs or schemaVersion.
```

Keep `pageID`, text-node, component-reference, and editable-design guidance.

- [ ] **Step 6: Run build and model checks**

Run:

```bash
swift build
swift run NotionDIYModelChecks
if rg -n "pendingHTMLFallbackPrompt" Sources/NotionDIY/Features/Prototype/AIChatPanel.swift; then
  exit 1
fi
```

Expected: both commands pass and there is no code path that automatically starts HTML after
a rejected design.

- [ ] **Step 7: Commit store integration**

```bash
git add Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift Sources/NotionDIY/Features/Prototype/AIChatPanel.swift Tests/NotionDIYModelChecks/DesignIRChecks.swift
git commit -m "feat: integrate explainable design outcomes"
```

---

### Task 7: Render status badges, diagnostics, and rejected actions

**Files:**
- Modify: `Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift`
- Modify: `Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift`
- Modify: `Sources/NotionDIY/Features/Prototype/AIChatPanel.swift`
- Modify: `Sources/NotionDIY/Localization/L10n.swift`

**Interfaces:**
- Consumes: Task 6 pending outcome and actions.
- Produces: an accessible proposal card for every decode disposition.

- [ ] **Step 1: Add the complete localized copy**

Add the same key set to the English and Simplified Chinese dictionaries:

```text
ai.designChangeset.state.strict
ai.designChangeset.state.normalized
ai.designChangeset.state.recovered
ai.designChangeset.state.rejected
ai.designChangeset.diagnostics.show
ai.designChangeset.diagnostics.hide
ai.designChangeset.diagnostics.count
ai.designChangeset.applyRecovered
ai.designChangeset.retryStructured
ai.designChangeset.useHTML
ai.designChangeset.rejectedSummary
ai.designChangeset.diagnostic.change
```

Use these Chinese action labels exactly:

- `strict`: “格式已验证”
- `normalized`: “已标准化”
- `recovered`: “已修复 %d 项”
- `rejected`: “已拒绝”
- recovered apply: “确认修复并应用”
- retry: “重新生成结构化设计”
- HTML: “改用 HTML 预览”

- [ ] **Step 2: Make the card shell support rejected cards**

Extend `ChangeSetCardShell` with optional primary/secondary action presentation rather than
assuming every pending card has Apply and Dismiss. Preserve existing block and HTML card
call sites through initializer defaults so their UI does not change.

A rejected design card has no apply button. It presents the retry and HTML actions supplied
by `DesignChangeSetCardView`.

- [ ] **Step 3: Render disposition and diagnostics**

In `DesignChangeSetCardView`:

- show a label with `checkmark.shield.fill` for strict;
- show `wand.and.stars` for normalized;
- show `exclamationmark.triangle.fill` in warning color for recovered;
- show `xmark.octagon.fill` in error color for rejected;
- use `DisclosureGroup` for normalized/recovered diagnostics;
- render each diagnostic path and message, plus `before → after` when both exist;
- use “确认修复并应用” for recovered;
- disable apply on page mismatch;
- show retry and HTML actions only for rejected.

Keep the card at the existing maximum width and allow diagnostic text to wrap. Use
`WorkspaceChrome` spacing, typography, status colors, and system controls; do not add
hard-coded color literals.

- [ ] **Step 4: Wire rejected actions**

Pass:

```swift
onRetry: { store.retryRejectedDesign(messageID: message.id) }
onUseHTML: { store.requestHTMLForRejectedDesign(messageID: message.id) }
```

from `AIChatPanel` to the design card. Strict, normalized, and recovered cards receive no
rejected actions.

- [ ] **Step 5: Build and launch**

Run:

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
```

Expected:

- build succeeds;
- model checks pass;
- the app becomes visible and frontmost.

- [ ] **Step 6: Perform visual acceptance**

At approximately 1440×900 and 900×700:

- inject or generate one card for each disposition;
- expand normalized and recovered diagnostics;
- confirm no diagnostic text clips horizontally;
- confirm recovered uses the confirmation-specific apply label;
- confirm rejected exposes only retry, HTML, and dismiss actions;
- confirm keyboard focus reaches the disclosure and all actions;
- confirm existing block and HTML cards retain their previous action layout.

Save screenshots under `.tmp/p2-visual-checks/`; do not commit them unless the progress
document explicitly links them as review evidence.

- [ ] **Step 7: Commit the proposal UI**

```bash
git add Sources/NotionDIY/Features/AI/ChangeSetCardShell.swift Sources/NotionDIY/Features/AI/DesignChangeSetCardView.swift Sources/NotionDIY/Features/Prototype/AIChatPanel.swift Sources/NotionDIY/Localization/L10n.swift
git commit -m "feat: show design parse diagnostics"
```

---

### Task 8: Update project progress and run final verification

**Files:**
- Modify: `docs/2026-07-26-project-progress-and-optimization.md`
- Modify: `docs/superpowers/specs/2026-07-27-p2-json-contract-design.md`

**Interfaces:**
- Consumes: final fixture counts, visual checks, and all implementation commits.
- Produces: an evidence-backed P2 status and final verification record.

- [ ] **Step 1: Update the progress document with measured results**

Under P2, record:

- tool contract switched to Design IR v1;
- compiler and deterministic UUID strategy;
- safe legacy boundary;
- exact fixture totals for strict, normalized, recovered, and rejected;
- golden snapshot filenames;
- explicit HTML fallback behavior;
- desktop and narrow-window visual acceptance status;
- remaining gaps, if a completion criterion is not met.

Do not mark P2 complete when a required fixture, UI state, or verification command is still
failing.

- [ ] **Step 2: Mark the approved design spec implemented**

Change the spec status from `待实施` to `已实施` only if all completion criteria are met.
Append a short implementation evidence section listing the implementation commit hashes and
the final fixture counts.

- [ ] **Step 3: Run final automated verification**

Run:

```bash
swift build
swift run NotionDIYModelChecks
Scripts/check-app-launch.sh
git diff --check
git status --short --branch
```

Expected:

- `swift build` exits 0;
- model checks print `Model checks passed` and the four-state fixture summary;
- launch script prints `PASS: NotionDIY is visible and frontmost.`;
- `git diff --check` emits no errors;
- only intentional P2 files and the user-owned `.tmp/` state appear.

- [ ] **Step 4: Review the complete diff against the design spec**

Check every section of
`docs/superpowers/specs/2026-07-27-p2-json-contract-design.md` against the implementation.
Specifically search for forbidden behavior:

```bash
rg -n "repairTruncatedJSON|repairBalancedJSONPrefix|pendingHTMLFallbackPrompt|requestHTMLDesignFallback" Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift Sources/NotionDIYCore/Domain/LegacyDesignDocumentDecoder.swift Sources/NotionDIY/Features/Prototype/AIChatPanel.swift
```

Expected:

- design decoding does not call truncated or balanced-prefix repair;
- `pendingHTMLFallbackPrompt` is absent;
- `requestHTMLDesignFallback` is reachable only from the explicit HTML action.

- [ ] **Step 5: Commit documentation and verification evidence**

```bash
git add docs/2026-07-26-project-progress-and-optimization.md docs/superpowers/specs/2026-07-27-p2-json-contract-design.md
git commit -m "docs: record P2 JSON pipeline results"
```

- [ ] **Step 6: Request final code review**

Use `superpowers:requesting-code-review` to review the completed P2 branch against the
approved spec. Resolve findings through `superpowers:receiving-code-review`, rerun all final
verification commands, and only then use `superpowers:finishing-a-development-branch` for
the integration choice.
