# Contributing

Swift DCE is experimental. Before proposing a large feature, open an issue so the scope can be agreed first. Bug reports should include the Swift version, operating system, a minimal package that reproduces the problem, and the command output.

## Development

```sh
swift format --in-place --recursive Package.swift Sources Tests
swift test
```

If [SwiftLint](https://github.com/realm/SwiftLint) is installed:

```sh
swiftlint lint --strict
```

Keep changes small, add one focused test for changed behavior, and update the README when the CLI or supported scope changes.
