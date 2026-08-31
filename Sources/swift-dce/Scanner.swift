import Foundation
import IndexStoreDB

struct Scanner {
    func scan(options: ScanOptions) throws -> [Finding] {
        let package = try PackageLoader().load(at: options.path)
        let store = try BuildIndexer().build(package)
        let syntax = try package.sourceFiles.flatMap { file, target in
            try DeclarationCollector().collect(file: file, target: target)
        }
        let index = try IndexReader().read(store: store, package: package)
        return analyze(package: package, syntax: syntax, index: index, includePublic: options.includePublic)
    }

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    func analyze(package: LoadedPackage, syntax: [SyntaxDeclaration], index: IndexData, includePublic: Bool) -> [Finding] {
        var declarations: [String: Declaration] = [:]
        var usrByLocation: [SourceLocation: String] = [:]

        for item in syntax {
            let definitions = (index.occurrencesByPath[item.location.path] ?? []).filter {
                ($0.roles.contains(.definition) || $0.roles.contains(.declaration))
                    && compatible($0.symbol.kind, item.kind)
                    && normalized($0.symbol.name) == item.name
            }
            let exact = definitions.filter {
                $0.location.line == item.location.line && $0.location.utf8Column == item.location.column
            }
            let sameLine = definitions.filter { $0.location.line == item.location.line }
            guard let occurrence = unique(exact) ?? unique(sameLine) else { continue }
            usrByLocation[item.location] = occurrence.symbol.usr
            declarations[occurrence.symbol.usr] = Declaration(usr: occurrence.symbol.usr, syntax: item, parentUSR: nil)
        }

        for (usr, declaration) in declarations {
            guard let parent = declaration.syntax.parent.flatMap({ usrByLocation[$0] }) else { continue }
            declarations[usr] = Declaration(usr: usr, syntax: declaration.syntax, parentUSR: parent)
        }

        var edges: [String: Set<String>] = [:]
        var roots: Set<String> = []
        for (usr, declaration) in declarations {
            let item = declaration.syntax
            if item.isTest
                || item.keep
                || (!includePublic && (item.access == .public || item.access == .open))
                || item.access == .package
                || !item.attributes.isEmpty
                || item.modifiers.contains("dynamic")
                || item.modifiers.contains("override")
                || item.modifiers.contains("required")
                || item.name.lowercased().contains("preview")
                || URL(fileURLWithPath: item.location.path).lastPathComponent.lowercased().contains("preview") {
                roots.insert(usr)
            }
            if let parent = declaration.parentUSR {
                edges[usr, default: []].insert(parent)
                if (declarations[parent]?.syntax.attributes.contains("main") == true && item.name == "main")
                    || declarations[parent]?.syntax.attributes.contains("objcMembers") == true {
                    roots.insert(usr)
                }
            }
        }

        for occurrences in index.occurrencesByPath.values {
            for occurrence in occurrences {
                guard occurrence.roles.contains(.reference)
                    || occurrence.roles.contains(.read)
                    || occurrence.roles.contains(.write)
                    || occurrence.roles.contains(.call) else { continue }
                let target = occurrence.symbol.usr
                if occurrence.roles.contains(.dynamic) { roots.insert(target) }
                let contexts = occurrence.relations
                    .filter { $0.roles.contains(.containedBy) || $0.roles.contains(.calledBy) }
                    .map(\.symbol.usr)
                    .filter { declarations[$0] != nil }
                if contexts.isEmpty {
                    roots.insert(target) // Top-level, generated, or otherwise uncertain use.
                } else {
                    for context in contexts { edges[context, default: []].insert(target) }
                }
            }
        }

        var reachable = roots
        var work = Array(roots)
        while let usr = work.popLast() {
            for next in edges[usr] ?? [] where reachable.insert(next).inserted { work.append(next) }
        }

        return declarations.values.compactMap { declaration -> Finding? in
            let item = declaration.syntax
            guard !item.isTest, item.eligible, !reachable.contains(declaration.usr) else { return nil }
            if (item.access == .public || item.access == .open) && !includePublic { return nil }
            if item.access == .package { return nil }
            if let parent = declaration.parentUSR, declarations[parent] != nil, !reachable.contains(parent) { return nil }
            return Finding(
                path: relative(item.location.path, to: package.root.path),
                line: item.location.line,
                column: item.location.column,
                kind: item.kind,
                name: item.name,
                access: item.access,
                module: item.module
            )
        }.sorted {
            ($0.path, $0.line, $0.column, $0.kind.rawValue, $0.name)
                < ($1.path, $1.line, $1.column, $1.kind.rawValue, $1.name)
        }
    }

    private func unique(_ values: [SymbolOccurrence]) -> SymbolOccurrence? {
        let byUSR = Dictionary(grouping: values, by: { $0.symbol.usr })
        return byUSR.count == 1 ? byUSR.values.first?.first : nil
    }

    private func normalized(_ name: String) -> String {
        name.hasPrefix("init(") ? "init" : String(name.prefix { $0 != "(" })
    }

    private func compatible(_ kind: IndexSymbolKind, _ declaration: DeclarationKind) -> Bool {
        switch declaration {
        case .type: [.struct, .class, .enum].contains(kind)
        case .protocolType: kind == .protocol
        case .function: [.function, .instanceMethod, .classMethod, .staticMethod].contains(kind)
        case .property: [.variable, .field, .instanceProperty, .classProperty, .staticProperty].contains(kind)
        case .enumCase: kind == .enumConstant
        case .initializer: kind == .constructor
        }
    }

    private func relative(_ path: String, to root: String) -> String {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }
}

struct Reporter {
    func render(_ findings: [Finding], json: Bool) throws -> String {
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return String(decoding: try encoder.encode(findings), as: UTF8.self)
        }
        return findings.map {
            "\($0.path):\($0.line):\($0.column)  unused \($0.kind.rawValue) \($0.name)"
        }.joined(separator: "\n")
    }
}
