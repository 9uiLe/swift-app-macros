import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct AutoEquatableViewMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in _: some MacroExpansionContext,
    ) throws -> [DeclSyntax] {
        guard let declaration = declaration.as(StructDeclSyntax.self),
              EquatableConformances(declaration).contains("View")
        else { return [] }
        switch ExpansionDecision.decideViewBoundary(ExpansionDecision.facts(attribute: node, declaration: declaration)) {
        case .gate(let proof):
            return [proof.equalityFunction(for: declaration.name.trimmedDescription)]
        case .ordinary(let proof):
            return [proof.bodyDeclaration()]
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
        guard let declaration = declaration.as(StructDeclSyntax.self),
              EquatableConformances(declaration).contains("View")
        else {
            context.diagnose(Diagnostic(node: Syntax(declaration), message: EquatableDiagnostic.autoEquatableViewRequiresView))
            return []
        }
        switch ExpansionDecision.decideViewBoundary(ExpansionDecision.facts(attribute: node, declaration: declaration)) {
        case .gate(let proof):
            proof.diagnostics.forEach(context.diagnose)
            let bodyConformance = try ExtensionDeclSyntax("extension \(type.trimmed): @MainActor EquatableBodyView {}")
            return [bodyConformance] + (try proof.extensions(for: type))
        case .ordinary(let proof):
            proof.diagnostics.forEach(context.diagnose)
            return []
        case .refuse(let refusal):
            refusal.diagnostics.forEach(context.diagnose)
            return []
        }
    }
}
