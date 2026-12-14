import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

struct ComparedInput {
    let identifier: TokenSyntax
    let typeAnnotation: TypeSyntax?
}

/// One stored input after classification.
///
/// `callerOmitted` counts toward the empty-comparison warning. A closure or a
/// `@SkipEquatable` value does not invalidate below `.equatable()`, so a
/// constant `true` comparison would keep a gated view on screen.
/// SwiftUI-managed wrappers stay out of that warning. `@State` and the other
/// non-replaceable wrappers invalidate underneath the gate, and comparing their
/// wrapper storage would read the initializer snapshot rather than the live value.
enum InputDisposition {
    case compared(ComparedInput)
    case callerOmitted
    /// `parentSwappable` is a `@Binding`, `@Bindable`, or `@ObservedObject`.
    /// Excluding one of those from a gate can keep the previous subscription
    /// after the parent replaces the source.
    case swiftUIManaged(parentSwappable: Bool)
}

struct MemberSurvey {
    private(set) var inputs: [InputDisposition] = []
    private(set) var diagnostics: [Diagnostic] = []
    private(set) var hasViewBody = false
    private(set) var hasEquatableBody = false

    var compared: [ComparedInput] {
        inputs.compactMap { disposition in
            if case .compared(let input) = disposition { input } else { nil }
        }
    }

    var hasCallerOmission: Bool {
        inputs.contains { if case .callerOmitted = $0 { true } else { false } }
    }

    var hasUnsafeParentInput: Bool {
        inputs.contains { disposition in
            switch disposition {
            case .callerOmitted: true
            case .swiftUIManaged(let parentSwappable): parentSwappable
            case .compared: false
            }
        }
    }

    init(declaration: StructDeclSyntax, isBodyView: Bool) {
        inspect(declaration.memberBlock.members, isConditional: false, isBodyView: isBodyView)
        if compared.isEmpty, hasCallerOmission, diagnostics.isEmpty {
            diagnose(declaration.structKeyword, .noComparedProperties)
        }
    }

    private mutating func inspect(_ members: MemberBlockItemListSyntax, isConditional: Bool, isBodyView: Bool) {
        for member in members {
            if let conditional = member.decl.as(IfConfigDeclSyntax.self) {
                for clause in conditional.clauses {
                    if let nested = clause.elements?.as(MemberBlockItemListSyntax.self) {
                        inspect(nested, isConditional: true, isBodyView: isBodyView)
                    }
                }
            } else if let variable = member.decl.as(VariableDeclSyntax.self), !EquatableSyntax.isStaticClassOrLazy(variable) {
                inspect(variable, isConditional: isConditional, isBodyView: isBodyView)
            }
        }
    }

    private mutating func inspect(_ variable: VariableDeclSyntax, isConditional: Bool, isBodyView: Bool) {
        let wrappers = variable.attributes.compactMap { $0.as(AttributeSyntax.self) }.map { EquatableSyntax.lastTypeName($0.attributeName) }
        let parentSwappable = !Self.parentOwnedWrappers.isDisjoint(with: wrappers)
        if isBodyView, parentSwappable {
            diagnose(variable, .equatableBodyViewForbiddenDynamicProperty)
        }
        for binding in variable.bindings {
            let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
            if name == "body" {
                hasViewBody = hasViewBody || EquatableSyntax.isViewBodyType(binding.typeAnnotation?.type)
                if isBodyView {
                    diagnoseBody(variable, binding: binding)
                }
            } else if name == "equatableBody" {
                hasEquatableBody = hasEquatableBody || EquatableSyntax.isViewBodyType(binding.typeAnnotation?.type)
            }
        }

        if EquatableSyntax.hasAttribute(named: "SkipEquatable", in: variable.attributes) {
            if variable.bindings.contains(where: EquatableSyntax.isStored) {
                inputs.append(.callerOmitted)
            }
            if parentSwappable {
                inputs.append(.swiftUIManaged(parentSwappable: true))
            }
            return
        }
        if !Self.dynamicPropertyWrappers.isDisjoint(with: wrappers) {
            inputs.append(.swiftUIManaged(parentSwappable: parentSwappable))
            return
        }

        var hasConditionalInput = false
        for binding in variable.bindings where EquatableSyntax.isStored(binding) {
            guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier else {
                diagnose(binding.pattern, .unsupportedPattern)
                continue
            }
            if identifier.text == "body", EquatableSyntax.isViewBodyType(binding.typeAnnotation?.type) {
                continue
            }
            if EquatableSyntax.isTopLevelFunctionType(binding.typeAnnotation?.type) || EquatableSyntax.hasTopLevelClosureLiteralInitializer(binding) {
                inputs.append(.callerOmitted)
                continue
            }
            if isConditional {
                hasConditionalInput = true
            } else if EquatableSyntax.containsFunctionType(binding.typeAnnotation?.type) {
                diagnose(binding, .compositeFunctionType)
            } else {
                inputs.append(.compared(ComparedInput(identifier: identifier, typeAnnotation: binding.typeAnnotation?.type)))
            }
        }
        if hasConditionalInput {
            diagnose(variable, .conditionalStoredProperty)
        }
    }

    private mutating func diagnose(_ node: some SyntaxProtocol, _ message: EquatableDiagnostic) {
        diagnostics.append(Diagnostic(node: Syntax(node), message: message))
    }

    private mutating func diagnoseBody(_ variable: VariableDeclSyntax, binding: PatternBindingSyntax) {
        guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { return }
        diagnostics.append(Diagnostic(
            node: Syntax(variable),
            message: EquatableDiagnostic.equatableBodyViewDirectBody,
            fixIts: [FixIt(
                message: MacroExpansionFixItMessage("rename `body` to `equatableBody`"),
                changes: [.replace(oldNode: Syntax(pattern), newNode: Syntax(pattern.with(\.identifier, .identifier("equatableBody"))))],
            )],
        ))
    }

    // Comparing these wrappers would sample SwiftUI-managed storage rather than a stable parent input.
    private static let dynamicPropertyWrappers: Set<String> = [
        "AccessibilityFocusState", "AppStorage", "Bindable", "Binding", "Environment",
        "EnvironmentObject", "FetchRequest", "FocusedBinding", "FocusedObject",
        "FocusedSceneObject", "FocusedSceneValue", "FocusedValue", "FocusState", "GestureState",
        "Namespace", "NSApplicationDelegateAdaptor", "ObservedObject", "Query", "ScaledMetric",
        "SceneStorage", "SectionedFetchRequest", "State", "StateObject",
        "UIApplicationDelegateAdaptor", "WKApplicationDelegateAdaptor",
    ]

    private static let parentOwnedWrappers: Set<String> = ["Bindable", "ObservedObject", "Binding"]
}
