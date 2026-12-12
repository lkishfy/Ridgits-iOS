import XCTest
@testable import QuizLogic

/// A stored quiz document: the four maps the app writes to `quizProgress/{uid}`.
struct StoredQuiz {
    var answers: [String: [Int]] = [:]
    var preferredAnswers: [String: [Int]] = [:]
    var importance: [String: Int] = [:]
    var dealbreakers: [String: Bool] = [:]

    /// Records as the app holds them after loading (ID keys only).
    var records: [String: QuizAnswerRecord] {
        var result: [String: QuizAnswerRecord] = [:]
        for (id, values) in answers where !values.isEmpty {
            result[id] = QuizAnswerRecord(
                answer: values.count == 1 ? values[0] : nil,
                answers: values,
                preferredAnswers: preferredAnswers[id] ?? [],
                importance: importance[id] ?? QuizImportance.somewhat.rawValue,
                dealbreaker: dealbreakers[id] == true
            )
        }
        return result
    }

    var input: RidgitsQuizCompatibility.Input {
        RidgitsQuizCompatibility.input(from: LoadedQuizProgress(
            answers: records,
            currentQuestion: 0,
            completed: true,
            freePassesRemaining: 3,
            questionsAnswered: records.count
        ))
    }
}

final class CompatibilityTests: QuizLogicTestCase {
    /// One question per category, both people giving the same answer: 100 everywhere.
    private let agreeing: [String: [Int]] = [
        "comm_000": [1], "intim_000": [1], "vals_000": [1], "socl_000": [1], "comt_000": [1],
    ]

    private func score(_ first: StoredQuiz, _ second: StoredQuiz) -> RidgitsCompatibilityScores {
        RidgitsQuizCompatibility.calculate(first.input, second.input)
    }

    private func quiz(
        _ extra: [String: [Int]] = [:],
        preferred: [String: [Int]] = [:],
        importance: [String: Int] = [:],
        dealbreakers: [String: Bool] = [:]
    ) -> StoredQuiz {
        StoredQuiz(
            answers: agreeing.merging(extra) { _, new in new },
            preferredAnswers: preferred,
            importance: importance,
            dealbreakers: dealbreakers
        )
    }

    // MARK: Answers and ideal answers

    func testSameAnswersScoreOneHundred() {
        XCTAssertEqual(
            score(quiz(), quiz()),
            RidgitsCompatibilityScores(communication: 100, intimacy: 100, values: 100, social: 100, commitment: 100, overall: 100)
        )
    }

    func testOwnAnswerIsTheIdealAnswerWhenNoneIsStored() {
        let result = score(quiz(["comm_000": [0]]), quiz(["comm_000": [2]]))
        XCTAssertEqual(result.communication, 0)
        XCTAssertEqual(result.overall, 80)
    }

    func testIdealAnswerCanDifferFromOwnAnswer() {
        let result = score(
            quiz(["comm_000": [0]], preferred: ["comm_000": [2]]),
            quiz(["comm_000": [2]], preferred: ["comm_000": [0]])
        )
        XCTAssertEqual(result.communication, 100)
        XCTAssertEqual(result.overall, 100)
    }

    func testBothPeopleMustBeSatisfied() {
        let result = score(
            quiz(["comm_000": [0]], preferred: ["comm_000": [0, 2]]),
            quiz(["comm_000": [2]], preferred: ["comm_000": [2]])
        )
        XCTAssertEqual(result.communication, 0)
    }

    func testAnyOneOfSeveralIdealAnswersIsEnough() {
        let result = score(
            quiz(["comm_000": [0]], preferred: ["comm_000": [1, 2, 3]]),
            quiz(["comm_000": [3]], preferred: ["comm_000": [0]])
        )
        XCTAssertEqual(result.communication, 100)
    }

    func testMultiSelectAnswerMatchesWhenAnySelectedOptionIsIdeal() {
        let result = score(
            quiz(["comm_000": [0, 1]], preferred: ["comm_000": [3]]),
            quiz(["comm_000": [2, 3]], preferred: ["comm_000": [1]])
        )
        XCTAssertEqual(result.communication, 100)
    }

    func testMultiSelectAnswersWithNothingInCommonDoNotMatch() {
        XCTAssertEqual(score(quiz(["comm_000": [0, 1]]), quiz(["comm_000": [2, 3]])).communication, 0)
    }

    func testSingleValueAndOneItemArrayAreTheSameAnswer() {
        let single: [String: RidgitsQuizCompatibility.CompatAnswer] = ["comm_000": .single(2)]
        let array: [String: RidgitsQuizCompatibility.CompatAnswer] = ["comm_000": .multi([2])]
        let first = RidgitsQuizCompatibility.Input(answers: single, preferredAnswers: [:], importance: [:], dealbreakers: [:])
        let second = RidgitsQuizCompatibility.Input(answers: array, preferredAnswers: [:], importance: [:], dealbreakers: [:])
        XCTAssertEqual(RidgitsQuizCompatibility.calculate(first, second).communication, 100)
        XCTAssertEqual(RidgitsQuizCompatibility.calculate(second, first).communication, 100)
    }

    func testImportanceWeightsQuestions() {
        let first = StoredQuiz(answers: ["comm_000": [1], "comm_001": [0]])
        let second = StoredQuiz(answers: ["comm_000": [1], "comm_001": [3]])
        XCTAssertEqual(score(first, second).communication, 50)

        let weights = ["comm_000": 250, "comm_001": 50]
        var weightedFirst = first
        var weightedSecond = second
        weightedFirst.importance = weights
        weightedSecond.importance = weights
        XCTAssertEqual(score(weightedFirst, weightedSecond).communication, 83)
    }

    func testDemographicsAndOneSidedQuestionsAreIgnored() {
        let result = score(
            quiz(["demo_000": [0], "comm_001": [0]]),
            quiz(["demo_000": [1], "comm_002": [3]])
        )
        XCTAssertEqual(result.overall, 100)
    }

    func testNoQuestionsInCommonScoresZero() {
        let result = score(StoredQuiz(answers: ["comm_000": [1]]), StoredQuiz(answers: ["comm_001": [1]]))
        XCTAssertEqual(result.overall, 0)
    }

    // MARK: Categories with nothing to score

    func testCategoryWithNoSharedQuestionsIsLeftOutOfOverall() {
        var withoutCommitment = agreeing
        withoutCommitment["comt_000"] = nil
        let result = score(StoredQuiz(answers: agreeing), StoredQuiz(answers: withoutCommitment))
        XCTAssertEqual(result.commitment, 0)
        XCTAssertEqual(result.overall, 100)
    }

    func testOverallAveragesOnlyScoredCategories() {
        let result = score(
            StoredQuiz(answers: ["comm_000": [1], "vals_000": [0]]),
            StoredQuiz(answers: ["comm_000": [1], "vals_000": [3]])
        )
        XCTAssertEqual(result.overall, 50)
    }

    func testPersonWhoMarkedEverythingIrrelevantCountsAsSatisfied() {
        let result = score(
            StoredQuiz(answers: ["comm_000": [1]], preferredAnswers: ["comm_000": [3]], importance: ["comm_000": 0]),
            StoredQuiz(answers: ["comm_000": [1]])
        )
        XCTAssertEqual(result.communication, 100)
        XCTAssertEqual(result.overall, 100)
    }

    func testCategoryBothMarkedIrrelevantIsLeftOut() {
        let result = score(
            StoredQuiz(answers: ["comm_000": [0], "vals_000": [1]], importance: ["comm_000": 0]),
            StoredQuiz(answers: ["comm_000": [3], "vals_000": [1]], importance: ["comm_000": 0])
        )
        XCTAssertEqual(result.communication, 0)
        XCTAssertEqual(result.overall, 100)
    }

    // MARK: Dealbreakers

    func testMissedDealbreakerTakesFivePointsOffOverall() {
        let base = score(quiz(["comm_001": [0]]), quiz(["comm_001": [3]]))
        let flagged = score(quiz(["comm_001": [0]], dealbreakers: ["comm_001": true]), quiz(["comm_001": [3]]))
        XCTAssertEqual(base.overall, 90)
        XCTAssertEqual(flagged.overall, 85)
        XCTAssertEqual(flagged.communication, base.communication)
    }

    func testSatisfiedDealbreakerCostsNothing() {
        let result = score(
            quiz(dealbreakers: ["comm_000": true, "vals_000": true]),
            quiz(dealbreakers: ["socl_000": true])
        )
        XCTAssertEqual(result.overall, 100)
    }

    func testDealbreakerIsJudgedAgainstTheIdealAnswer() {
        // Own answer 0, would accept 2 or 3.
        let picky = quiz(["comm_001": [0]], preferred: ["comm_001": [2, 3]], dealbreakers: ["comm_001": true])

        let inside = score(picky, quiz(["comm_001": [3]], preferred: ["comm_001": [0]]))
        XCTAssertEqual(inside.overall, 100)

        // The other person's answer is outside the ideal set: a violation, even though the
        // other person is themselves satisfied.
        let outside = score(picky, quiz(["comm_001": [1]], preferred: ["comm_001": [0]]))
        XCTAssertEqual(outside.communication, 71)
        XCTAssertEqual(outside.overall, 89)

        // Same answer as the picky person's own, but still outside what they asked for.
        let sameAsOwn = score(picky, quiz(["comm_001": [0]], preferred: ["comm_001": [0]]))
        XCTAssertEqual(sameAsOwn.overall, 89)
    }

    func testDealbreakerWithMultiSelectAnswerOnTheOtherSide() {
        let picky = quiz(["comm_001": [0]], preferred: ["comm_001": [2]], dealbreakers: ["comm_001": true])
        let overlapping = score(picky, quiz(["comm_001": [1, 2]], preferred: ["comm_001": [0]]))
        XCTAssertEqual(overlapping.overall, 100)
        let disjoint = score(picky, quiz(["comm_001": [1, 3]], preferred: ["comm_001": [0]]))
        XCTAssertEqual(disjoint.overall, 89)
    }

    func testViolationsFromBothPeopleCount() {
        let result = score(
            quiz(["comm_001": [0]], dealbreakers: ["comm_001": true]),
            quiz(["comm_001": [3]], dealbreakers: ["comm_001": true])
        )
        XCTAssertEqual(result.overall, 80)
    }

    func testPenaltyIsCappedAtTwentyPoints() {
        let ids = ["comm_001", "comm_002", "comm_003", "comm_004", "comm_005", "comm_006"]
        let mine = Dictionary(uniqueKeysWithValues: ids.map { ($0, [0]) })
        let theirs = Dictionary(uniqueKeysWithValues: ids.map { ($0, [3]) })
        let flags = Dictionary(uniqueKeysWithValues: ids.map { ($0, true) })
        let without = score(quiz(mine), quiz(theirs))
        let withAll = score(quiz(mine, dealbreakers: flags), quiz(theirs))
        XCTAssertEqual(without.overall - withAll.overall, 20)
    }

    func testOverallNeverGoesBelowZero() {
        let result = score(
            StoredQuiz(answers: ["comm_001": [0], "comm_002": [0]], dealbreakers: ["comm_001": true, "comm_002": true]),
            StoredQuiz(answers: ["comm_001": [3], "comm_002": [3]])
        )
        XCTAssertEqual(result.overall, 0)
    }

    func testDealbreakerOffOrOnASkippedQuestionIsIgnored() {
        let result = score(
            quiz(["comm_001": [0], "comm_002": [0]], dealbreakers: ["comm_001": false, "comm_002": true]),
            quiz(["comm_001": [3]])
        )
        XCTAssertEqual(result.overall, 90)
    }

    // MARK: From the quiz screens to the score

    func testEditsMadeInTheQuizReachTheScore() {
        let question = question("comm_001")
        var mine: [String: QuizAnswerRecord] = [:]
        for (id, values) in agreeing { mine[id] = QuizAnswerLogic.selectingSingle(values[0], in: nil) }

        // Dealbreaker first, then the answer, then an ideal answer of 2 or 3.
        var current: QuizAnswerRecord? = QuizAnswerLogic.togglingDealbreaker(in: nil)
        current = QuizAnswerLogic.selectingSingle(0, in: current)
        current = QuizAnswerLogic.applyingPreference(preferred: [2, 3], importance: .mandatory, to: current)
        mine[question.id] = current

        func progress(_ records: [String: QuizAnswerRecord]) -> RidgitsQuizCompatibility.Input {
            RidgitsQuizCompatibility.input(from: LoadedQuizProgress(
                answers: QuizAnswerLogic.recordsForSaving(records),
                currentQuestion: 0, completed: true, freePassesRemaining: 3, questionsAnswered: records.count
            ))
        }

        let input = progress(mine)
        XCTAssertEqual(input.answers[question.id], .single(0))
        XCTAssertEqual(input.preferredAnswers[question.id], .multi([2, 3]))
        XCTAssertEqual(input.importance[question.id], 1000)
        XCTAssertEqual(input.dealbreakers[question.id], true)

        let other = quiz(["comm_001": [1]], preferred: ["comm_001": [0]]).input
        // Communication: 50 of 1050 points for me, 100 of 100 for them -> sqrt(4.76 * 100) = 22.
        let result = RidgitsQuizCompatibility.calculate(input, other)
        XCTAssertEqual(result.communication, 22)
        XCTAssertEqual(result.overall, 79)

        // Turning the dealbreaker off removes only the 5-point penalty.
        mine[question.id] = QuizAnswerLogic.togglingDealbreaker(in: current)
        XCTAssertNil(progress(mine).dealbreakers[question.id])
        XCTAssertEqual(RidgitsQuizCompatibility.calculate(progress(mine), other).overall, 84)
    }

    func testAClearedQuestionDropsOutOfTheScoreEntirely() {
        let question = question("comm_001")
        var record = QuizAnswerLogic.togglingMulti(0, in: nil, question: question, passesRemaining: 3)
        record = QuizAnswerLogic.togglingDealbreaker(in: record)
        record = QuizAnswerLogic.togglingMulti(0, in: record, question: question, passesRemaining: 3)

        let saved = QuizAnswerLogic.recordsForSaving([question.id: record!])
        let input = RidgitsQuizCompatibility.input(from: LoadedQuizProgress(
            answers: saved, currentQuestion: 0, completed: false, freePassesRemaining: 3, questionsAnswered: 0
        ))
        XCTAssertNil(input.answers[question.id])
        XCTAssertNil(input.preferredAnswers[question.id])
        XCTAssertNil(input.dealbreakers[question.id])
    }

    // MARK: Same numbers as the server

    private struct FixtureFile: Decodable {
        struct Value: Decodable {
            let values: [Int]
            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let single = try? container.decode(Int.self) {
                    values = [single]
                } else {
                    values = try container.decode([Int].self)
                }
            }
        }
        struct User: Decodable {
            let answers: [String: Value]
            let preferredAnswers: [String: Value]
            let importance: [String: Int]
            let dealbreakers: [String: Bool]

            var stored: StoredQuiz {
                StoredQuiz(
                    answers: answers.mapValues(\.values),
                    preferredAnswers: preferredAnswers.mapValues(\.values),
                    importance: importance,
                    dealbreakers: dealbreakers
                )
            }
        }
        struct Case: Decodable {
            let name: String
            let user1: User
            let user2: User
            let expected: [String: Int]
        }
        let cases: [Case]
    }

    /// Stored quizzes scored by the API's `calculateCompatibility` (the file is generated there).
    /// The app must give every one of them the same six numbers.
    func testScoresMatchTheServerOnSharedFixtures() throws {
        let url = TestPaths.fixturesDirectory.appendingPathComponent("quiz-compatibility-fixtures.json")
        let file = try JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: url))
        XCTAssertEqual(file.cases.count, 30)

        var nonZero = 0
        for fixture in file.cases {
            let result = score(fixture.user1.stored, fixture.user2.stored)
            let actual = [
                "communication": result.communication,
                "intimacy": result.intimacy,
                "values": result.values,
                "social": result.social,
                "commitment": result.commitment,
                "overall": result.overall,
            ]
            XCTAssertEqual(actual, fixture.expected, fixture.name)
            if result.overall > 0 { nonZero += 1 }
        }
        XCTAssertGreaterThan(nonZero, 15, "the fixtures should mostly be real, non-zero scores")
    }
}
