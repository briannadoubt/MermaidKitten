//
//  MermaidGeneratorCore.swift
//  MermaidGeneratorCore
//
//  Created by Brianna Zamora on 5/18/23.
//

import Foundation
import SwiftSyntax
import SwiftParser

// MARK: - Public API

/// Parses Swift source code and generates a Mermaid class diagram
public func generateDiagram(from source: String, title: String = "Class Diagram") -> String {
    let collector = TypeCollector()
    let syntax = Parser.parse(source: source)
    collector.walk(syntax)
    return collector.buildDiagram(title: title)
}

/// Parses Swift source files and generates a Mermaid class diagram
public func generateDiagram(from files: [URL], title: String = "Class Diagram") throws -> String {
    let collector = TypeCollector()

    for fileURL in files.sorted(by: { $0.path < $1.path }) {
        let source = try String(contentsOf: fileURL, encoding: .utf8)
        let syntax = Parser.parse(source: source)
        collector.walk(syntax)
    }

    return collector.buildDiagram(title: title)
}

// MARK: - Type Collector

public final class TypeCollector: SyntaxVisitor, @unchecked Sendable {
    public private(set) var types: [TypeDeclaration] = []
    public private(set) var extensions: [ExtensionDeclaration] = []

    public init() {
        super.init(viewMode: .sourceAccurate)
    }

    public override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        let typeDecl = TypeDeclaration(
            kind: .class,
            name: node.name.text,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock),
            genericParameters: extractGenericParameters(from: node.genericParameterClause)
        )
        types.append(typeDecl)
        return .visitChildren
    }

    public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        let typeDecl = TypeDeclaration(
            kind: .struct,
            name: node.name.text,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock),
            genericParameters: extractGenericParameters(from: node.genericParameterClause)
        )
        types.append(typeDecl)
        return .visitChildren
    }

    public override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        let typeDecl = TypeDeclaration(
            kind: .enum,
            name: node.name.text,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock),
            genericParameters: extractGenericParameters(from: node.genericParameterClause),
            documentation: extractDocumentation(from: node.leadingTrivia)
        )
        types.append(typeDecl)
        return .visitChildren
    }

    public override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        let typeDecl = TypeDeclaration(
            kind: .protocol,
            name: node.name.text,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock),
            genericParameters: []
        )
        types.append(typeDecl)
        return .visitChildren
    }

    public override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        let typeDecl = TypeDeclaration(
            kind: .actor,
            name: node.name.text,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock),
            genericParameters: extractGenericParameters(from: node.genericParameterClause)
        )
        types.append(typeDecl)
        return .visitChildren
    }

    public override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let extDecl = ExtensionDeclaration(
            extendedType: node.extendedType.trimmedDescription,
            inheritedTypes: extractInheritedTypes(from: node.inheritanceClause),
            members: extractMembers(from: node.memberBlock)
        )
        extensions.append(extDecl)
        return .visitChildren
    }

    // MARK: - Extraction Helpers

    private func extractDocumentation(from trivia: Trivia) -> String? {
        let lines = trivia.flatMap { piece -> [String] in
            switch piece {
            case .docLineComment(let text):
                return [String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)]
            case .docBlockComment(let text):
                return text.dropFirst(3).dropLast(2).split(
                    omittingEmptySubsequences: false,
                    whereSeparator: \.isNewline
                ).map { line in
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    return trimmed.hasPrefix("*")
                        ? trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                        : trimmed
                }
            default:
                return []
            }
        }
        let trimmed = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func extractInheritedTypes(from clause: InheritanceClauseSyntax?) -> [String] {
        guard let clause = clause else { return [] }
        return clause.inheritedTypes.map { $0.type.trimmedDescription }
    }

    private func extractGenericParameters(from clause: GenericParameterClauseSyntax?) -> [String] {
        guard let clause = clause else { return [] }
        return clause.parameters.map { $0.name.text }
    }

    private func extractMembers(from memberBlock: MemberBlockSyntax) -> [MemberDeclaration] {
        var members: [MemberDeclaration] = []

        for member in memberBlock.members {
            if let enumCase = member.decl.as(EnumCaseDeclSyntax.self) {
                for element in enumCase.elements {
                    let payload = element.parameterClause?.trimmedDescription ?? ""
                    members.append(MemberDeclaration(
                        kind: .enumCase,
                        name: element.name.text + payload,
                        type: nil,
                        accessLevel: .internal,
                        isStatic: false
                    ))
                }
            } else if let varDecl = member.decl.as(VariableDeclSyntax.self) {
                for binding in varDecl.bindings {
                    guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                    let typeName = binding.typeAnnotation?.type.trimmedDescription
                    let accessLevel = extractAccessLevel(from: varDecl.modifiers)
                    let isStatic = hasStaticModifier(varDecl.modifiers)

                    members.append(MemberDeclaration(
                        kind: .property,
                        name: identifier.identifier.text,
                        type: typeName,
                        accessLevel: accessLevel,
                        isStatic: isStatic
                    ))
                }
            } else if let funcDecl = member.decl.as(FunctionDeclSyntax.self) {
                let accessLevel = extractAccessLevel(from: funcDecl.modifiers)
                let isStatic = hasStaticModifier(funcDecl.modifiers)
                let returnType = funcDecl.signature.returnClause?.type.trimmedDescription
                let parameters = funcDecl.signature.parameterClause.parameters.map { param -> String in
                    let name = param.firstName.text
                    let type = param.type.trimmedDescription
                    return "\(name): \(type)"
                }

                members.append(MemberDeclaration(
                    kind: .method,
                    name: "\(funcDecl.name.text)(\(parameters.joined(separator: ", ")))",
                    type: returnType,
                    accessLevel: accessLevel,
                    isStatic: isStatic
                ))
            } else if let initDecl = member.decl.as(InitializerDeclSyntax.self) {
                let accessLevel = extractAccessLevel(from: initDecl.modifiers)
                let parameters = initDecl.signature.parameterClause.parameters.map { param -> String in
                    let name = param.firstName.text
                    let type = param.type.trimmedDescription
                    return "\(name): \(type)"
                }

                members.append(MemberDeclaration(
                    kind: .initializer,
                    name: "init(\(parameters.joined(separator: ", ")))",
                    type: nil,
                    accessLevel: accessLevel,
                    isStatic: false
                ))
            }
        }

        return members
    }

    private func extractAccessLevel(from modifiers: DeclModifierListSyntax) -> AccessLevel {
        for modifier in modifiers {
            switch modifier.name.text {
            case "public": return .public
            case "private": return .private
            case "fileprivate": return .fileprivate
            case "internal": return .internal
            case "open": return .open
            default: continue
            }
        }
        return .internal
    }

    private func hasStaticModifier(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { $0.name.text == "static" || $0.name.text == "class" }
    }

    // MARK: - Diagram Building

    public func buildDiagram(title: String) -> String {
        var lines: [String] = []
        lines.append("---")
        lines.append("title: \(title)")
        lines.append("---")
        lines.append("classDiagram")

        // Collect all known type names for relationship filtering
        let knownTypes = Set(types.map { $0.name })
        let knownProtocols = Set(types.filter { $0.kind == .protocol }.map { $0.name })

        // Add type declarations
        for type in types {
            lines.append(contentsOf: type.mermaidLines(knownTypes: knownTypes, knownProtocols: knownProtocols))
        }

        // Add extension relationships
        for ext in extensions {
            for inherited in ext.inheritedTypes {
                if knownTypes.contains(inherited) || isCommonProtocol(inherited) {
                    lines.append("    \(ext.extendedType) ..|> \(inherited) : conforms")
                }
            }
        }

        return lines.joined(separator: "\n")
    }

    private func isCommonProtocol(_ name: String) -> Bool {
        let common: Set<String> = [
            "Equatable", "Hashable", "Codable", "Decodable", "Encodable",
            "Comparable", "Identifiable", "Sendable", "CustomStringConvertible",
            "Error", "LocalizedError", "Collection", "Sequence"
        ]
        return common.contains(name)
    }
}

// MARK: - Data Models

public enum TypeKind: String, Sendable {
    case `class`
    case `struct`
    case `enum`
    case `protocol`
    case actor
}

public enum AccessLevel: String, Sendable {
    case `public`
    case `internal`
    case `private`
    case `fileprivate`
    case `open`

    public var mermaidSymbol: String {
        switch self {
        case .public, .open: "+"
        case .internal: "~"
        case .private, .fileprivate: "-"
        }
    }
}

public enum MemberKind: Sendable {
    case property
    case method
    case initializer
    case enumCase
}

public struct MemberDeclaration: Sendable {
    public let kind: MemberKind
    public let name: String
    public let type: String?
    public let accessLevel: AccessLevel
    public let isStatic: Bool

    public init(kind: MemberKind, name: String, type: String?, accessLevel: AccessLevel, isStatic: Bool) {
        self.kind = kind
        self.name = name
        self.type = type
        self.accessLevel = accessLevel
        self.isStatic = isStatic
    }

    public var mermaidLine: String {
        if case .enumCase = kind { return name }
        let staticSuffix = isStatic ? "$" : ""
        let typeStr = type.map { " \($0)" } ?? ""
        return "\(accessLevel.mermaidSymbol)\(name)\(typeStr)\(staticSuffix)"
    }
}

public struct TypeDeclaration: Sendable {
    public let kind: TypeKind
    public let name: String
    public let inheritedTypes: [String]
    public let members: [MemberDeclaration]
    public let genericParameters: [String]
    public let documentation: String?

    public init(
        kind: TypeKind,
        name: String,
        inheritedTypes: [String],
        members: [MemberDeclaration],
        genericParameters: [String],
        documentation: String? = nil
    ) {
        self.kind = kind
        self.name = name
        self.inheritedTypes = inheritedTypes
        self.members = members
        self.genericParameters = genericParameters
        self.documentation = documentation
    }

    public func mermaidLines(knownTypes: Set<String>) -> [String] {
        mermaidLines(knownTypes: knownTypes, knownProtocols: [])
    }

    func mermaidLines(knownTypes: Set<String>, knownProtocols: Set<String>) -> [String] {
        var lines: [String] = []

        // Class definition with stereotype
        let genericStr = genericParameters.isEmpty ? "" : "~\(genericParameters.joined(separator: ", "))~"
        lines.append("    class \(name)\(genericStr) {")

        // Add stereotype annotation
        switch kind {
        case .struct:
            lines.append("        <<struct>>")
        case .enum:
            lines.append("        <<enum>>")
        case .protocol:
            lines.append("        <<protocol>>")
        case .actor:
            lines.append("        <<actor>>")
        case .class:
            break
        }

        // Add members
        for member in members {
            lines.append("        \(member.mermaidLine)")
        }

        lines.append("    }")

        if let documentation {
            // Mermaid’s decimal entities keep literal source punctuation inside the note string.
            let escaped = documentation
                .replacingOccurrences(of: "#", with: "#35;")
                .replacingOccurrences(of: "&", with: "#38;")
                .replacingOccurrences(of: "\"", with: "#34;")
                .replacingOccurrences(of: "<", with: "#60;")
                .replacingOccurrences(of: ">", with: "#62;")
                .replacingOccurrences(of: "\n", with: "<br>")
            lines.append("    note for \(name) \"\(escaped)\"")
        }

        // Add inheritance/conformance relationships
        for inherited in inheritedTypes {
            let relationship: String
            if kind != .protocol && knownProtocols.contains(inherited) {
                relationship = "\(name) ..|> \(inherited)"
            } else if knownTypes.contains(inherited) {
                relationship = "\(name) --|> \(inherited)"
            } else {
                relationship = "\(name) ..|> \(inherited)"
            }
            lines.append("    \(relationship)")
        }

        return lines
    }
}

public struct ExtensionDeclaration: Sendable {
    public let extendedType: String
    public let inheritedTypes: [String]
    public let members: [MemberDeclaration]

    public init(extendedType: String, inheritedTypes: [String], members: [MemberDeclaration]) {
        self.extendedType = extendedType
        self.inheritedTypes = inheritedTypes
        self.members = members
    }
}

// MARK: - Mermaid Relationship Operators

// These operators provide a nice DSL for building relationships manually

// MARK: Inheritance
infix operator <|-- : AdditionPrecedence
public func <|-- (lhs: String, rhs: String) -> String {
    "\(lhs) <|-- \(rhs)"
}

infix operator --|> : AdditionPrecedence
public func --|> (lhs: String, rhs: String) -> String {
    "\(lhs) --|> \(rhs)"
}

// MARK: Composition
infix operator *-- : AdditionPrecedence
public func *-- (lhs: String, rhs: String) -> String {
    "\(lhs) *-- \(rhs)"
}

infix operator --* : AdditionPrecedence
public func --* (lhs: String, rhs: String) -> String {
    "\(lhs) --* \(rhs)"
}

// MARK: Aggregation
public func aggregates(_ lhs: String, _ rhs: String) -> String {
    "\(lhs) o-- \(rhs)"
}

public func aggregatedBy(_ lhs: String, _ rhs: String) -> String {
    "\(lhs) --o \(rhs)"
}

// MARK: Association
infix operator --> : AdditionPrecedence
public func --> (lhs: String, rhs: String) -> String {
    "\(lhs) --> \(rhs)"
}

infix operator <-- : AdditionPrecedence
public func <-- (lhs: String, rhs: String) -> String {
    "\(lhs) <-- \(rhs)"
}

// MARK: Dependency (dashed)
infix operator ..> : AdditionPrecedence
public func ..> (lhs: String, rhs: String) -> String {
    "\(lhs) ..> \(rhs)"
}

public func dependedOnBy(_ lhs: String, _ rhs: String) -> String {
    "\(lhs) <.. \(rhs)"
}

// MARK: Realization (dashed with arrow)
infix operator ..|> : AdditionPrecedence
public func ..|> (lhs: String, rhs: String) -> String {
    "\(lhs) ..|> \(rhs)"
}

public func realizedBy(_ lhs: String, _ rhs: String) -> String {
    "\(lhs) <|.. \(rhs)"
}

// MARK: Link (solid)
infix operator --- : AdditionPrecedence
public func --- (lhs: String, rhs: String) -> String {
    "\(lhs) -- \(rhs)"
}

// MARK: Link (dashed)
infix operator .. : AdditionPrecedence
public func .. (lhs: String, rhs: String) -> String {
    "\(lhs) .. \(rhs)"
}
