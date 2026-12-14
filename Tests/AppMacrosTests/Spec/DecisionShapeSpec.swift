import Foundation
import Testing

@Suite("Decision shape")
struct DecisionShapeSpec {
    @Test
    func `only the decision file can construct an equality or ordinary-body proof`() throws {
        let root = SpecSources.repositoryRoot()
        let directory = root.appendingPathComponent("Sources/AppMacrosMacros")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            if file.lastPathComponent == "ExpansionDecision.swift" {
                #expect(text.contains("fileprivate init"))
                #expect(text.contains("EqualityProof("))
                #expect(text.contains("OrdinaryBodyProof("))
                continue
            }
            #expect(!text.contains("EqualityProof"), "\(file.lastPathComponent)")
            #expect(!text.contains("OrdinaryBodyProof"), "\(file.lastPathComponent)")
        }
    }

    @Test
    func `macro roles switch on every outcome and do not use a default case`() throws {
        let root = SpecSources.repositoryRoot()
        let equatable = try String(
            contentsOf: root.appendingPathComponent("Sources/AppMacrosMacros/EquatableMacro.swift"),
            encoding: .utf8,
        )
        let auto = try String(
            contentsOf: root.appendingPathComponent("Sources/AppMacrosMacros/AutoEquatableViewMacro.swift"),
            encoding: .utf8,
        )
        #expect(equatable.contains("case .emit"))
        #expect(equatable.contains("case .refuse"))
        #expect(!equatable.contains("default:"))
        #expect(!equatable.contains("hasUnsafeParentInput"))
        #expect(auto.contains("case .gate"))
        #expect(auto.contains("case .ordinary"))
        #expect(auto.contains("case .refuse"))
        #expect(!auto.contains("default:"))
        #expect(!auto.contains("hasUnsafeParentInput"))
    }
}

private enum SpecSources {
    static func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
