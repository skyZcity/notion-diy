import Foundation
import NotionDIYCore

func runDesignSemanticSnapshotChecks() throws {
    try checkDesignSemanticSnapshotGoldenStrict()
    try checkDesignSemanticSnapshotGoldenDeepSeekRepaired()
    try checkDesignSemanticSnapshotComponentVariantPaths()
    try checkDesignFixtureDispositionMatrix()
}

// MARK: - Helpers

private func loadFixture(_ name: String) throws -> String {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/\(name)")
    return try String(contentsOf: fixtureURL, encoding: .utf8)
}

private func encodeSnapshot(_ snapshot: DesignSemanticSnapshot) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(snapshot)
    let raw = String(decoding: data, as: UTF8.self)
    let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))
    return trimmed + "\n"
}

private func loadGolden(_ name: String) throws -> String {
    let goldenURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/Snapshots/\(name)")
    return try String(contentsOf: goldenURL, encoding: .utf8)
}

private func compileAndSnapshot(fromFixture fixtureName: String) throws
    -> (outcome: DesignDecodeOutcome, snapshot: DesignSemanticSnapshot, encoded: String)
{
    let json = try loadFixture(fixtureName)
    let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
    guard let changeSet = outcome.changeSet else {
        throw CheckFailure(description: "\(fixtureName) should produce a change set")
    }
    let snapshot = DesignSemanticSnapshot.make(from: changeSet.document)
    let encoded = try encodeSnapshot(snapshot)
    return (outcome, snapshot, encoded)
}

// MARK: - Golden: design-ir-strict

private func checkDesignSemanticSnapshotGoldenStrict() throws {
    let first = try compileAndSnapshot(fromFixture: "design-ir-strict.json")
    let golden = try loadGolden("design-ir-strict.semantic.json")
    try check(first.encoded == golden, "design-ir-strict semantic snapshot should match golden")
    try check(first.outcome.disposition == .strict, "design-ir-strict should be strict")
    try check(first.outcome.source == .designIR, "design-ir-strict source should be designIR")
    try check(first.outcome.canApply, "design-ir-strict should be applicable")

    let second = try compileAndSnapshot(fromFixture: "design-ir-strict.json")
    try check(
        first.encoded == second.encoded,
        "Two encoded snapshots of design-ir-strict must be byte-identical"
    )
}

// MARK: - Golden: deepseek-design-args-repaired (first strict legacy fixture)

private func checkDesignSemanticSnapshotGoldenDeepSeekRepaired() throws {
    let first = try compileAndSnapshot(fromFixture: "deepseek-design-args-repaired.json")
    let golden = try loadGolden("deepseek-design-args-repaired.semantic.json")
    try check(
        first.encoded == golden,
        "deepseek-design-args-repaired semantic snapshot should match golden"
    )
    try check(first.outcome.disposition == .strict, "deepseek-design-args-repaired should be strict")
    try check(first.outcome.source == .legacyDocument, "deepseek-design-args-repaired source should be legacyDocument")
    try check(first.outcome.canApply, "deepseek-design-args-repaired should be applicable")

    let second = try compileAndSnapshot(fromFixture: "deepseek-design-args-repaired.json")
    try check(
        first.encoded == second.encoded,
        "Two encoded snapshots of deepseek-design-args-repaired must be byte-identical"
    )
}

// MARK: - In-memory component+variant model check

private func checkDesignSemanticSnapshotComponentVariantPaths() throws {
    let componentID = fixedUUID("00000000-0000-0000-0000-00000000AA01")
    let variantID = fixedUUID("00000000-0000-0000-0000-00000000AA02")
    let rootID = fixedUUID("00000000-0000-0000-0000-00000000AA03")
    let childID = fixedUUID("00000000-0000-0000-0000-00000000AA04")
    let compRootID = fixedUUID("00000000-0000-0000-0000-00000000AA05")
    let compChildID = fixedUUID("00000000-0000-0000-0000-00000000AA06")
    let varRootID = fixedUUID("00000000-0000-0000-0000-00000000AA07")
    let varChildID = fixedUUID("00000000-0000-0000-0000-00000000AA08")
    let docID = fixedUUID("00000000-0000-0000-0000-00000000AA09")
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000AA10")

    let document = DesignDocument(
        schemaVersion: 12,
        id: docID,
        pageID: pageID,
        name: "CVTest",
        tokens: [],
        numberTokens: [],
        components: [
            DesignComponent(
                id: componentID,
                name: "Button",
                root: DesignNode(
                    id: compRootID,
                    type: .frame,
                    name: "BtnRoot",
                    x: 0, y: 0, width: 100, height: 40,
                    children: [
                        DesignNode(
                            id: compChildID,
                            type: .text,
                            name: "BtnLabel",
                            x: 8, y: 8, width: 84, height: 24,
                            text: "Click"
                        )
                    ]
                ),
                variants: [
                    DesignComponentVariant(
                        id: variantID,
                        name: "Primary",
                        root: DesignNode(
                            id: varRootID,
                            type: .frame,
                            name: "PrimaryRoot",
                            x: 0, y: 0, width: 100, height: 40,
                            fill: "#007AFF",
                            children: [
                                DesignNode(
                                    id: varChildID,
                                    type: .text,
                                    name: "PrimaryLabel",
                                    x: 8, y: 8, width: 84, height: 24,
                                    text: "Primary"
                                )
                            ]
                        )
                    )
                ]
            )
        ],
        root: DesignNode(
            id: rootID,
            type: .frame,
            name: "Screen",
            x: 0, y: 0, width: 390, height: 844,
            children: [
                DesignNode(
                    id: childID,
                    type: .instance,
                    name: "BtnInstance",
                    x: 24, y: 100, width: 100, height: 40,
                    componentID: componentID,
                    variantID: variantID
                )
            ]
        )
    )

    let snapshot = DesignSemanticSnapshot.make(from: document)

    // Verify depth-first node paths
    let expectedPaths = [
        "root",
        "root/0",
        "components/0/root",
        "components/0/root/0",
        "components/0/variants/0/root",
        "components/0/variants/0/root/0",
    ]
    let actualPaths = snapshot.nodes.map(\.path)
    try check(actualPaths == expectedPaths, "Node paths must be depth-first in declared order. Got: \(actualPaths)")

    // Verify node identity
    try check(snapshot.nodes[0].id == rootID, "root node id")
    try check(snapshot.nodes[1].id == childID, "root/0 node id")
    try check(snapshot.nodes[2].id == compRootID, "component root id")
    try check(snapshot.nodes[3].id == compChildID, "component child id")
    try check(snapshot.nodes[4].id == varRootID, "variant root id")
    try check(snapshot.nodes[5].id == varChildID, "variant child id")

    // Verify instance preserves componentID/variantID
    try check(snapshot.nodes[1].componentID == componentID, "instance componentID")
    try check(snapshot.nodes[1].variantID == variantID, "instance variantID")

    // Verify component reference identity
    try check(snapshot.componentReferences.count == 1, "Should have 1 component reference")
    let compRef = snapshot.componentReferences[0]
    try check(compRef.path == "components/0", "component ref path")
    try check(compRef.id == componentID, "component ref id")
    try check(compRef.name == "Button", "component ref name")
    try check(compRef.rootPath == "components/0/root", "component ref rootPath")

    // Verify variant reference identity
    try check(compRef.variants.count == 1, "Should have 1 variant reference")
    let varRef = compRef.variants[0]
    try check(varRef.path == "components/0/variants/0", "variant ref path")
    try check(varRef.id == variantID, "variant ref id")
    try check(varRef.name == "Primary", "variant ref name")
    try check(varRef.rootPath == "components/0/variants/0/root", "variant ref rootPath")
}

// MARK: - Fixture disposition matrix

private func checkDesignFixtureDispositionMatrix() throws {
    let expectedDispositions: [String: DesignDecodeDisposition] = [
        "arc-pie-design-args.json": .rejected,
        "deepseek-design-args-repaired.json": .strict,
        "deepseek-design-args.json": .rejected,
        "design-ir-normalized.json": .normalized,
        "design-ir-strict.json": .strict,
        "design-ir-truncated.json": .rejected,
        "design-legacy-nested-document.json": .recovered,
        "echat-design-args.json": .rejected,
        "failed-6181-design-args.json": .rejected,
        "failed-cornerradius-array-design-args.json": .rejected,
        "failed-orphan-y-design-args.json": .rejected,
        "login-dual-design-args.json": .rejected,
        "longcat-design-args.json": .rejected,
        "longcat-stream-args.json": .rejected,
        "terminal3-design-args.json": .rejected,
    ]

    let fixturesDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
    let fileManager = FileManager.default
    let contents = try fileManager.contentsOfDirectory(
        at: fixturesDir,
        includingPropertiesForKeys: nil
    )
    let discoveredFixtures = contents
        .filter { $0.pathExtension == "json" }
        .map { $0.lastPathComponent }
        .sorted()

    let expectedNames = expectedDispositions.keys.sorted()
    try check(
        discoveredFixtures == expectedNames,
        "Discovered fixture filenames must match expectation table. " +
        "Discovered: \(discoveredFixtures), Expected: \(expectedNames)"
    )

    var outcomes: [(String, DesignDecodeDisposition)] = []
    for name in discoveredFixtures {
        let json = try loadFixture(name)
        let outcome = DesignChangeSetDecoding.decodeOutcome(fromArgumentsJSON: json)
        let expected = expectedDispositions[name]!
        try check(
            outcome.disposition == expected,
            "Fixture \(name) expected \(expected.rawValue) but got \(outcome.disposition.rawValue)"
        )
        outcomes.append((name, outcome.disposition))
    }

    let counts = Dictionary(grouping: outcomes, by: \.1).mapValues(\.count)
    let total = outcomes.count
    print(
        "Design fixture outcomes: strict=\(counts[.strict, default: 0]) " +
        "normalized=\(counts[.normalized, default: 0]) " +
        "recovered=\(counts[.recovered, default: 0]) " +
        "rejected=\(counts[.rejected, default: 0]) total=\(total)"
    )

    try check(counts[.strict, default: 0] == 2, "Expected exactly 2 strict fixtures")
    try check(counts[.normalized, default: 0] == 1, "Expected exactly 1 normalized fixture")
    try check(counts[.recovered, default: 0] == 1, "Expected exactly 1 recovered fixture")
    try check(counts[.rejected, default: 0] == 11, "Expected exactly 11 rejected fixtures")
}
