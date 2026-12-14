import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct EquatableMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in _: some MacroExpansionContext,
    ) throws -> [DeclSyntax] {
        guard let declaration = declaration.as(StructDeclSyntax.self) else {
            return []
        }
        switch ExpansionDecision.decideEquatable(ExpansionDecision.facts(attribute: node, declaration: declaration)) {
        case .emit(let proof):
            guard proof.placement == .member else { return [] }
            return [proof.equalityFunction(for: declaration.name.trimmedDescription)]
        case .refuse:
            return []
        }
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext,
    ) throws -> [ExtensionDeclSyntax] {
        guard let declaration = declaration.as(StructDeclSyntax.self) else {
            context.diagnose(Diagnostic(node: Syntax(declaration), message: EquatableDiagnostic.onlyStruct))
            return []
        }
        // Both macro roles run independently; emitting diagnostics here avoids duplicates.
        switch ExpansionDecision.decideEquatable(ExpansionDecision.facts(attribute: node, declaration: declaration)) {
        case .emit(let proof):
            proof.diagnostics.forEach(context.diagnose)
            return try proof.extensions(for: type)
        case .refuse(let refusal):
            refusal.diagnostics.forEach(context.diagnose)
            return []
        }
    }
}

public struct SkipEquatableMacro: PeerMacro {
    public static func expansion(
        of _: AttributeSyntax,
        providingPeersOf _: some DeclSyntaxProtocol,
        in _: some MacroExpansionContext,
    ) throws -> [DeclSyntax] {
        []
    }
}
