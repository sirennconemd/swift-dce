import Foundation

struct ScanOptions: Equatable {
    var path = "."
    var json = false
    var strict = false
    var includePublic = false

    static let usage = """
        Usage: swift-dce scan [path] [--json] [--strict] [--include-public]

          --json            Emit findings as JSON
          --strict          Exit 1 when findings exist
          --include-public  Treat public API as closed-world
        """

    static func parse(_ arguments: [String]) throws -> ScanOptions {
        guard arguments.first == "scan" else { throw ScanError.usage }
        var options = ScanOptions()
        for argument in arguments.dropFirst() {
            switch argument {
            case "--json": options.json = true
            case "--strict": options.strict = true
            case "--include-public": options.includePublic = true
            case "--help", "-h": throw ScanError.usage
            default:
                if argument.hasPrefix("-") || options.path != "." { throw ScanError.invalidArgument(argument) }
                options.path = argument
            }
        }
        return options
    }
}

enum ScanError: Error, CustomStringConvertible {
    case usage
    case invalidArgument(String)
    case message(String)

    var description: String {
        switch self {
        case .usage: ScanOptions.usage
        case .invalidArgument(let argument): "unknown or duplicate argument: \(argument)\n\n\(ScanOptions.usage)"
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
    case type, protocolType = "protocol", function, property, enumCase = "enum-case", initializer
}

enum AccessLevel: String, Codable { case `private`, `fileprivate`, `internal`, package, `public`, open }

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
