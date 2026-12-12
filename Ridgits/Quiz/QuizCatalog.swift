import Foundation

// This file is pure logic (Foundation only) so the command-line tests in
// Tests/QuizLogicTests can compile it directly. Keep SwiftUI and Firebase out of it.

enum QuizMode {
    case onboarding
    case modify
}

enum QuizCatalog {
    private static func resourceURL(named name: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: "json") { return url }
        #if os(macOS)
        // The command-line logic tests point this at Ridgits/Quiz.
        if let directory = ProcessInfo.processInfo.environment["RIDGITS_QUIZ_RESOURCE_DIR"] {
            let url = URL(fileURLWithPath: directory).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        #endif
        return nil
    }

    private static let bundled: QuizBundle? = {
        guard let url = resourceURL(named: "quiz_questions"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(QuizBundle.self, from: data) else {
            return nil
        }
        return bundle
    }()

    private static let spicyBundled: SpicyQuizBundle? = {
        guard let url = resourceURL(named: "quiz_spicy_questions"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(SpicyQuizBundle.self, from: data) else {
            return nil
        }
        return bundle
    }()

    /// The original question list, in the order the web app indexed it. Legacy numeric storage
    /// keys are positions in this list (the server's `QUIZ_QUESTION_IDS` is the same list).
    private static let coreQuestions: [QuizQuestion] =
        bundled?.questions.map { $0.asQuestion } ?? fallbackQuestions

    static let questions: [QuizQuestion] = {
        let existingIDs = Set(coreQuestions.map(\.id))
        let spicy = spicyBundled?.questions
            .map { $0.asQuestion }
            .filter { !existingIDs.contains($0.id) } ?? []
        return coreQuestions + spicy
    }()

    private static let questionsByID: [String: QuizQuestion] =
        Dictionary(questions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    static func question(id: String) -> QuizQuestion? {
        questionsByID[id]
    }

    /// IDs that legacy numeric keys can refer to, by position.
    static var legacyIndexedQuestionIDs: [String] {
        coreQuestions.map(\.id)
    }

    static var spicyQuestionIDs: Set<String> {
        Set(spicyBundled?.questions.map(\.id) ?? [])
    }

    /// Question IDs contributed by the Ridgits community (mirrors web `quizData.js` userSubmitted flags).
    static let communityQuestionIDs: Set<String> = [
        "intim_020",
        "vals_004",
        "vals_014",
        "vals_016",
        "vals_022",
        "vals_023",
        "vals_031",
        "vals_035",
        "vals_036",
        "socl_018",
        "comt_020",
        "vals_037",
        "vals_038",
        "social_024",
        "intm_023",
        "vals_039",
        "vals_041",
        "social_025",
        "comt_025",
        "vals_043",
        "intm_025",
        "comt_021",
        "comt_022",
        "comt_024",
        "socl_022",
        "comt_026",
        "vals_044",
        "comm_020",
        "socl_023",
        "socl_024",
        "vals_045",
        "vals_046",
        "socl_025",
        "comm_021",
        "socl_026"
    ]

    static func isCommunityQuestion(id: String) -> Bool {
        communityQuestionIDs.contains(id)
    }

    static var archetypes: [QuizArchetypeDefinition] {
        bundled?.archetypes ?? []
    }

    static let personalityCategories = [
        "Communication",
        "Intimacy",
        "Values",
        "Social",
        "Commitment",
    ]

    static let minimumAnswersToComplete = 53

    /// Enough personality answers to unlock results / matching (mirrors API threshold).
    static let onboardingSkipThreshold = minimumAnswersToComplete

    static let onboardingQuestionsPerCategory = 10
    static let onboardingPersonalityQuestionCount = onboardingQuestionsPerCategory * personalityCategories.count
    static let onboardingTotalQuestionCount = demographicQuestionIDs.count + onboardingPersonalityQuestionCount
    static let onboardingCommunityQuestionCount = 5

    /// Pinned community questions in onboarding — Communication slot 2 is global question 6 (after 3 demographics).
    static let onboardingCommunityPlacements: [(category: String, slotIndex: Int, questionID: String)] = [
        ("Communication", 2, "comm_020"),
        ("Intimacy", 3, "intim_020"),
        ("Values", 2, "vals_004"),
        ("Social", 5, "socl_018"),
        ("Commitment", 2, "comt_020"),
    ]

    private static var onboardingPinnedCommunityIDs: Set<String> {
        Set(onboardingCommunityPlacements.map(\.questionID))
    }

    static func personalityAnsweredCount(in answers: [String: QuizAnswerRecord]) -> Int {
        answers.filter { key, record in
            guard record.hasAnswer else { return false }
            guard let question = question(id: key) else { return false }
            return question.category != "Demographics"
        }.count
    }

    /// Maps legacy numeric / `legacy_*` Firestore keys to canonical question IDs.
    ///
    /// Mirrors the server's `migrateQuestionKey`: an index is a position in the original
    /// question list only. Questions added later (the spicy set) never had a numeric key, and
    /// an index past the end becomes `legacy_N`, as on the server.
    static func normalizedQuestionId(forStorageKey key: String) -> String {
        let legacyIDs = legacyIndexedQuestionIDs
        if key.hasPrefix("legacy_") {
            let index = Int(key.dropFirst("legacy_".count)) ?? -1
            if index >= 0, index < legacyIDs.count {
                return legacyIDs[index]
            }
            return key
        }
        if let first = key.first, first.isLetter {
            return key
        }
        if let index = Int(key) {
            if index >= 0, index < legacyIDs.count {
                return legacyIDs[index]
            }
            return "legacy_\(index)"
        }
        return key
    }

    static func hasEnoughPersonalityAnswers(in answers: [String: QuizAnswerRecord]) -> Bool {
        personalityAnsweredCount(in: answers) >= minimumAnswersToComplete
    }

    static var personalityQuestionCount: Int {
        questions.filter { $0.category != "Demographics" }.count
    }

    static let demographicQuestionIDs = ["demo_000", "demo_001", "demo_002"]

    static var demographicQuestions: [QuizQuestion] {
        demographicQuestionIDs.compactMap { id in questions.first { $0.id == id } }
    }

    static func selectedOptionValues(from record: QuizAnswerRecord?) -> [Int] {
        guard let record else { return [] }
        if let answers = record.answers, !answers.isEmpty { return answers }
        if let answer = record.answer { return [answer] }
        return []
    }

    static func labels(for values: [Int], in question: QuizQuestion) -> [String] {
        values.compactMap { value in
            question.options.first { $0.value == value }?.label
        }
    }

    /// Segment widths for the category progress bar.
    static func progressSegments(mode: QuizMode) -> [(category: String, count: Int)] {
        personalityCategories.map { category in
            if mode == .onboarding {
                return (category, onboardingQuestionsPerCategory)
            }
            let total = questions.filter { $0.category == category }.count
            return (category, max(total, 1))
        }
    }

    static func index(for questionID: String) -> Int? {
        questions.firstIndex { $0.id == questionID }
    }

    /// The five scoring categories a question can count towards, as the server names them.
    /// Mirrors `getQuestionCategory` in the API's `compatibility.ts`: the ID prefix decides.
    static func scoringCategory(forQuestionID questionId: String) -> String? {
        let id = questionId.hasPrefix("ll_") ? String(questionId.dropFirst(3)) : questionId
        if id.hasPrefix("comm_") || id.hasPrefix("spicy_comm_") { return "communication" }
        if id.hasPrefix("intim_") || id.hasPrefix("intm_") || id.hasPrefix("msg_") || id.hasPrefix("bnd_") {
            return "intimacy"
        }
        if id.hasPrefix("vals_") || id.hasPrefix("spicy_vals_") { return "values" }
        if id.hasPrefix("socl_") || id.hasPrefix("social_") { return "social" }
        if id.hasPrefix("comt_") { return "commitment" }
        return nil
    }

    private static func indicesForOnboardingCategory(
        _ category: String,
        in questions: [QuizQuestion],
        allIndices: [Int]
    ) -> [Int] {
        let categoryIndices = allIndices.filter { questions[$0].category == category }
        let placement = onboardingCommunityPlacements.first { $0.category == category }
        var selected: [Int] = []
        var poolCursor = 0

        for slot in 0..<onboardingQuestionsPerCategory {
            if let placement,
               slot == placement.slotIndex,
               let communityIndex = questions.firstIndex(where: { $0.id == placement.questionID }) {
                selected.append(communityIndex)
                continue
            }

            while poolCursor < categoryIndices.count {
                let candidate = categoryIndices[poolCursor]
                poolCursor += 1
                let candidateID = questions[candidate].id
                if onboardingPinnedCommunityIDs.contains(candidateID) { continue }
                if selected.contains(candidate) { continue }
                selected.append(candidate)
                break
            }
        }

        return selected
    }

    static func buildOrderedIndices(mode: QuizMode) -> [Int] {
        let all = questions.enumerated().map { $0.offset }
        switch mode {
        case .onboarding:
            var ordered: [Int] = []
            ordered.append(contentsOf: all.filter { questions[$0].category == "Demographics" })
            for category in personalityCategories {
                ordered.append(contentsOf: indicesForOnboardingCategory(category, in: questions, allIndices: all))
            }
            return ordered
        case .modify:
            var ordered: [Int] = []
            for category in personalityCategories {
                ordered.append(contentsOf: all.filter { questions[$0].category == category }.prefix(10))
            }
            for category in personalityCategories {
                ordered.append(contentsOf: all.filter { questions[$0].category == category }.dropFirst(10))
            }
            return ordered
        }
    }

    static func categoryCounts(
        in answers: [String: QuizAnswerRecord],
        mode: QuizMode = .modify,
        orderedIndices: [Int]? = nil
    ) -> [String: (answered: Int, total: Int)] {
        var totals: [String: Int] = [:]
        var answered: [String: Int] = [:]

        let scopedQuestions: [QuizQuestion]
        if mode == .onboarding, let orderedIndices {
            scopedQuestions = orderedIndices.map { questions[$0] }.filter { $0.category != "Demographics" }
        } else {
            scopedQuestions = questions.filter { $0.category != "Demographics" }
        }

        for question in scopedQuestions {
            totals[question.category, default: 0] += 1
            if answers[question.id]?.hasAnswer == true {
                answered[question.category, default: 0] += 1
            }
        }

        var result: [String: (answered: Int, total: Int)] = [:]
        for category in personalityCategories {
            let total = mode == .onboarding
                ? onboardingQuestionsPerCategory
                : (totals[category] ?? 0)
            result[category] = (answered[category] ?? 0, total)
        }
        return result
    }

    private static let fallbackQuestions: [QuizQuestion] = [
        QuizQuestion(
            id: "demo_000",
            category: "Demographics",
            text: "What is your gender?",
            options: [
                QuizOption(value: 0, label: "Woman"),
                QuizOption(value: 1, label: "Man"),
            ],
            multiSelect: true,
            isSpicy: false,
            userSubmitted: false
        ),
    ]
}

private struct QuizBundle: Decodable {
    let questions: [QuizQuestionDTO]
    let archetypes: [QuizArchetypeDefinition]
}

private struct SpicyQuizBundle: Decodable {
    let questions: [QuizQuestionDTO]
}

private struct QuizQuestionDTO: Decodable {
    let id: String
    let category: String
    let text: String
    let multiSelect: Bool?
    let isSpicy: Bool?
    let userSubmitted: Bool?
    let options: [QuizOptionDTO]

    var asQuestion: QuizQuestion {
        QuizQuestion(
            id: id,
            category: category,
            text: text,
            options: options.map { QuizOption(value: $0.value, label: $0.label) },
            multiSelect: multiSelect ?? false,
            isSpicy: isSpicy ?? false,
            userSubmitted: userSubmitted ?? QuizCatalog.isCommunityQuestion(id: id)
        )
    }
}

private struct QuizOptionDTO: Decodable {
    let value: Int
    let label: String
}

struct QuizArchetypeDefinition: Decodable, Equatable {
    let name: String
    let description: String
    let traits: [String]?
    let ideal_match: String?
    let growth_tip: String?

    var firestorePayload: [String: Any] {
        [
            "name": name,
            "description": description,
            "traits": traits ?? [],
            "ideal_match": ideal_match ?? "",
            "growth_tip": growth_tip ?? "",
        ]
    }
}

extension QuizAnswerRecord {
    var hasAnswer: Bool {
        if let answers, !answers.isEmpty { return true }
        return answer != nil
    }
}

// MARK: - Answer editing rules

/// How one question's stored record changes when the person taps things in the quiz.
/// Pure functions, so they can be tested without the app (see Tests/QuizLogicTests).
enum QuizAnswerLogic {
    /// Ordinary questions that may be answered with more than one option.
    static let multiSelectPassLimit = 3

    private static func emptyRecord() -> QuizAnswerRecord {
        QuizAnswerRecord(
            preferredAnswers: [],
            importance: QuizImportance.somewhat.rawValue,
            dealbreaker: false
        )
    }

    /// True when the ideal answer was never chosen separately: it is empty or it simply mirrors
    /// the person's own answer, so it should keep following that answer.
    static func preferenceFollowsOwnAnswer(_ record: QuizAnswerRecord) -> Bool {
        record.preferredAnswers.isEmpty
            || Set(record.preferredAnswers) == Set(QuizCatalog.selectedOptionValues(from: record))
    }

    /// A question uses one of the multi-select passes once it holds two or more answers.
    /// Questions that are multi-select by design, and demographics, never use a pass.
    static func usesMultiSelectPass(_ question: QuizQuestion, record: QuizAnswerRecord?) -> Bool {
        !question.multiSelect
            && question.category != "Demographics"
            && QuizCatalog.selectedOptionValues(from: record).count > 1
    }

    static func multiSelectPassesUsed(answers: [String: QuizAnswerRecord], questions: [QuizQuestion]) -> Int {
        questions.filter { usesMultiSelectPass($0, record: answers[$0.id]) }.count
    }

    static func multiSelectPassesRemaining(answers: [String: QuizAnswerRecord], questions: [QuizQuestion]) -> Int {
        max(0, multiSelectPassLimit - multiSelectPassesUsed(answers: answers, questions: questions))
    }

    /// Single-select tap: the tapped option becomes the answer. Importance, the dealbreaker flag
    /// and a separately chosen ideal answer are kept.
    static func selectingSingle(_ value: Int, in record: QuizAnswerRecord?) -> QuizAnswerRecord {
        var next = record ?? emptyRecord()
        let followsOwnAnswer = preferenceFollowsOwnAnswer(next)
        next.answer = value
        next.answers = nil
        if followsOwnAnswer {
            next.preferredAnswers = [value]
        }
        return next
    }

    /// Multi-select tap: adds or removes the tapped option.
    ///
    /// Returns nil when the tap is not allowed: adding a second answer to an ordinary question
    /// when no multi-select passes are left. Removing the last option leaves a record with no
    /// answer and no ideal answer, which counts as unanswered everywhere.
    static func togglingMulti(
        _ value: Int,
        in record: QuizAnswerRecord?,
        question: QuizQuestion,
        passesRemaining: Int
    ) -> QuizAnswerRecord? {
        var next = record ?? emptyRecord()
        let followsOwnAnswer = preferenceFollowsOwnAnswer(next)
        var selected = Set(QuizCatalog.selectedOptionValues(from: next))

        if selected.contains(value) {
            selected.remove(value)
        } else {
            let wouldStartUsingPass = !question.multiSelect
                && question.category != "Demographics"
                && selected.count == 1
            if wouldStartUsingPass, passesRemaining <= 0 { return nil }
            selected.insert(value)
        }

        let sorted = selected.sorted()
        next.answers = sorted.isEmpty ? nil : sorted
        next.answer = sorted.count == 1 ? sorted[0] : nil
        if sorted.isEmpty {
            next.preferredAnswers = []
        } else if followsOwnAnswer {
            next.preferredAnswers = sorted
        }
        return next
    }

    /// Turning multi-select on for an ordinary question keeps the current answer as the first pick.
    static func convertingToMulti(_ record: QuizAnswerRecord) -> QuizAnswerRecord {
        var next = record
        if let single = next.answer, (next.answers ?? []).isEmpty {
            next.answers = [single]
        }
        return next
    }

    /// The dealbreaker flag may be set before the question is answered, so it is in place when
    /// the answer is tapped (answering moves straight on to the next question). It only takes
    /// effect, and is only saved, once the question has an answer.
    static func togglingDealbreaker(in record: QuizAnswerRecord?) -> QuizAnswerRecord {
        var next = record ?? emptyRecord()
        next.dealbreaker.toggle()
        return next
    }

    /// Sets the ideal answer and importance. Returns nil for an unanswered question or an empty
    /// choice: an ideal answer only exists alongside the person's own answer.
    static func applyingPreference(
        preferred: Set<Int>,
        importance: QuizImportance,
        to record: QuizAnswerRecord?
    ) -> QuizAnswerRecord? {
        guard var next = record, next.hasAnswer, !preferred.isEmpty else { return nil }
        next.preferredAnswers = preferred.sorted()
        next.importance = importance.rawValue
        return next
    }

    /// The ideal answer to show before the person has chosen one: their own answer.
    static func fillingPreferenceDefault(in record: QuizAnswerRecord) -> QuizAnswerRecord {
        guard record.hasAnswer, record.preferredAnswers.isEmpty else { return record }
        var next = record
        next.preferredAnswers = QuizCatalog.selectedOptionValues(from: record)
        return next
    }

    /// What gets written to storage. A record with no answer keeps its place (so the saved answer
    /// can be cleared) but carries no ideal answer and no dealbreaker: both mean nothing without
    /// an answer, and reading them back would otherwise bring the answer back.
    static func recordsForSaving(_ answers: [String: QuizAnswerRecord]) -> [String: QuizAnswerRecord] {
        answers.mapValues { record in
            guard !record.hasAnswer else { return record }
            var cleared = record
            cleared.answer = nil
            cleared.answers = nil
            cleared.preferredAnswers = []
            cleared.dealbreaker = false
            return cleared
        }
    }
}
