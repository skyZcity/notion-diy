# Task 4 Report: Four-State Decoder and Safe Legacy Compatibility Path

**Status:** complete  
**Commit:** `feat: enforce explainable design decoding` (5fac1ef)

## Summary

Implemented the complete four-state decoder (`strict` / `normalized` / `recovered` / `rejected`) with conservative legacy compatibility. The throwing `decode(fromArgumentsJSON:)` wrapper now delegates to `decodeOutcome(fromArgumentsJSON:)`, preserving backward compatibility for callers that still need the throwing API.

## Files Created

- `Sources/NotionDIYCore/Domain/LegacyDesignDocumentDecoder.swift` — conservative legacy `{pageID, document}` decoder with raw-tree inspection, UUID validation, duplicate-ID detection, lossy-corner-radius rejection, unresolved-instance rejection, and safe numeric-string + kind-alias normalization.
- `Tests/NotionDIYModelChecks/Fixtures/design-ir-truncated.json` — IR fixture truncated mid-value (no terminal `}`).
- `Tests/NotionDIYModelChecks/Fixtures/design-legacy-nested-document.json` — legacy fixture with `document` as a nested JSON string (recovery path).

## Files Modified

- `Sources/NotionDIYCore/Domain/DesignChangeSetDecoding.swift` — replaced the old `decodeOutcome` stub with the full four-state pipeline: trim → BOM/NUL sanitation → empty rejection → terminal-`}` truncation check → pre-parse trailing-comma detection and removal → JSON parsing → routing (`document` → legacy, `version`+`root`+`nodes` → Design IR, else → `input.unsupported`). The throwing wrapper now calls `decodeOutcome` and throws `DesignChangeSetDecodeError.rejected` on failure.
- `Tests/NotionDIYModelChecks/DesignIRChecks.swift` — added 13 new checks covering the full disposition/source/diagnostic matrix and outcome policy (`canApply`, `requiresRepairConfirmation`).
- `Tests/NotionDIYModelChecks/DesignChangeSetChecks.swift` — migrated 10 tests that previously expected lossy repair to assert `.rejected` with exact policy diagnostics (`legacy.invalidUUID`, `legacy.lossyCornerRadius`, `legacy.unresolvedInstance`, `legacy.unknownNodeType`, `legacy.duplicateID`, `legacy.missingChildren`, `json.invalid`). Kept the round-trip test, the per-corner-keys test (strict, no repair), and all non-decode tests unchanged.

## Syntax Processing Order (per plan)

1. Trim whitespace
2. BOM/NUL sanitation (records `normalize.sanitizedText`)
3. Empty rejection (`json.truncated`)
4. Terminal-`}` check (`json.truncated` if last non-whitespace ≠ `}`)
5. Pre-parse trailing-comma detection (outside strings); if found, remove and record `normalize.trailingComma`
6. Exact `JSONSerialization` parsing
7. If parse fails → `json.invalid`

## Routing

- Top-level `document` key → `LegacyDesignDocumentDecoder`
- Top-level `version` + `root` + `nodes` → `DesignIRSchema` validation + `DesignIRCompiler`
- Otherwise → `input.unsupported`

## Disposition Matrix (verified by checks)

| Input | Source | Disposition | Diagnostic(s) |
|---|---|---|---|
| strict IR fixture | designIR | strict | none |
| numeric strings + `container` alias | designIR | normalized | `normalize.numberString`, `normalize.kindAlias` |
| valid legacy object | legacyDocument | strict | none |
| nested document string | legacyDocument | recovered | `legacy.nestedDocumentString` |
| trailing comma | legacyDocument | normalized | `normalize.trailingComma` |
| truncated IR fixture | unknown | rejected | `json.truncated` |
| corrupted JSON ending with `}` | unknown | rejected | `json.invalid` |
| non-UUID ID | legacyDocument | rejected | `legacy.invalidUUID` |
| duplicate ID | legacyDocument | rejected | `legacy.duplicateID` |
| cornerRadius array | legacyDocument | rejected | `legacy.lossyCornerRadius` |
| instance without componentID | legacyDocument | rejected | `legacy.unresolvedInstance` |
| missing children | legacyDocument | rejected | `legacy.missingChildren` |
| numeric fontWeight (type mismatch) | legacyDocument | rejected | `json.invalid` |

## What Was NOT Done (per spec constraints)

- No call to `AIJSONUUIDRepair.repair` in the new pipeline.
- No balanced-prefix extraction, closure appending, property moving, geometry/type/UUID/hierarchy guessing.
- No lossy corner-radius compression (object/array → single value).
- No silent instance demotion.
- Legacy fixture files preserved (not deleted) to document rejected provider behavior.

## Verification

- `swift build` — pass
- `swift run NotionDIYModelChecks` — pass ("Model checks passed")
- `git diff --check` — no errors

---

## Review Round 1 Fixes (5232c0e → 5fac1ef → f648f9c)

**Commit:** `fix: address decoder review findings` (f648f9c)

### Finding 1 (Major): document metadata IDs pollute content-ID uniqueness

**Root cause:** `inspectRawTree` inserted `document.id` and `document.pageID` into the same `seenIDs` pool used for node/component/variant/token IDs, causing equal document metadata IDs to be rejected as `legacy.duplicateID`.

**Fix:** Validate document.id and document.pageID for UUID format only; never insert them into the content seenIDs pool. Only node/component/variant/token IDs are globally duplicate-checked.

**Test added:** `checkLegacyDocumentIDEqualsPageIDNotDuplicate` — creates a legacy input where `document.id == document.pageID` (same UUID) and asserts `strict` disposition with no `legacy.duplicateID` diagnostic.

### Finding 2 (Major): documented numeric-string paths incomplete

**Root cause:** Neither the IR normalizer nor the legacy normalizer handled numeric strings in responsive overrides (compact/regular/phone/tablet/desktop `x/y/width/height/fontSize`) or `numberTokens[].value`.

**Fix:**
- IR path: added responsive override normalization in `normalizeIRNode` and `numberTokens[].value` normalization in `normalizeIRObject`.
- Legacy path: added responsive override normalization in `normalizeNode` and `numberTokens[].value` normalization in `normalizeLegacyTree`.
- All normalizations record exact JSON paths and before/after diagnostics.

**Tests added:**
- `checkIRResponsiveNumericStringNormalization` — IR fixture with responsive compact/regular numeric strings → `normalized` with `normalize.numberString` at responsive paths.
- `checkIRNumberTokenNumericStringNormalization` — IR fixture with `numberTokens[].value` as string → `normalized`.
- `checkLegacyResponsiveNumericStringNormalization` — legacy fixture with phone/tablet responsive numeric strings → `normalized`.
- `checkLegacyNumberTokenNumericStringNormalization` — legacy fixture with `numberTokens[].value` as string → `normalized`.

### Finding 3 (Major): per-corner radii silently lost

**Root cause:** `inspectNode` only checked `cornerRadius` for array/object type but did not check for per-corner keys (`radiusTopLeft`, `radiusTopRight`, `radiusBottomLeft`, `radiusBottomRight`). These keys survived raw inspection and were silently discarded by `JSONDecoder`.

**Fix:** Added per-corner key detection in `inspectNode` — rejects any node containing `radiusTopLeft/radiusTopRight/radiusBottomLeft/radiusBottomRight` with `legacy.lossyCornerRadius` at the exact offending path.

**Tests updated:**
- `checkLegacyPerCornerRadiiRejected` (DesignIRChecks) — focused test asserting rejection and `legacy.lossyCornerRadius`.
- `checkDesignChangeSetDecodeRepairsPerCornerRadiusKeys` (DesignChangeSetChecks) — changed from strict-ignored to rejected with `legacy.lossyCornerRadius`.

### Finding 4 (Minor): malformed but source-identifiable JSON reports `.unknown`

**Root cause:** When JSON parsing failed, the source was always `.unknown` even when top-level keys could identify the format.

**Fix:** Added `classifySourceFromTopLevelKeys` — scans the raw JSON string for top-level key tokens outside string literals at depth 1. If a `document` key is lexically identifiable, reports `legacyDocument`; if `version`+`root`+`nodes` are identifiable, reports `designIR`; otherwise `unknown`. Only top-level keys are considered; keys inside string values or nested objects are ignored.

**Tests added:**
- `checkMalformedJSONSourceClassification` — balanced JSON with damaged suffix containing top-level `document` key → `legacyDocument`; containing `version`/`root`/`nodes` → `designIR`.
- `checkMalformedJSONKeysInsideStringsNotClassified` — JSON with "document" and "version" only inside string values → `unknown`.

### Finding 5 (Minor): three rejection checks can mask the actual error

**Root cause:** DeepSeek, failed-6181, and orphan-y fixture checks asserted only `.rejected` without `changeSet == nil` or exact diagnostic codes.

**Fix:** Added `changeSet == nil` and `json.invalid` diagnostic assertions to all three fixture tests.

### Verification (post-fix)

- `swift build` — pass
- `swift run NotionDIYModelChecks` — pass ("Model checks passed")
- `git diff --check` — no errors
