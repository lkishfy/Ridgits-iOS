import XCTest
@testable import QuizLogic

/// The model types in Sources/QuizLogic/QuizModels.swift are a copy. This keeps the copy honest.
final class ModelCopyTests: XCTestCase {
    func testEveryCopiedDeclarationStillAppearsVerbatimInTheApp() throws {
        let copyURL = TestPaths.repositoryRoot
            .appendingPathComponent("Tests/QuizLogicTests/Sources/QuizLogic/QuizModels.swift")
        let appURL = TestPaths.repositoryRoot.appendingPathComponent("Ridgits/Models/RidgitsModels.swift")
        let copy = try String(contentsOf: copyURL, encoding: .utf8)
        let app = try String(contentsOf: appURL, encoding: .utf8)

        let body = try XCTUnwrap(
            copy.components(separatedBy: "// BEGIN COPY\n").last?
                .components(separatedBy: "// END COPY").first
        )
        let declarations = body
            .components(separatedBy: "\n}\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0 + "\n}" }

        XCTAssertEqual(declarations.count, 5)
        for declaration in declarations {
            XCTAssertTrue(
                app.contains(declaration),
                "RidgitsModels.swift no longer contains this declaration; update QuizModels.swift:\n\(declaration)"
            )
        }
    }
}
