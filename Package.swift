// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "swift-dce",
  platforms: [.macOS(.v10_15)],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.6.2"),
    .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "603.0.2"),
    .package(
      url: "https://github.com/swiftlang/indexstore-db.git",
      revision: "003ac41513ba291f10ff1a0147ae68588914668d"),
  ],
  targets: [
    // Targets are the basic building blocks of a package, defining a module or a test suite.
    // Targets can depend on other targets in this package and products from dependencies.
    .executableTarget(
      name: "swift-dce",
      dependencies: [
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "SwiftParser", package: "swift-syntax"),
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "IndexStoreDB", package: "indexstore-db"),
      ],
      path: "Sources/SwiftDCE"
    ),
    .testTarget(
      name: "swift-dceTests",
      dependencies: ["swift-dce"],
      path: "Tests/SwiftDCETests"
    ),
  ],
  swiftLanguageModes: [.v6]
)
