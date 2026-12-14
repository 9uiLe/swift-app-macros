import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder

enum EqualityPlacement {
    case member
    case extensionConformance
}

enum EqualityIsolation: Equatable {
    case inherited
    case nonisolated
    case globalActor(String)

    var modifier: String {
        switch self {
        case .inherited: ""
        case .nonisolated: "nonisolated "
        case .globalActor(let name): "@\(name) "
        }
    }

    var conformanceModifier: String {
        switch self {
        case .inherited, .nonisolated: ""
        case .globalActor: modifier
        }
    }
}

struct ExpansionFacts {
    let declaration: StructDeclSyntax
    let placement: EqualityPlacement
    let isolation: EqualityIsolation
    let survey: MemberSurvey
    let hasEquatableConformance: Bool
    let diagnostics: [Diagnostic]

    var hasError: Bool {
        diagnostics.contains { $0.diagMessage.severity == .error }
    }
}

enum EquatableOutcome {
    case emit(EqualityProof)
    case refuse(Refusal)
}

enum ViewBoundaryOutcome {
    case gate(EqualityProof)
    case ordinary(OrdinaryBodyProof)
    case refuse(Refusal)
}

/// Permission to emit `==` and an `Equatable` conformance.
///
/// The initializer is fileprivate so a refused declaration cannot grow a
/// comparison by flipping a Boolean at the macro. `ExpansionDecision.decideEquatable`
/// and `ExpansionDecision.decideViewBoundary` are the only constructors.
struct EqualityProof {
    let declaration: StructDeclSyntax
    let placement: EqualityPlacement
    let isolation: EqualityIsolation
    let compared: [ComparedInput]
    let hasEquatableConformance: Bool
    let diagnostics: [Diagnostic]

    fileprivate init(facts: ExpansionFacts, diagnostics: [Diagnostic]) {
        declaration = facts.declaration
        placement = facts.placement
        isolation = facts.isolation
        compared = facts.survey.compared
        hasEquatableConformance = facts.hasEquatableConformance
        self.diagnostics = diagnostics
    }

    func equalityFunction(for typeName: String) -> DeclSyntax {
        let comparisons = compared.map { "lhs.\($0.identifier.trimmedDescription) == rhs.\($0.identifier.trimmedDescription)" }
        let comparison = comparisons.isEmpty ? "true" : comparisons.joined(separator: " && ")
        let whereClause = placement == .member ? EquatableSyntax.genericWhereClause(for: declaration, compared: compared) : ""
        let access = EquatableSyntax.accessModifier(for: declaration)
        let modifiers = if case .globalActor = isolation { isolation.modifier + access } else { access + isolation.modifier }
        return """
        \(raw: modifiers)static func == (lhs: \(raw: typeName), rhs: \(raw: typeName)) -> Bool\(raw: whereClause) {
            return \(raw: comparison)
        }
        """
    }

    func extensions(for type: some TypeSyntaxProtocol) throws -> [ExtensionDeclSyntax] {
        if placement == .member, hasEquatableConformance {
            return []
        }
        // Refining protocols need an explicit Equatable conformance for macro-generated witnesses.
        let inheritance = hasEquatableConformance ? "" : ": \(isolation.conformanceModifier)Equatable"
        let whereClause = EquatableSyntax.genericWhereClause(for: declaration, compared: compared)
        var result = try ExtensionDeclSyntax("extension \(type.trimmed)\(raw: inheritance)\(raw: whereClause) {}")
        if placement == .extensionConformance {
            result.memberBlock.members = [MemberBlockItemSyntax(decl: equalityFunction(for: type.trimmedDescription))]
        }
        return [result]
    }
}

/// Permission to forward `equatableBody` from an ordinary `body`.
/// This value has no equality witness: a closure, binding, or skipped child
/// must keep receiving parent updates.
struct OrdinaryBodyProof {
    let accessModifierText: String
    let diagnostics: [Diagnostic]

    fileprivate init(accessModifierText: String, diagnostics: [Diagnostic]) {
        self.accessModifierText = accessModifierText
        self.diagnostics = diagnostics
    }

    func bodyDeclaration() -> DeclSyntax {
        """
        \(raw: accessModifierText)var body: some View {
            equatableBody
        }
        """
    }
}

struct Refusal {
    let diagnostics: [Diagnostic]

    fileprivate init(_ diagnostics: [Diagnostic]) {
        self.diagnostics = diagnostics
    }
}

enum ExpansionDecision {
    static func facts(attribute: AttributeSyntax, declaration: StructDeclSyntax) -> ExpansionFacts {
        let conformances = EquatableConformances(declaration)
        let requestedMode = RequestedEqualityMode(attribute)
        let mode = requestedMode ?? .automatic
        let isolation = resolveIsolation(mode: mode, declaration: declaration, conformances: conformances)
        let placement: EqualityPlacement = mode == .extensionConformance || (mode == .automatic && isolation == .inherited)
            ? .extensionConformance : .member
        let survey = MemberSurvey(declaration: declaration, isBodyView: conformances.contains("EquatableBodyView"))
        var diagnostics = survey.diagnostics
        if EquatableSyntax.lastTypeName(attribute.attributeName) == "AutoEquatableView", survey.hasViewBody {
            diagnostics.append(Diagnostic(node: Syntax(declaration.structKeyword), message: EquatableDiagnostic.autoEquatableViewDirectBody))
        }
        if EquatableSyntax.lastTypeName(attribute.attributeName) == "AutoEquatableView", !survey.hasEquatableBody, !survey.hasViewBody {
            diagnostics.append(Diagnostic(node: Syntax(declaration.structKeyword), message: EquatableDiagnostic.autoEquatableViewMissingBody))
        }
        if requestedMode == nil {
            diagnostics.append(Diagnostic(node: Syntax(attribute), message: EquatableDiagnostic.unsupportedExpansion))
        }
        for conformance in conformances.entries where ["Equatable", "EquatableBodyView", "Hashable", "Comparable"].contains(conformance.name) {
            let required: String? = switch isolation {
            case let .globalActor(actor): "@\(actor)"
            case .nonisolated: conformance.isolation == nil || conformance.isolation == "nonisolated" ? nil : "nonisolated"
            case .inherited: nil
            }
            if let required, conformance.isolation != required {
                diagnostics.append(EquatableIsolationDiagnostic(protocolName: conformance.name, isolation: required).diagnostic(for: conformance.type))
            }
        }
        if isolation == .inherited, !conformances.contains("View"), survey.hasViewBody {
            diagnostics.append(Diagnostic(node: Syntax(declaration.structKeyword), message: EquatableDiagnostic.viewLikeStructNeedsIsolation))
        }
        if let equality = declaration.memberBlock.members.compactMap({ $0.decl.as(FunctionDeclSyntax.self) }).first(where: {
            $0.name.text == "==" && $0.signature.parameterClause.parameters.count == 2
                && $0.signature.parameterClause.parameters.allSatisfy {
                    ["Self", declaration.name.text].contains(EquatableSyntax.lastTypeName($0.type))
                }
        }) {
            diagnostics.append(Diagnostic(node: Syntax(equality), message: EquatableDiagnostic.existingEquality))
        }
        return ExpansionFacts(
            declaration: declaration,
            placement: placement,
            isolation: isolation,
            survey: survey,
            hasEquatableConformance: conformances.contains("Equatable"),
            diagnostics: diagnostics,
        )
    }

    static func decideEquatable(_ facts: ExpansionFacts) -> EquatableOutcome {
        if facts.hasError {
            return .refuse(Refusal(facts.diagnostics))
        }
        return .emit(EqualityProof(facts: facts, diagnostics: facts.diagnostics))
    }

    static func decideViewBoundary(_ facts: ExpansionFacts) -> ViewBoundaryOutcome {
        let diagnostics = facts.survey.hasUnsafeParentInput
            ? facts.diagnostics.filter { diagnostic in
                guard let code = diagnostic.diagMessage as? EquatableDiagnostic else { return true }
                return code != .noComparedProperties
            }
            : facts.diagnostics
        if diagnostics.contains(where: { $0.diagMessage.severity == .error }) {
            return .refuse(Refusal(diagnostics))
        }
        if facts.survey.hasUnsafeParentInput {
            return .ordinary(OrdinaryBodyProof(
                accessModifierText: EquatableSyntax.accessModifier(for: facts.declaration),
                diagnostics: diagnostics,
            ))
        }
        return .gate(EqualityProof(facts: facts, diagnostics: diagnostics))
    }

    private static func resolveIsolation(
        mode: RequestedEqualityMode, declaration: StructDeclSyntax, conformances: EquatableConformances,
    ) -> EqualityIsolation {
        if mode == .nonisolated { return .nonisolated }
        if mode == .mainActor { return .globalActor("MainActor") }
        if let explicit = conformances.entries.first(where: {
            ["Equatable", "EquatableBodyView"].contains($0.name) && $0.isolation != nil
        })?.isolation {
            return explicit == "nonisolated" ? .nonisolated : .globalActor(String(explicit.dropFirst()))
        }
        if declaration.modifiers.contains(where: { $0.name.tokenKind == .keyword(.nonisolated) }) {
            return .nonisolated
        }
        for case let .attribute(attribute) in declaration.attributes {
            let name = EquatableSyntax.lastTypeName(attribute.attributeName)
            // SwiftSyntax cannot resolve global actors; custom type attributes require the *Actor naming convention.
            if name == "MainActor" || (name.count > 5 && name.hasSuffix("Actor")) {
                return .globalActor(attribute.attributeName.trimmedDescription)
            }
        }
        if conformances.contains("View") || conformances.contains("EquatableBodyView") {
            return .globalActor("MainActor")
        }
        return .inherited
    }

}

private enum RequestedEqualityMode: String {
    case automatic
    case extensionConformance = "extension"
    case mainActor
    case nonisolated

    init?(_ attribute: AttributeSyntax) {
        guard let arguments = attribute.arguments else {
            self = .automatic
            return
        }
        guard let arguments = arguments.as(LabeledExprListSyntax.self), arguments.count <= 1 else { return nil }
        guard let expression = arguments.first?.expression, !expression.is(NilLiteralExprSyntax.self) else {
            self = .automatic
            return
        }
        guard let member = expression.as(MemberAccessExprSyntax.self),
              let mode = Self(rawValue: member.declName.baseName.text), mode != .automatic
        else { return nil }
        self = mode
    }
}

struct EquatableConformances {
    struct Entry {
        let name: String
        let isolation: String?
        let type: TypeSyntax
    }

    let entries: [Entry]

    init(_ declaration: StructDeclSyntax) {
        entries = declaration.inheritanceClause?.inheritedTypes.flatMap { Self.entries(in: $0.type) } ?? []
    }

    func contains(_ name: String) -> Bool {
        entries.contains { $0.name == name }
    }

    private static func entries(in type: TypeSyntax, isolation: String? = nil, annotationTarget: TypeSyntax? = nil) -> [Entry] {
        if let attributed = type.as(AttributedTypeSyntax.self) {
            let actor = attributed.attributes.compactMap { $0.as(AttributeSyntax.self) }
                .first(where: { EquatableSyntax.lastTypeName($0.attributeName) != "preconcurrency" })?.attributeName.trimmedDescription
            let isNonisolated = attributed.specifiers.contains { $0.trimmedDescription == "nonisolated" }
            return entries(in: attributed.baseType, isolation: actor.map { "@\($0)" } ?? (isNonisolated ? "nonisolated" : isolation), annotationTarget: type)
        }
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.flatMap { entries(in: $0.type, isolation: isolation, annotationTarget: annotationTarget) }
        }
        return [Entry(name: EquatableSyntax.lastTypeName(type), isolation: isolation, type: annotationTarget ?? type)]
    }
}
