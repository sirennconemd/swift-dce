import ArgumentParser
import Foundation

struct ScanOptions: ParsableArguments {
  @Argument(help: "Path to the Swift package.") var path = "."
  @Flag(help: "Emit findings as JSON.") var json = false
  @Flag(help: "Exit 1 when findings exist.") var strict = false
  @Flag(help: "Treat public API as closed-world.") var includePublic = false
}

enum ScanError: Error, CustomStringConvertible {
  case message(String)

  var description: String {
    switch self {
    case .message(let message): message
    }
  }
}

struct PackageTarget: Decodable {
  let name: String
  let path: String
  let sources: [String]
  let type: String

  var isTest: Bool { type == "test" }
  var isExecutable: Bool { type == "executable" }

  init(name: String, path: String, sources: [String], type: String) {
    self.name = name
    self.path = path
    self.sources = sources
    self.type = type
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    name = try values.decode(String.self, forKey: .name)
    path = try values.decodeIfPresent(String.self, forKey: .path) ?? "."
    sources = try values.decodeIfPresent([String].self, forKey: .sources) ?? []
    type = try values.decode(String.self, forKey: .type)
  }

  private enum CodingKeys: String, CodingKey { case name, path, sources, type }
}

struct PackageDescription: Decodable { let targets: [PackageTarget] }

enum DeclarationKind: String, Codable {
  case type
  case protocolType = "protocol"
  case function, property
  case enumCase = "enum-case"
  case initializer
}

enum AccessLevel: String, Codable {
  case `private`, `fileprivate`, `internal`, package, `public`, open
}

struct SourceLocation: Hashable, Codable {
  let path: String
  let line: Int
  let column: Int
}

struct SyntaxDeclaration {
  let name: String
  let kind: DeclarationKind
  let access: AccessLevel
  let location: SourceLocation
  let parent: SourceLocation?
  let attributes: Set<String>
  let modifiers: Set<String>
  let keep: Bool
  let eligible: Bool
  let module: String
  let isTest: Bool
  let isExecutable: Bool
}

struct Declaration {
  let usr: String
  let syntax: SyntaxDeclaration
  let parentUSR: String?
}

struct Finding: Codable, Equatable {
  let path: String
  let line: Int
  let column: Int
  let kind: DeclarationKind
  let name: String
  let access: AccessLevel
  let module: String
}
