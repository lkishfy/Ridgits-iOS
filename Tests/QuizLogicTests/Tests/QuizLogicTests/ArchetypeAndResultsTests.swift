import XCTest
@testable import QuizLogic

final class ArchetypeAndResultsTests: QuizLogicTestCase {
    private func progress(_ answers: [String: QuizAnswerRecord]) -> LoadedQuizProgress {
        LoadedQuizProgress(
            answers: answers, currentQuestion: 0, completed: true, freePassesRemaining: 3,
            questionsAnswered: QuizCatalog.personalityAnsweredCount(in: answers)
        )
    }

    private func answersInCategory(_ category: String, value: Int) -> [String: QuizAnswerRecord] {
        var answers: [String: QuizAnswerRecord] = [:]
        for question in QuizCatalog.questions where question.category == category {
            answers[question.id] = rec(answer: value)
        }
        return answers
    }

    func testNoAnswersGivesTheBalancedArchetype() {
        let archetype = QuizArchetypeCalculator.calculate(answers: [:], questions: QuizCatalog.questions)
        XCTAssertEqual(archetype, QuizCatalog.archetypes[7])
    }

    func testAStrongLeanInOneCategoryPicksItsArchetype() {
        // Commitment answered with the first option throughout: average 0, "low" -> practical.
        let archetype = QuizArchetypeCalculator.calculate(
            answers: answersInCategory("Commitment", value: 0), questions: QuizCatalog.questions
        )
        XCTAssertEqual(archetype, QuizCatalog.archetypes[5])
    }

    func testAMultiSelectAnswerCountsAsTheAverageOfItsOptions() {
        // 0 and 3 average to 1.5, the neutral midpoint, so the result stays balanced.
        var answers: [String: QuizAnswerRecord] = [:]
        for question in QuizCatalog.questions where question.category == "Commitment" {
            answers[question.id] = rec(answers: [0, 3])
        }
        XCTAssertEqual(
            QuizArchetypeCalculator.calculate(answers: answers, questions: QuizCatalog.questions),
            QuizCatalog.archetypes[7]
        )
        XCTAssertEqual(RidgitsQuizCompatibility.dimensionAverages(from: progress(answers)).commitment, 50)
    }

    func testClearedAnswersDoNotAffectTheArchetypeOrTheDimensionScores() {
        var answers = answersInCategory("Commitment", value: 0)
        let before = QuizArchetypeCalculator.calculate(answers: answers, questions: QuizCatalog.questions)
        let scoresBefore = RidgitsQuizCompatibility.dimensionAverages(from: progress(answers))

        answers["comm_000"] = rec(answers: [], preferred: [3], dealbreaker: true)
        answers["socl_000"] = rec(dealbreaker: true)

        XCTAssertEqual(QuizArchetypeCalculator.calculate(answers: answers, questions: QuizCatalog.questions), before)
        XCTAssertEqual(RidgitsQuizCompatibility.dimensionAverages(from: progress(answers)), scoresBefore)
    }

    func testDimensionScoresAreAPercentageOfTheZeroToThreeScale() {
        var answers = answersInCategory("Social", value: 3)
        answers.merge(answersInCategory("Values", value: 0)) { _, new in new }
        let scores = RidgitsQuizCompatibility.dimensionAverages(from: progress(answers))
        XCTAssertEqual(scores.social, 100)
        XCTAssertEqual(scores.values, 0)
        XCTAssertEqual(scores.communication, 50, "an unanswered category sits at the midpoint")
    }

    func testThereAreAlwaysFiveInsights() {
        XCTAssertEqual(RidgitsQuizCompatibility.insights(from: progress([:])).count, 5)
        XCTAssertEqual(RidgitsQuizCompatibility.insights(from: progress(fullyAnswered())).count, 5)
    }
}
