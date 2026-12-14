import Testing

#if canImport(AppMacrosMacros)
    @testable import AppMacrosMacros
#endif

@Suite("Diagnostic catalog")
struct DiagnosticCatalogSpec {
    @Test
    func `expansion specs run against the macro module`() {
        #if canImport(AppMacrosMacros)
            let names = AppMacrosPlugin().providingMacros.map { String(reflecting: $0) }
            #expect(names.count == 3)
            #expect(names.contains { $0.hasSuffix(".EquatableMacro") })
            #expect(names.contains { $0.hasSuffix(".AutoEquatableViewMacro") })
            #expect(names.contains { $0.hasSuffix(".SkipEquatableMacro") })
        #else
            Issue.record("AppMacrosMacros is not linked, so the expansion specs did not run")
        #endif
    }

    @Test
    func `each diagnostic has an input that produces it, and errors emit no equality`() throws {
        #if canImport(AppMacrosMacros)
            for diagnostic in EquatableDiagnostic.allCases {
                let fixture = try fixture(for: diagnostic)
                let result = try SpecHarness.expand(fixture.source, macro: fixture.macro)
                #expect((diagnostic.rawValue, result.messages.contains(diagnostic.message), result.producedDeclarations)
                    == (diagnostic.rawValue, true, fixture.emitsDeclarations))
            }
        #endif
    }

    @Test
    func `a conformance whose isolation disagrees with generated equality emits no equality`() throws {
        let source = """
        @Equatable
        struct Row: View, Equatable {
            let id: Int
            var body: some View { EmptyView() }
        }
        """
        let result = try SpecHarness.expand(source, macro: .equatable)
        #expect(result.messages == [
            "@Equatable requires `@MainActor Equatable` to match the generated equality; annotate this conformance explicitly",
        ])
        #expect(!result.producedDeclarations)
    }
}

#if canImport(AppMacrosMacros)
    private struct DiagnosticFixture {
        let macro: SpecMacro
        let emitsDeclarations: Bool
        let source: String
    }

    private func fixture(for diagnostic: EquatableDiagnostic) throws -> DiagnosticFixture {
        switch diagnostic {
        case .onlyStruct:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            class User {
                let id: Int
            }
            """)
        case .unsupportedPattern:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct Pair {
                let (first, second): (Int, Int)
            }
            """)
        case .conditionalStoredProperty:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct PlatformRow {
                #if os(iOS)
                let platformValue: Int
                #endif
            }
            """)
        case .compositeFunctionType:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct Callbacks {
                let callbacks: [() -> Void]
            }
            """)
        case .noComparedProperties:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: true, source: """
            @Equatable
            struct Actions {
                let action: () -> Void
            }
            """)
        case .equatableBodyViewForbiddenDynamicProperty:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct ToggleRow: @MainActor EquatableBodyView {
                @Binding var isOn: Bool
                var equatableBody: some View { EmptyView() }
            }
            """)
        case .equatableBodyViewDirectBody:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct Chip: @MainActor EquatableBodyView {
                let title: String
                var body: some View { EmptyView() }
            }
            """)
        case .viewLikeStructNeedsIsolation:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: true, source: """
            @Equatable
            struct Row {
                let title: String
                var body: some View { EmptyView() }
            }
            """)
        case .existingEquality:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable
            struct Row {
                let id: Int
                static func == (lhs: Row, rhs: Row) -> Bool { lhs.id == rhs.id }
            }
            """)
        case .unsupportedExpansion:
            return DiagnosticFixture(macro: .equatable, emitsDeclarations: false, source: """
            @Equatable(Side.left)
            struct Row {
                let id: Int
            }
            """)
        case .autoEquatableViewRequiresView:
            return DiagnosticFixture(macro: .autoEquatableView, emitsDeclarations: false, source: """
            @AutoEquatableView
            struct Title {
                let title: String
            }
            """)
        case .autoEquatableViewDirectBody:
            return DiagnosticFixture(macro: .autoEquatableView, emitsDeclarations: false, source: """
            @AutoEquatableView
            struct Title: View {
                let title: String
                var body: some View { EmptyView() }
            }
            """)
        case .autoEquatableViewMissingBody:
            return DiagnosticFixture(macro: .autoEquatableView, emitsDeclarations: false, source: """
            @AutoEquatableView
            struct Title: View {
                let title: String
            }
            """)
        }
    }
#endif
