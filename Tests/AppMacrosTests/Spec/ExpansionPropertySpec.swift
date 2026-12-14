import Testing

#if canImport(AppMacrosMacros)
    @testable import AppMacrosMacros
#endif

@Suite("Expansion properties")
struct ExpansionPropertySpec {
    @Test
    func `generated equality matches the compared projection and errors emit nothing`() throws {
        for fragment in ExpansionSamples.contractFragments(seed: 0xE918, randomCount: 48) {
            let source = fragment.source
            let result = try SpecHarness.expand(source, macro: fragment.macro)
            let again = try SpecHarness.expand(source, macro: fragment.macro)
            #expect((source, result.text, result.messages) == (source, again.text, again.messages))

            let expected = fragment.expectation
            switch expected {
            case .refused(let messages):
                #expect((source, result.producedDeclarations, result.messages) == (source, false, messages))
            case .ordinaryBody:
                #expect((source, result.messages, result.text.contains("static func =="), result.text.contains("var body"))
                    == (source, [], false, true))
                #expect(!result.text.contains("EquatableBodyView"))
            case .equality(let compared, let warning, let addsBodyView):
                let warningMessages = warning.map { [$0] } ?? []
                let names = SpecHarness.comparedNames(in: result.text)
                #expect((source, result.messages, names, result.text.contains("EquatableBodyView"), result.text.contains("var body"))
                    == (source, warningMessages, compared, addsBodyView, false))
                try ExpansionSamples.assertEquivalence(source: source, compared: compared, stored: fragment.storedNames)
            }
        }
    }

    @Test
    func `applying equality to a struct that already has == is refused`() throws {
        let source = """
        @Equatable
        struct Row {
            let id: Int
            static func == (lhs: Row, rhs: Row) -> Bool {
                return lhs.id == rhs.id
            }
        }
        """
        let result = try SpecHarness.expand(source, macro: .equatable)
        #expect(result.messages == [EquatableDiagnostic.existingEquality.message])
        #expect(!result.producedDeclarations)
    }
}

private enum ContractFragment {
    enum Field {
        case plain(String)
        case closure(String)
        case composite(String)
        case state(String)
        case binding(String)
        case skipped(String)
        case conditional(String)

        var name: String {
            switch self {
            case .plain(let name), .closure(let name), .composite(let name), .state(let name),
                 .binding(let name), .skipped(let name), .conditional(let name):
                name
            }
        }
    }

    enum Expectation: Equatable {
        case equality(compared: [String], warning: String?, addsBodyView: Bool)
        case ordinaryBody
        case refused([String])
    }

    case equatable([Field])
    case auto([Field])

    var macro: SpecMacro {
        switch self {
        case .equatable: .equatable
        case .auto: .autoEquatableView
        }
    }

    var fields: [Field] {
        switch self {
        case .equatable(let fields), .auto(let fields): fields
        }
    }

    var storedNames: [String] {
        fields.map(\.name)
    }

    var source: String {
        let body = fields.map(\.source).joined(separator: "\n")
        switch self {
        case .equatable:
            return """
            @Equatable
            struct Sample {
            \(body)
            }
            """
        case .auto:
            return """
            @AutoEquatableView
            struct Sample: View {
            \(body)
                var equatableBody: some View { EmptyView() }
            }
            """
        }
    }

    /// Independent reading of the public contract for this fragment.
    /// Closures and `@SkipEquatable` are omitted and make a view boundary unsafe.
    /// `@Binding` is omitted and unsafe. `@State` is omitted and still safe to gate.
    /// A stored value inside `#if`, or a type that contains a function, refuses the whole declaration.
    var expectation: Expectation {
        var compared: [String] = []
        var callerOmitted = false
        var unsafe = false
        var errors: [String] = []
        for field in fields {
            switch field {
            case .plain(let name):
                compared.append(name)
            case .closure, .skipped:
                callerOmitted = true
                unsafe = true
            case .binding:
                unsafe = true
            case .state:
                break
            case .composite:
                errors.append(EquatableDiagnostic.compositeFunctionType.message)
            case .conditional:
                errors.append(EquatableDiagnostic.conditionalStoredProperty.message)
            }
        }
        if !errors.isEmpty {
            return .refused(errors)
        }
        switch self {
        case .equatable:
            let warning = compared.isEmpty && callerOmitted ? EquatableDiagnostic.noComparedProperties.message : nil
            return .equality(compared: compared, warning: warning, addsBodyView: false)
        case .auto:
            if unsafe {
                return .ordinaryBody
            }
            return .equality(compared: compared, warning: nil, addsBodyView: true)
        }
    }
}

extension ContractFragment.Field {
    fileprivate var source: String {
        switch self {
        case .plain(let name):
            "    let \(name): Int"
        case .closure(let name):
            "    let \(name): () -> Void"
        case .composite(let name):
            "    let \(name): [() -> Void]"
        case .state(let name):
            "    @State var \(name): Int"
        case .binding(let name):
            "    @Binding var \(name): Bool"
        case .skipped(let name):
            "    @SkipEquatable let \(name): Int"
        case .conditional(let name):
            """
                #if os(iOS)
                let \(name): Int
                #endif
            """
        }
    }
}

private enum ExpansionSamples {
    static func contractFragments(seed: UInt64, randomCount: Int) -> [ContractFragment] {
        let fixed: [ContractFragment] = [
            .equatable([]),
            .equatable([.plain("f0"), .plain("f1")]),
            .equatable([.plain("f0"), .closure("f1"), .plain("f2")]),
            .equatable([.state("f0")]),
            .equatable([.closure("f0")]),
            .equatable([.binding("f0"), .plain("f1")]),
            .equatable([.skipped("f0"), .plain("f1")]),
            .equatable([.conditional("f0"), .plain("f1")]),
            .equatable([.composite("f0"), .plain("f1")]),
            .equatable([.plain("f0"), .conditional("f1"), .composite("f2")]),
            .auto([]),
            .auto([.plain("f0"), .state("f1")]),
            .auto([.state("f0")]),
            .auto([.plain("f0"), .closure("f1")]),
            .auto([.binding("f0"), .plain("f1")]),
            .auto([.skipped("f0")]),
            .auto([.closure("f0")]),
            .auto([.conditional("f0"), .plain("f1")]),
            .auto([.composite("f0")]),
        ]
        var rng = SplitMix64(state: seed)
        let kinds = 7
        var random: [ContractFragment] = []
        for index in 0..<randomCount {
            let count = rng.int(6)
            var fields: [ContractFragment.Field] = []
            for fieldIndex in 0..<count {
                let name = "f\(fieldIndex)"
                switch rng.int(kinds) {
                case 0: fields.append(.plain(name))
                case 1: fields.append(.closure(name))
                case 2: fields.append(.composite(name))
                case 3: fields.append(.state(name))
                case 4: fields.append(.binding(name))
                case 5: fields.append(.skipped(name))
                default: fields.append(.conditional(name))
                }
            }
            random.append(index.isMultiple(of: 2) ? .equatable(fields) : .auto(fields))
        }
        return fixed + random
    }

    static func assertEquivalence(source: String, compared: [String], stored: [String]) throws {
        var rng = SplitMix64(state: 0x51EC)
        let samples = (0..<12).map { _ in assignment(stored, rng: &rng) }
        for sample in samples {
            #expect(equal(sample, sample, compared: compared), "\(source)")
        }
        if samples.count >= 3 {
            let first = samples[0]
            let second = samples[1]
            let third = samples[2]
            #expect(equal(first, second, compared: compared) == equal(second, first, compared: compared))
            if equal(first, second, compared: compared), equal(second, third, compared: compared) {
                #expect(equal(first, third, compared: compared), "\(source)")
            }
        }
        guard let probe = samples.first else { return }
        for name in compared {
            var changed = probe
            changed[name] = (probe[name] ?? 0) &+ 1
            #expect(!equal(probe, changed, compared: compared), "\(source) field \(name)")
        }
        for name in stored where !compared.contains(name) {
            var changed = probe
            changed[name] = (probe[name] ?? 0) &+ 1
            #expect(equal(probe, changed, compared: compared), "\(source) ignored \(name)")
        }
    }

    static func assignment(_ names: [String], rng: inout SplitMix64) -> [String: Int] {
        var values: [String: Int] = [:]
        for name in names {
            values[name] = rng.int(4)
        }
        return values
    }

    static func equal(_ lhs: [String: Int], _ rhs: [String: Int], compared: [String]) -> Bool {
        compared.allSatisfy { lhs[$0] == rhs[$0] }
    }
}

private struct SplitMix64 {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func int(_ upper: Int) -> Int {
        Int(next() % UInt64(upper))
    }
}

