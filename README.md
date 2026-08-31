# Swift Dead-Code Elimination (dce)

Conservative dead-code reporting for Swift Package Manager projects.

> [!WARNING]
> Swift DCE is experimental and under active development. Expect incomplete detection and CLI changes. It only reports findings; it never modifies source files.

## Requirements

- Swift 6.3 or newer
- macOS 10.15 or newer
- `libIndexStore` from the active Swift toolchain

## Install from source

```sh
git clone <repository-url>
cd swift-dce
swift build -c release
```

The executable is at `.build/release/swift-dce`.

## Usage

```text
swift-dce scan [path] [--json] [--strict] [--include-public]
```

```sh
.build/release/swift-dce scan /path/to/package
```

- `--json` emits machine-readable findings.
- `--strict` exits with status 1 when findings exist.
- `--include-public` enables closed-world analysis of public API.

The scanner builds the package and its tests with indexing enabled, parses declarations with SwiftSyntax, and follows compiler references from conservatively retained entry points. Public/open API, tests, previews, attributed declarations, protocol/conformance members, overrides, dynamic declarations, and `package` declarations are retained by default.

Add `// swift-dce: keep` immediately above a declaration when runtime use cannot be indexed. Set `INDEXSTORE_LIBRARY_PATH` if `libIndexStore` is outside the active Swift toolchain's standard location.

Exit status `1` indicates strict-mode findings; argument, build, and scan failures return nonzero.

## Current scope

SwiftPM projects only. Xcode projects, configuration files, baselines, and automatic fixes are not supported yet. See the [roadmap](ROADMAP.md).

## Contributing

Bug reports and focused contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
