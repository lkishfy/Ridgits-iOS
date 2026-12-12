import Foundation
import XCTest
@testable import QuizLogic

enum TestPaths {
    /// Tests/QuizLogicTests/Tests/QuizLogicTests/Support.swift -> repository root.
    static let repositoryRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static let quizDirectory = repositoryRoot.appendingPathComponent("Ridgits/Quiz")
    static let fixturesDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
}

/// Points the catalog at the app's real question files before anything reads it.
class QuizLogicTestCase: XCTestCase {
    override class func setUp() {
        super.setUp()
        setenv("RIDGITS_QUIZ_RESOURCE_DIR", TestPaths.quizDirectory.path, 1)
    }

    func question(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> QuizQuestion {
        guard let question = QuizCatalog.question(id: id) else {
            XCTFail("No question \(id) in the catalog", file: file, line: line)
            return QuizQuestion(id: id, category: "", text: "", options: [], multiSelect: false, isSpicy: false, userSubmitted: false)
        }
        return question
    }
}

func rec(
    answer: Int? = nil,
    answers: [Int]? = nil,
    preferred: [Int] = [],
    importance: QuizImportance = .somewhat,
    dealbreaker: Bool = false
) -> QuizAnswerRecord {
    QuizAnswerRecord(
        answer: answer,
        answers: answers,
        preferredAnswers: preferred,
        importance: importance.rawValue,
        dealbreaker: dealbreaker
    )
}

/// Every personality question answered with its first option.
func fullyAnswered() -> [String: QuizAnswerRecord] {
    var answers: [String: QuizAnswerRecord] = [:]
    for question in QuizCatalog.questions {
        let first = question.options[0].value
        answers[question.id] = question.multiSelect
            ? rec(answer: first, answers: [first], preferred: [first])
            : rec(answer: first, preferred: [first])
    }
    return answers
}
