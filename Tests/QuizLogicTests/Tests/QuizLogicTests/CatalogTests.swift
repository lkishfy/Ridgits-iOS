import XCTest
@testable import QuizLogic

final class CatalogTests: QuizLogicTestCase {
    // MARK: The real question files

    func testLoadsTheAppsQuestionFiles() {
        XCTAssertEqual(QuizCatalog.questions.count, 162)
        XCTAssertEqual(QuizCatalog.personalityQuestionCount, 159)
        XCTAssertEqual(QuizCatalog.demographicQuestions.map(\.id), ["demo_000", "demo_001", "demo_002"])
        XCTAssertEqual(Set(QuizCatalog.questions.map(\.id)).count, 162, "question IDs must be unique")
        XCTAssertEqual(QuizCatalog.archetypes.count, 8)
    }

    func testOnlyDemographicQuestionsAreMultiSelectByDesign() {
        let multi = QuizCatalog.questions.filter(\.multiSelect).map(\.id)
        XCTAssertEqual(multi, ["demo_000", "demo_001", "demo_002"])
    }

    func testEveryQuestionHasAtLeastTwoDistinctOptions() {
        for question in QuizCatalog.questions {
            XCTAssertGreaterThanOrEqual(question.options.count, 2, question.id)
            XCTAssertEqual(Set(question.options.map(\.value)).count, question.options.count, question.id)
        }
    }

    // MARK: Answered counts

    func testAnsweredCountsWhenEverythingIsAnswered() {
        let answers = fullyAnswered()
        XCTAssertEqual(QuizCatalog.personalityAnsweredCount(in: answers), 159)

        let counts = QuizCatalog.categoryCounts(in: answers, mode: .modify)
        XCTAssertEqual(counts["Communication"]?.answered, 24)
        XCTAssertEqual(counts["Communication"]?.total, 24)
        XCTAssertEqual(counts["Intimacy"]?.total, 32)
        XCTAssertEqual(counts["Values"]?.total, 49)
        XCTAssertEqual(counts["Social"]?.total, 27)
        XCTAssertEqual(counts["Commitment"]?.total, 27)
        for category in QuizCatalog.personalityCategories {
            XCTAssertEqual(counts[category]?.answered, counts[category]?.total, category)
        }
        let total = QuizCatalog.personalityCategories.compactMap { counts[$0]?.total }.reduce(0, +)
        XCTAssertEqual(total, 159)
    }

    func testClearingAMultiSelectAnswerToEmptyLowersTheCounts() {
        var answers = fullyAnswered()
        let question = question("comm_000")

        // Two answers on an ordinary question, then both taken away again.
        var current = answers[question.id]
        for value in [1, 0, 1] {
            current = QuizAnswerLogic.togglingMulti(value, in: current, question: question, passesRemaining: 3)
        }
        answers[question.id] = current

        XCTAssertEqual(current?.hasAnswer, false)
        XCTAssertEqual(QuizCatalog.personalityAnsweredCount(in: answers), 158)
        let counts = QuizCatalog.categoryCounts(in: answers, mode: .modify)
        XCTAssertEqual(counts["Communication"]?.answered, 23)
        XCTAssertEqual(counts["Communication"]?.total, 24)
        XCTAssertEqual(counts["Intimacy"]?.answered, 32)

        // Answering again brings it back.
        answers[question.id] = QuizAnswerLogic.togglingMulti(2, in: current, question: question, passesRemaining: 3)
        XCTAssertEqual(QuizCatalog.personalityAnsweredCount(in: answers), 159)
    }

    func testCountsIgnoreDemographicsUnknownKeysAndRecordsWithNoAnswer() {
        let answers: [String: QuizAnswerRecord] = [
            "demo_000": rec(answer: 0, answers: [0]),
            "comm_000": rec(answer: 1),
            "comm_001": rec(answers: [0, 2]),
            "comm_002": rec(answers: []),
            "comm_003": rec(dealbreaker: true),
            "not_a_question": rec(answer: 1),
        ]
        XCTAssertEqual(QuizCatalog.personalityAnsweredCount(in: answers), 2)
        XCTAssertEqual(QuizCatalog.categoryCounts(in: answers)["Communication"]?.answered, 2)
    }

    func testCompletionThreshold() {
        var answers: [String: QuizAnswerRecord] = [:]
        let personality = QuizCatalog.questions.filter { $0.category != "Demographics" }
        for question in personality.prefix(52) { answers[question.id] = rec(answer: 0) }
        XCTAssertFalse(QuizCatalog.hasEnoughPersonalityAnswers(in: answers))
        answers[personality[52].id] = rec(answer: 0)
        XCTAssertTrue(QuizCatalog.hasEnoughPersonalityAnswers(in: answers))
        // A record that has been cleared does not hold the threshold up.
        answers[personality[52].id] = rec(answers: [])
        XCTAssertFalse(QuizCatalog.hasEnoughPersonalityAnswers(in: answers))
    }

    func testOnboardingCountsUseTenQuestionsPerCategory() {
        let ordered = QuizCatalog.buildOrderedIndices(mode: .onboarding)
        XCTAssertEqual(ordered.count, 53)
        XCTAssertEqual(Set(ordered).count, 53)
        XCTAssertEqual(ordered.prefix(3).map { QuizCatalog.questions[$0].id }, ["demo_000", "demo_001", "demo_002"])

        var answers: [String: QuizAnswerRecord] = [:]
        for index in ordered { answers[QuizCatalog.questions[index].id] = rec(answer: 0) }
        let counts = QuizCatalog.categoryCounts(in: answers, mode: .onboarding, orderedIndices: ordered)
        for category in QuizCatalog.personalityCategories {
            XCTAssertEqual(counts[category]?.answered, 10, category)
            XCTAssertEqual(counts[category]?.total, 10, category)
        }
    }

    func testModifyOrderCoversEveryPersonalityQuestionOnce() {
        let ordered = QuizCatalog.buildOrderedIndices(mode: .modify)
        XCTAssertEqual(ordered.count, 159)
        XCTAssertEqual(Set(ordered).count, 159)
        XCTAssertFalse(ordered.contains { QuizCatalog.questions[$0].category == "Demographics" })
    }

    func testSelectedOptionValuesReadsBothStorageShapes() {
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: nil), [])
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: rec(answer: 2)), [2])
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: rec(answers: [1, 3])), [1, 3])
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: rec(answer: 2, answers: [2])), [2])
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: rec(answers: [])), [])
    }

    // MARK: Storage keys

    func testLegacyNumberedKeysMapToTheOriginalQuestionOrder() {
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "0"), "demo_000")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "3"), "comm_000")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "23"), "intim_000")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "legacy_3"), "comm_000")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "148"), "socl_028")
    }

    func testIdKeysAreLeftAlone() {
        for question in QuizCatalog.questions {
            XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: question.id), question.id)
        }
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "sit_001"), "sit_001")
    }

    /// The server's list of numbered questions has 149 entries. A number past the end must not
    /// land on one of the later (spicy) questions, which sit after them in the app's list.
    func testNumberedKeysPastTheOriginalListDoNotMapToLaterQuestions() {
        XCTAssertEqual(QuizCatalog.legacyIndexedQuestionIDs.count, 149)
        XCTAssertEqual(QuizCatalog.legacyIndexedQuestionIDs.first, "demo_000")
        XCTAssertEqual(QuizCatalog.legacyIndexedQuestionIDs.last, "socl_028")
        XCTAssertEqual(QuizCatalog.questions[149].id, "ll_intim_003")

        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "149"), "legacy_149")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "legacy_149"), "legacy_149")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "161"), "legacy_161")
        XCTAssertEqual(QuizCatalog.normalizedQuestionId(forStorageKey: "9999"), "legacy_9999")
        XCTAssertNil(QuizCatalog.question(id: QuizCatalog.normalizedQuestionId(forStorageKey: "149")))
    }

    func testAllFourMapsMigrateToTheSameQuestion() {
        // The loader uses this one function for answers, preferredAnswers, importance and
        // dealbreakers, so a given stored key must always name the same question.
        let stored = ["3", "legacy_3", "comm_000"]
        XCTAssertEqual(Set(stored.map(QuizCatalog.normalizedQuestionId(forStorageKey:))), ["comm_000"])
    }

    // MARK: Scoring categories

    func testEveryPersonalityQuestionHasAScoringCategory() {
        for question in QuizCatalog.questions where question.category != "Demographics" {
            XCTAssertNotNil(QuizCatalog.scoringCategory(forQuestionID: question.id), question.id)
        }
        for id in QuizCatalog.demographicQuestionIDs {
            XCTAssertNil(QuizCatalog.scoringCategory(forQuestionID: id))
        }
        XCTAssertNil(QuizCatalog.scoringCategory(forQuestionID: "sit_001"))
    }

    /// Scoring goes by ID prefix (as on the server). Two questions are listed under a different
    /// section in the quiz than the category they score in; this pins that down.
    func testScoringCategoryMatchesTheQuizSectionExceptTwoKnownQuestions() {
        var different: [String: String] = [:]
        for question in QuizCatalog.questions where question.category != "Demographics" {
            let scoring = QuizCatalog.scoringCategory(forQuestionID: question.id)
            if scoring != question.category.lowercased() {
                different[question.id] = "\(question.category) -> \(scoring ?? "none")"
            }
        }
        XCTAssertEqual(different, [
            "msg_sext": "Communication -> intimacy",
            "bnd_sex": "Values -> intimacy",
        ])
    }

    func testScoringCategoryPrefixes() {
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "intim_020"), "intimacy")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "intm_023"), "intimacy")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "ll_intim_014b"), "intimacy")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "social_024"), "social")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "socl_018"), "social")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "spicy_comm_political"), "communication")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "comt_020"), "commitment")
        XCTAssertEqual(QuizCatalog.scoringCategory(forQuestionID: "vals_004"), "values")
    }
}
