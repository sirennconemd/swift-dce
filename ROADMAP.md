# Swift DCE Roadmap

Goal: the default open-source dead-code tool for Swift: fast, conservative, CI-friendly, and boring to trust.

## MVP: SwiftPM, report-only

1. Build an index
   - Run `swift build` with an index store path.
   - Read compiler references from the index instead of guessing from text.

2. Collect declarations
   - Parse `.swift` files with SwiftSyntax.
   - Track functions, types, properties, enum cases, initializers, extensions, protocols.
   - Store: module, symbol name/USR, kind, access level, source range.

3. Mark roots
   - Always keep `public`/`open` API by default.
   - Keep entry points: `@main`, `main.swift`, tests, previews.
   - Keep dynamic/runtime symbols: `@objc`, `dynamic`, `IBAction`, `IBOutlet`, `NSManaged`.
   - Allow `// swift-dce: keep` for unavoidable cases.

4. Mark reachable
   - Use index references to build declaration -> declaration edges.
   - Walk from roots.
   - Anything unvisited and removable is a finding.

5. Output
   - Human text by default.
   - `--json` for CI/editor integrations.
   - Non-zero exit with `--strict`.

## First supported scope

- Swift Package Manager projects only.
- macOS CLI; add Linux once the IndexStoreDB dependency builds there.
- Report private/internal dead declarations.
- No auto-delete yet.

Skipped initially: Xcode project parsing, whole-workspace heuristics, config files, auto-fix. Add them after the core detector is trusted.

## Safety rules

- False negatives are acceptable; false positives are not.
- If unsure, keep the symbol.
- Do not report public/open declarations unless the user opts into closed-world analysis.
- Treat reflection/dynamic attributes as roots.
- Ignore generated/vendor paths by default: `.build`, `DerivedData`, `Pods`, `.swiftpm`.

## CLI shape

```sh
swift-dce scan [path]
swift-dce scan --json
swift-dce scan --strict
swift-dce scan --include-public
```

Example output:

```text
Sources/App/UserService.swift:42:7  unused type UserCache
Sources/App/Auth.swift:88:10       unused function refreshLegacyToken()
```

## Architecture

```text
CLI
 └─ Scanner
     ├─ BuildIndexer        runs swift build / finds index store
     ├─ DeclarationCollector parses source declarations
     ├─ ReferenceGraph      loads symbol references
     ├─ Reachability        mark-and-sweep
     └─ Reporter            text/json
```

Keep these as plain structs/functions until duplication hurts.

## Milestones

1. Skeleton CLI + `swift-dce scan`.
2. File discovery and ignored paths.
3. Declaration collection from SwiftSyntax.
4. Index-store reference loading.
5. Reachability + conservative findings.
6. JSON output + strict exit code.
7. Dogfood on this repo and 3 real SwiftPM packages.
8. Only then: Xcode support.
9. Only then: `--fix` for simple whole-declaration removals.

## Later, if needed

- `.swift-dce.yml` for excludes/keeps.
- Xcode workspace/project support via `xcodebuild` index stores.
- Editor/LSP integration.
- GitHub Action wrapper.
- Baseline file for gradual adoption.
- Safe autofix.
