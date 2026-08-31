# Swift DCE

Conservative dead-code reporting for Swift Package Manager projects.

```sh
swift build -c release
.build/release/swift-dce scan /path/to/package
```

## Usage

```text
swift-dce scan [path] [--json] [--strict] [--include-public]
```

- `--json` emits machine-readable findings.
- `--strict` exits with status 1 when findings exist.
- `--include-public` enables closed-world analysis of public API.

The scanner builds the package and its tests with indexing enabled, parses declarations with SwiftSyntax, and follows compiler references from entry points and conservatively retained declarations. It never modifies source files.

Public/open API, tests, previews, attributed declarations, protocol/conformance members, overrides, dynamic declarations, and `package` declarations are retained by default. Add `// swift-dce: keep` immediately above a declaration when runtime use cannot be indexed.

Set `INDEXSTORE_LIBRARY_PATH` if `libIndexStore` is outside the active Swift toolchain's standard location.

Exit statuses: `0` success, `1` strict-mode findings, `2` usage/build/scan error.
