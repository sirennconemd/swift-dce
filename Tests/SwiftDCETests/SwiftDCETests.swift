import Foundation
import IndexStoreDB
import Testing

@testable import SwiftDCE

typealias DLocation = SwiftDCE.SourceLocation

@Test func parsesCLIOptions() throws {
  let options = try ScanOptions.parse(["Project", "--json", "--strict"])
  #expect(options.path == "Project")
  #expect(options.json)
  #expect(options.strict)
  #expect(throws: (any Error).self) { try ScanOptions.parse(["a", "b"]) }
}

@Test func collectsDeclarationsAndSafetyMetadata() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("Sample.swift")
  try """
  // swift-dce: keep
  func retained() {}
  struct Value: Codable {
      var implicitWitness: Int
  }
  func unused() { let local = 1 }
  """.write(to: file, atomically: true, encoding: .utf8)
  let target = PackageTarget(name: "Sample", path: ".", sources: ["Sample.swift"], type: "library")
  let declarations = try DeclarationCollector().collect(file: file, target: target)

  #expect(declarations.first { $0.name == "retained" }?.keep == true)
  #expect(declarations.first { $0.name == "implicitWitness" }?.eligible == false)
  #expect(declarations.first { $0.name == "unused" }?.eligible == true)
  #expect(!declarations.contains { $0.name == "local" })
}

// swiftlint:disable:next function_body_length
@Test func walksFromMainAndSuppressesChildrenOfDeadTypes() {
  let path = "/tmp/Sample.swift"
  let typeLocation = DLocation(path: path, line: 1, column: 8)
  let mainLocation = DLocation(path: path, line: 2, column: 17)
  let usedLocation = DLocation(path: path, line: 5, column: 6)
  let deadLocation = DLocation(path: path, line: 6, column: 6)
  let publicLocation = DLocation(path: path, line: 7, column: 13)
  let target = PackageTarget(
    name: "Sample", path: ".", sources: ["Sample.swift"], type: "executable")
  let package = LoadedPackage(root: URL(fileURLWithPath: "/tmp"), targets: [target])

  func syntax(
    _ name: String,
    _ kind: DeclarationKind,
    _ location: DLocation,
    parent: DLocation? = nil,
    attributes: Set<String> = [],
    access: AccessLevel = .internal
  ) -> SyntaxDeclaration {
    SyntaxDeclaration(
      name: name, kind: kind, access: access, location: location, parent: parent,
      attributes: attributes, modifiers: [], keep: false, eligible: true,
      module: "Sample", isTest: false, isExecutable: true)
  }
  func occurrence(
    _ usr: String, _ name: String, _ kind: IndexSymbolKind, _ location: DLocation,
    roles: SymbolRole = .definition, relations: [SymbolRelation] = []
  ) -> SymbolOccurrence {
    SymbolOccurrence(
      symbol: Symbol(usr: usr, name: name, kind: kind, language: .swift),
      location: SymbolLocation(
        path: path, timestamp: .now, moduleName: "Sample", line: location.line,
        utf8Column: location.column),
      roles: roles, symbolProvider: .swift, relations: relations
    )
  }

  let declarations = [
    syntax("App", .type, typeLocation, attributes: ["main"]),
    syntax("main", .function, mainLocation, parent: typeLocation),
    syntax("used", .function, usedLocation),
    syntax("dead", .function, deadLocation),
    syntax("publicDead", .function, publicLocation, access: .public),
  ]
  let mainSymbol = Symbol(usr: "main", name: "main()", kind: .staticMethod, language: .swift)
  let occurrences = [
    occurrence("App", "App", .struct, typeLocation),
    occurrence("main", "main()", .staticMethod, mainLocation),
    occurrence("used", "used()", .function, usedLocation),
    occurrence("dead", "dead()", .function, deadLocation),
    occurrence("publicDead", "publicDead()", .function, publicLocation),
    occurrence(
      "used", "used()", .function, DLocation(path: path, line: 3, column: 9),
      roles: [.reference, .call],
      relations: [SymbolRelation(symbol: mainSymbol, roles: [.containedBy, .calledBy])]),
  ]

  let findings = Scanner().analyze(
    package: package,
    syntax: declarations,
    index: IndexData(occurrencesByPath: [path: occurrences]),
    includePublic: false
  )
  #expect(findings.map(\.name) == ["dead"])
  let closedWorld = Scanner().analyze(
    package: package,
    syntax: declarations,
    index: IndexData(occurrencesByPath: [path: occurrences]),
    includePublic: true
  )
  #expect(closedWorld.map(\.name) == ["dead", "publicDead"])
}

@Test func scansSimplePackage() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(
    at: directory.appendingPathComponent("Sources/Sample"), withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  try """
  // swift-tools-version: 6.0
  import PackageDescription
  let package = Package(name: "Sample", targets: [.target(name: "Sample")])
  """.write(
    to: directory.appendingPathComponent("Package.swift"), atomically: true, encoding: .utf8)
  try "func unused() {}\n".write(
    to: directory.appendingPathComponent("Sources/Sample/Sample.swift"), atomically: true,
    encoding: .utf8)

  let options = try ScanOptions.parse([directory.path])
  #expect(try Scanner().scan(options: options).map(\.name) == ["unused"])
}

@Test func rendersDeterministicJSON() throws {
  let finding = Finding(
    path: "Sources/A.swift", line: 2, column: 3, kind: .function, name: "old", access: .internal,
    module: "App")
  let output = try Reporter().render([finding], json: true)
  #expect(output.contains("\"name\" : \"old\""))
}
