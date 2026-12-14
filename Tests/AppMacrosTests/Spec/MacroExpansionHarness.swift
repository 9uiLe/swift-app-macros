import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros

#if canImport(AppMacrosMacros)
    @testable import AppMacrosMacros
#endif

enum SpecMacro {
    case equatable
    case autoEquatableView

    var attributeName: String {
        switch self {
        case .equatable: "Equatable"
        case .autoEquatableView: "AutoEquatableView"
        }
    }
}

struct SpecExpansion {
    var members: [DeclSyntax]
    var extensions: [ExtensionDeclSyntax]
    var diagnostics: [Diagnostic]

    var messages: [String] {
        diagnostics.map { $0.diagMessage.message }
    }

    var text: String {
        (members.map(\.description) + extensions.map(\.description)).joined(separator: "\n")
    }

    var producedDeclarations: Bool {
        !members.isEmpty || !extensions.isEmpty
    }
}

enum SpecHarnessError: Error, CustomStringConvertible {
    case macroModuleUnavailable
    case noDeclaration
    case noAttribute(String)

    var description: String {
        switch self {
        case .macroModuleUnavailable: "AppMacrosMacros is not linked"
        case .noDeclaration: "fixture has no type declaration"
        case .noAttribute(let name): "fixture has no @\(name) attribute"
        }
    }
}

enum SpecHarness {
    static func expand(_ source: String, macro: SpecMacro) throws -> SpecExpansion {
        #if canImport(AppMacrosMacros)
            let file = Parser.parse(source: source)
            for statement in file.statements {
                if let decl = statement.item.as(StructDeclSyntax.self) {
                    return try expandGroup(decl, name: decl.name.text, macro: macro)
                }
                if let decl = statement.item.as(ClassDeclSyntax.self) {
                    return try expandGroup(decl, name: decl.name.text, macro: macro)
                }
                if let decl = statement.item.as(EnumDeclSyntax.self) {
                    return try expandGroup(decl, name: decl.name.text, macro: macro)
                }
                if let decl = statement.item.as(ActorDeclSyntax.self) {
                    return try expandGroup(decl, name: decl.name.text, macro: macro)
                }
            }
            throw SpecHarnessError.noDeclaration
        #else
            throw SpecHarnessError.macroModuleUnavailable
        #endif
    }

    #if canImport(AppMacrosMacros)
        private static func expandGroup(
            _ group: some DeclGroupSyntax,
            name: String,
            macro: SpecMacro,
        ) throws -> SpecExpansion {
            guard let attribute = group.attributes.compactMap({ $0.as(AttributeSyntax.self) }).first(where: {
                $0.attributeName.trimmedDescription == macro.attributeName
            }) else {
                throw SpecHarnessError.noAttribute(macro.attributeName)
            }
            let context = BasicMacroExpansionContext()
            let type = IdentifierTypeSyntax(name: .identifier(name))
            switch macro {
            case .equatable:
                let members = try EquatableMacro.expansion(
                    of: attribute, providingMembersOf: group, conformingTo: [], in: context,
                )
                let extensions = try EquatableMacro.expansion(
                    of: attribute, attachedTo: group, providingExtensionsOf: type, conformingTo: [], in: context,
                )
                return SpecExpansion(members: members, extensions: extensions, diagnostics: context.diagnostics)
            case .autoEquatableView:
                let members = try AutoEquatableViewMacro.expansion(
                    of: attribute, providingMembersOf: group, conformingTo: [], in: context,
                )
                let extensions = try AutoEquatableViewMacro.expansion(
                    of: attribute, attachedTo: group, providingExtensionsOf: type, conformingTo: [], in: context,
                )
                return SpecExpansion(members: members, extensions: extensions, diagnostics: context.diagnostics)
            }
        }
    #endif

    static func comparedNames(in generated: String) -> [String]? {
        guard let returnRange = generated.range(of: "return ") else {
            return generated.isEmpty ? [] : nil
        }
        let remainder = generated[returnRange.upperBound...]
        let line = remainder.prefix { $0 != "\n" }
        let text = line.trimmingCharacters(in: .whitespaces)
        if text == "true" {
            return []
        }
        var names: [String] = []
        for part in text.split(separator: "&&") {
            let pieces = part.split(separator: " ").map(String.init)
            guard pieces.count == 3, pieces[1] == "==",
                  pieces[0].hasPrefix("lhs."), pieces[2].hasPrefix("rhs."),
                  pieces[0].dropFirst(4) == pieces[2].dropFirst(4)
            else { return nil }
            names.append(String(pieces[0].dropFirst(4)))
        }
        return names
    }

}
