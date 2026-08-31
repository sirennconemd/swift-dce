import Foundation
import SwiftParser
import SwiftSyntax

struct DeclarationCollector {
    func collect(file: URL, target: PackageTarget) throws -> [SyntaxDeclaration] {
        let source = try String(contentsOf: file, encoding: .utf8)
        let tree = Parser.parse(source: source)
        let visitor = CollectorVisitor(source: source, tree: tree, path: file.path, target: target)
        visitor.walk(tree)
        return visitor.declarations
    }
}

private final class CollectorVisitor: SyntaxVisitor {
    private let converter: SourceLocationConverter
    private let path: String
    private let target: PackageTarget
    private let lines: [Substring]
    private var parents: [SourceLocation] = []
    private var protocolDepth = 0
    private var extensionDepth = 0
    private var conformanceDepth = 0
    private var executableDepth = 0
    var declarations: [SyntaxDeclaration] = []

    init(source: String, tree: SourceFileSyntax, path: String, target: PackageTarget) {
        converter = SourceLocationConverter(fileName: path, tree: tree)
        self.path = path
        self.target = target
        lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node.name, node.attributes, node.modifiers, kind: .type, hasInheritance: node.inheritanceClause != nil)
    }
    override func visitPost(_ node: StructDeclSyntax) { leaveType(hasInheritance: node.inheritanceClause != nil) }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node.name, node.attributes, node.modifiers, kind: .type, hasInheritance: node.inheritanceClause != nil)
    }
    override func visitPost(_ node: ClassDeclSyntax) { leaveType(hasInheritance: node.inheritanceClause != nil) }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node.name, node.attributes, node.modifiers, kind: .type, hasInheritance: node.inheritanceClause != nil)
    }
    override func visitPost(_ node: EnumDeclSyntax) { leaveType(hasInheritance: node.inheritanceClause != nil) }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node.name, node.attributes, node.modifiers, kind: .type, hasInheritance: node.inheritanceClause != nil)
    }
    override func visitPost(_ node: ActorDeclSyntax) { leaveType(hasInheritance: node.inheritanceClause != nil) }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        let result = enterType(node.name, node.attributes, node.modifiers, kind: .protocolType, hasInheritance: false)
        protocolDepth += 1
        return result
    }
    override func visitPost(_ node: ProtocolDeclSyntax) {
        protocolDepth -= 1
        parents.removeLast()
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        extensionDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: ExtensionDeclSyntax) { extensionDepth -= 1 }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if executableDepth == 0 {
            add(name: node.name.text, token: node.name, kind: .function, attributes: node.attributes, modifiers: node.modifiers)
        }
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: FunctionDeclSyntax) { executableDepth -= 1 }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        if executableDepth == 0 {
            add(name: "init", token: node.initKeyword, kind: .initializer, attributes: node.attributes, modifiers: node.modifiers)
        }
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: InitializerDeclSyntax) { executableDepth -= 1 }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: ClosureExprSyntax) { executableDepth -= 1 }
    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: AccessorDeclSyntax) { executableDepth -= 1 }
    override func visit(_ node: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: DeinitializerDeclSyntax) { executableDepth -= 1 }
    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        executableDepth += 1
        return .visitChildren
    }
    override func visitPost(_ node: SubscriptDeclSyntax) { executableDepth -= 1 }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        if executableDepth == 0 {
            for binding in node.bindings {
                guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                add(name: identifier.identifier.text, token: identifier.identifier, kind: .property, attributes: node.attributes, modifiers: node.modifiers)
            }
        }
        return .visitChildren
    }

    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
        for element in node.elements {
            add(name: element.name.text, token: element.name, kind: .enumCase, attributes: node.attributes, modifiers: node.modifiers)
        }
        return .visitChildren
    }

    private func enterType(
        _ token: TokenSyntax,
        _ attributes: AttributeListSyntax,
        _ modifiers: DeclModifierListSyntax,
        kind: DeclarationKind,
        hasInheritance: Bool
    ) -> SyntaxVisitorContinueKind {
        let location = location(of: token)
        add(name: token.text, token: token, kind: kind, attributes: attributes, modifiers: modifiers)
        parents.append(location)
        if hasInheritance { conformanceDepth += 1 }
        return .visitChildren
    }

    private func leaveType(hasInheritance: Bool) {
        if hasInheritance { conformanceDepth -= 1 }
        parents.removeLast()
    }

    private func add(
        name: String,
        token: TokenSyntax,
        kind: DeclarationKind,
        attributes: AttributeListSyntax,
        modifiers: DeclModifierListSyntax
    ) {
        let location = location(of: token)
        let modifierNames = Set(modifiers.map { $0.name.text })
        let attributeText = attributes.description
        let knownAttributes = ["main", "objc", "objcMembers", "IBAction", "IBOutlet", "NSManaged"]
        var attributeNames = Set(knownAttributes.filter { attributeText.contains("@\($0)") })
        if !attributeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { attributeNames.insert("attribute") }
        declarations.append(SyntaxDeclaration(
            name: name,
            kind: kind,
            access: access(from: modifierNames),
            location: location,
            parent: parents.last,
            attributes: attributeNames,
            modifiers: modifierNames,
            keep: hasKeepDirective(at: location.line),
            eligible: protocolDepth == 0 && extensionDepth == 0 && conformanceDepth == 0,
            module: target.name,
            isTest: target.isTest,
            isExecutable: target.isExecutable
        ))
    }

    private func location(of token: TokenSyntax) -> SourceLocation {
        let point = converter.location(for: token.positionAfterSkippingLeadingTrivia)
        return SourceLocation(path: path, line: point.line, column: point.column)
    }

    private func access(from modifiers: Set<String>) -> AccessLevel {
        for value in [AccessLevel.open, .public, .package, .fileprivate, .private] where modifiers.contains(value.rawValue) {
            return value
        }
        return .internal
    }

    private func hasKeepDirective(at line: Int) -> Bool {
        let current = max(0, line - 1)
        return [current, current - 1].contains { $0 >= 0 && $0 < lines.count && lines[$0].contains("swift-dce: keep") }
    }
}
