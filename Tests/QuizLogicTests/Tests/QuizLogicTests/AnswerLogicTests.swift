import XCTest
@testable import QuizLogic

final class AnswerLogicTests: QuizLogicTestCase {
    private var ordinary: QuizQuestion { question("comm_000") }
    private var demographic: QuizQuestion { question("demo_000") }

    private func toggle(
        _ value: Int,
        _ current: QuizAnswerRecord?,
        question: QuizQuestion? = nil,
        passes: Int = 3
    ) -> QuizAnswerRecord? {
        QuizAnswerLogic.togglingMulti(value, in: current, question: question ?? ordinary, passesRemaining: passes)
    }

    // MARK: Single-select

    func testFirstSingleAnswerSetsTheIdealAnswerToTheSameOption() {
        let result = QuizAnswerLogic.selectingSingle(2, in: nil)
        XCTAssertEqual(result, rec(answer: 2, preferred: [2]))
        XCTAssertTrue(result.hasAnswer)
    }

    func testChangingASingleAnswerMovesAnIdealAnswerThatWasOnlyMirroringIt() {
        let first = QuizAnswerLogic.selectingSingle(2, in: nil)
        let second = QuizAnswerLogic.selectingSingle(0, in: first)
        XCTAssertEqual(second.answer, 0)
        XCTAssertEqual(second.preferredAnswers, [0])
    }

    func testChangingASingleAnswerKeepsAChosenIdealAnswerAndImportance() {
        let chosen = rec(answer: 2, preferred: [0, 1], importance: .mandatory, dealbreaker: true)
        let result = QuizAnswerLogic.selectingSingle(3, in: chosen)
        XCTAssertEqual(result.answer, 3)
        XCTAssertEqual(result.preferredAnswers, [0, 1], "a separately chosen ideal answer must survive")
        XCTAssertEqual(result.importance, QuizImportance.mandatory.rawValue, "importance must survive")
        XCTAssertTrue(result.dealbreaker, "the dealbreaker flag must survive")
    }

    func testTappingTheSameSingleAnswerAgainChangesNothing() {
        let chosen = rec(answer: 2, preferred: [0, 1], importance: .very, dealbreaker: true)
        XCTAssertEqual(QuizAnswerLogic.selectingSingle(2, in: chosen), chosen)
    }

    func testSingleAnswerOverAStoredOneItemArray() {
        // Loaded records hold both shapes for a single answer.
        let loaded = rec(answer: 1, answers: [1], preferred: [1])
        let result = QuizAnswerLogic.selectingSingle(3, in: loaded)
        XCTAssertEqual(result, rec(answer: 3, preferred: [3]))
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: result), [3])
    }

    // MARK: Multi-select

    func testSelectingAndDeselectingOptions() {
        var current = toggle(2, nil)
        XCTAssertEqual(current, rec(answer: 2, answers: [2], preferred: [2]))

        current = toggle(0, current)
        XCTAssertEqual(current?.answers, [0, 2], "stored sorted")
        XCTAssertNil(current?.answer, "several answers are stored as an array only")

        current = toggle(2, current)
        XCTAssertEqual(current?.answers, [0])
        XCTAssertEqual(current?.answer, 0)
    }

    func testIdealAnswerFollowsAMultiSelectAnswerUntilChosenSeparately() {
        var current = toggle(2, nil)
        current = toggle(0, current)
        XCTAssertEqual(current?.preferredAnswers, [0, 2], "ideal answer mirrors every selected option")
        current = toggle(2, current)
        XCTAssertEqual(current?.preferredAnswers, [0], "and drops an option that was deselected")

        let chosen = QuizAnswerLogic.applyingPreference(preferred: [1, 3], importance: .very, to: current)
        current = toggle(2, chosen)
        XCTAssertEqual(current?.answers, [0, 2])
        XCTAssertEqual(current?.preferredAnswers, [1, 3], "a chosen ideal answer is not overwritten")
        XCTAssertEqual(current?.importance, QuizImportance.very.rawValue)
    }

    func testClearingToEmptyLeavesAnUnansweredRecord() {
        var current = toggle(2, nil)
        current = QuizAnswerLogic.togglingDealbreaker(in: current)
        current = toggle(2, current)

        XCTAssertNil(current?.answer)
        XCTAssertNil(current?.answers)
        XCTAssertEqual(current?.hasAnswer, false)
        XCTAssertEqual(current?.preferredAnswers, [], "no ideal answer without an answer")
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: current), [])
    }

    func testAnsweringAgainAfterClearingStartsFresh() {
        var current = toggle(2, nil)
        current = QuizAnswerLogic.applyingPreference(preferred: [0], importance: .somewhat, to: current)
        current = toggle(2, current)
        current = toggle(3, current)
        XCTAssertEqual(current?.answers, [3])
        XCTAssertEqual(current?.preferredAnswers, [3])
    }

    func testEveryOptionCanBeSelectedOnAMultiSelectQuestion() {
        var current: QuizAnswerRecord?
        for option in demographic.options {
            current = toggle(option.value, current, question: demographic, passes: 0)
        }
        XCTAssertEqual(current?.answers, demographic.options.map(\.value).sorted())
    }

    func testTurningMultiSelectOnKeepsTheExistingAnswer() {
        let converted = QuizAnswerLogic.convertingToMulti(rec(answer: 2, preferred: [2]))
        XCTAssertEqual(QuizCatalog.selectedOptionValues(from: converted), [2])
        XCTAssertTrue(converted.hasAnswer)
        let next = toggle(1, converted)
        XCTAssertEqual(next?.answers, [1, 2])
    }

    // MARK: The multi-select limit ("N left")

    func testPassesAreCountedFromOrdinaryQuestionsWithSeveralAnswers() {
        var answers: [String: QuizAnswerRecord] = [
            "demo_000": rec(answers: [0, 1, 2]),
            "comm_000": rec(answers: [0, 1]),
            "comm_001": rec(answer: 1, answers: [1]),
            "comm_002": rec(answer: 3),
        ]
        let questions = QuizCatalog.questions
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesUsed(answers: answers, questions: questions), 1)
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: questions), 2)

        answers["comm_003"] = rec(answers: [0, 1])
        answers["vals_000"] = rec(answers: [0, 1, 2])
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: questions), 0)

        // More than the limit (older data) never shows a negative count.
        answers["vals_001"] = rec(answers: [0, 1])
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: questions), 0)
    }

    func testAPassComesBackWhenAQuestionDropsToOneAnswer() {
        var answers: [String: QuizAnswerRecord] = ["comm_000": rec(answers: [0, 1])]
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: QuizCatalog.questions), 2)
        answers["comm_000"] = toggle(1, answers["comm_000"], passes: 2)
        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: QuizCatalog.questions), 3)
    }

    func testASecondAnswerIsRefusedWhenNoPassesAreLeft() {
        let one = rec(answer: 2, answers: [2], preferred: [2])
        XCTAssertNil(toggle(0, one, passes: 0), "a fourth question cannot become multi-select")
        XCTAssertEqual(toggle(0, one, passes: 1)?.answers, [0, 2])
    }

    func testAtTheLimitExistingMultiSelectAnswersCanStillBeEdited() {
        let two = rec(answers: [0, 2], preferred: [0, 2])
        XCTAssertEqual(toggle(3, two, passes: 0)?.answers, [0, 2, 3], "already using a pass: adding is fine")
        XCTAssertEqual(toggle(0, two, passes: 0)?.answers, [2], "removing is always fine")
        XCTAssertEqual(toggle(1, nil, passes: 0)?.answers, [1], "a first answer never needs a pass")
    }

    func testDemographicQuestionsNeverNeedAPass() {
        let one = rec(answer: 0, answers: [0], preferred: [0])
        XCTAssertEqual(toggle(1, one, question: demographic, passes: 0)?.answers, [0, 1])
        XCTAssertFalse(QuizAnswerLogic.usesMultiSelectPass(demographic, record: rec(answers: [0, 1])))
        XCTAssertTrue(QuizAnswerLogic.usesMultiSelectPass(ordinary, record: rec(answers: [0, 1])))
        XCTAssertFalse(QuizAnswerLogic.usesMultiSelectPass(ordinary, record: rec(answer: 0, answers: [0])))
    }

    /// The limit used to be checked only when multi-select was switched on, so switching it on for
    /// several questions first and adding second answers afterwards went past three.
    func testTheLimitHoldsHoweverManyQuestionsWereSwitchedOnFirst() {
        let ids = ["comm_000", "comm_001", "comm_002", "comm_003", "comm_004"]
        var answers: [String: QuizAnswerRecord] = [:]
        for id in ids { answers[id] = QuizAnswerLogic.convertingToMulti(rec(answer: 0, preferred: [0])) }

        for id in ids {
            let remaining = QuizAnswerLogic.multiSelectPassesRemaining(answers: answers, questions: QuizCatalog.questions)
            if let next = QuizAnswerLogic.togglingMulti(1, in: answers[id], question: question(id), passesRemaining: remaining) {
                answers[id] = next
            }
        }

        XCTAssertEqual(QuizAnswerLogic.multiSelectPassesUsed(answers: answers, questions: QuizCatalog.questions), 3)
        XCTAssertEqual(answers["comm_003"]?.answers, [0])
        XCTAssertEqual(answers["comm_004"]?.answers, [0])
    }

    // MARK: Dealbreaker

    func testDealbreakerTogglesOnAndOff() {
        let answered = rec(answer: 2, preferred: [2], importance: .very)
        let on = QuizAnswerLogic.togglingDealbreaker(in: answered)
        XCTAssertTrue(on.dealbreaker)
        let off = QuizAnswerLogic.togglingDealbreaker(in: on)
        XCTAssertEqual(off, answered, "toggling twice changes nothing else")
    }

    func testDealbreakerSetBeforeAnsweringIsKeptWhenTheAnswerArrives() {
        let pending = QuizAnswerLogic.togglingDealbreaker(in: nil)
        XCTAssertTrue(pending.dealbreaker)
        XCTAssertFalse(pending.hasAnswer, "a dealbreaker alone does not count as an answer")

        let single = QuizAnswerLogic.selectingSingle(1, in: pending)
        XCTAssertEqual(single, rec(answer: 1, preferred: [1], dealbreaker: true))

        let multi = toggle(1, pending)
        XCTAssertEqual(multi, rec(answer: 1, answers: [1], preferred: [1], dealbreaker: true))
    }

    func testDealbreakerOnAnUnansweredQuestionIsNotSaved() {
        let answers: [String: QuizAnswerRecord] = [
            "comm_000": QuizAnswerLogic.togglingDealbreaker(in: nil),
            "comm_001": rec(answer: 1, preferred: [1], dealbreaker: true),
        ]
        let saved = QuizAnswerLogic.recordsForSaving(answers)
        XCTAssertEqual(saved["comm_000"]?.dealbreaker, false)
        XCTAssertEqual(saved["comm_001"], answers["comm_001"])
    }

    // MARK: Ideal answer

    func testIdealAnswerForASingleAnswer() {
        let answered = QuizAnswerLogic.selectingSingle(2, in: nil)
        let result = QuizAnswerLogic.applyingPreference(preferred: [3, 0], importance: .mandatory, to: answered)
        XCTAssertEqual(result, rec(answer: 2, preferred: [0, 3], importance: .mandatory))
    }

    func testIdealAnswerForAMultiSelectAnswer() {
        let answered = toggle(0, toggle(2, nil))
        let result = QuizAnswerLogic.applyingPreference(preferred: [1], importance: .aLittle, to: answered)
        XCTAssertEqual(result?.answers, [0, 2])
        XCTAssertEqual(result?.preferredAnswers, [1])
        XCTAssertEqual(result?.importance, QuizImportance.aLittle.rawValue)
    }

    func testIdealAnswerKeepsTheDealbreakerFlag() {
        let answered = rec(answer: 2, preferred: [2], dealbreaker: true)
        let result = QuizAnswerLogic.applyingPreference(preferred: [0, 1], importance: .very, to: answered)
        XCTAssertEqual(result?.dealbreaker, true)
    }

    func testIdealAnswerNeedsAnAnswerAndAtLeastOneOption() {
        XCTAssertNil(QuizAnswerLogic.applyingPreference(preferred: [1], importance: .very, to: nil))
        XCTAssertNil(QuizAnswerLogic.applyingPreference(
            preferred: [1], importance: .very, to: QuizAnswerLogic.togglingDealbreaker(in: nil)
        ))
        XCTAssertNil(QuizAnswerLogic.applyingPreference(
            preferred: [], importance: .very, to: rec(answer: 2, preferred: [2])
        ))
    }

    func testSettingTheIdealAnswerBackToTheOwnAnswerMakesItFollowAgain() {
        var current: QuizAnswerRecord? = QuizAnswerLogic.selectingSingle(2, in: nil)
        current = QuizAnswerLogic.applyingPreference(preferred: [0], importance: .very, to: current)
        current = QuizAnswerLogic.applyingPreference(preferred: [2], importance: .very, to: current)
        let changed = QuizAnswerLogic.selectingSingle(3, in: current)
        XCTAssertEqual(changed.preferredAnswers, [3])
        XCTAssertEqual(changed.importance, QuizImportance.very.rawValue)
    }

    func testIdealAnswerDefaultIsTheOwnAnswer() {
        XCTAssertEqual(
            QuizAnswerLogic.fillingPreferenceDefault(in: rec(answers: [1, 3])).preferredAnswers, [1, 3]
        )
        XCTAssertEqual(QuizAnswerLogic.fillingPreferenceDefault(in: rec(answer: 2)).preferredAnswers, [2])
        XCTAssertEqual(
            QuizAnswerLogic.fillingPreferenceDefault(in: rec(answer: 2, preferred: [0])).preferredAnswers, [0],
            "a chosen ideal answer is left alone"
        )
        XCTAssertEqual(QuizAnswerLogic.fillingPreferenceDefault(in: rec()).preferredAnswers, [])
    }

    // MARK: Saving

    func testAClearedAnswerIsSavedWithNoIdealAnswerSoItCannotComeBack() {
        // Loading treats a stored ideal answer with no stored answer as the answer. A cleared
        // question must therefore be saved without one.
        let stale = rec(preferred: [1, 2], importance: .very, dealbreaker: true)
        let saved = QuizAnswerLogic.recordsForSaving(["comm_000": stale])
        XCTAssertEqual(saved["comm_000"], rec(preferred: [], importance: .very, dealbreaker: false))
        XCTAssertEqual(saved["comm_000"]?.hasAnswer, false)
    }

    func testAnsweredRecordsAreSavedUnchanged() {
        let answers = fullyAnswered()
        XCTAssertEqual(QuizAnswerLogic.recordsForSaving(answers), answers)
    }
}
