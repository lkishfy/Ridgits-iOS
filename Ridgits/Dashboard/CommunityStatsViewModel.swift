import Foundation
import FirebaseAuth
import FirebaseFirestore

struct CommunityQuizStats: Equatable, Codable {
    var totalCompleted: Int = 0
    var completedThisMonth: Int = 0

    static let monthlyDisplayBoost = 16
    private static let cacheKey = "ridgits_community_quiz_stats_cache"

    var displayedCompletedThisMonth: Int {
        completedThisMonth + Self.monthlyDisplayBoost
    }

    var monthlyActivityLabel: String {
        let count = displayedCompletedThisMonth
        let noun = count == 1 ? "quiz" : "quizzes"
        return "\(count.formatted()) \(noun) completed this month"
    }

    var hasLiveData: Bool {
        totalCompleted > 0 || completedThisMonth > 0
    }

    static func loadCached() -> CommunityQuizStats? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let stats = try? JSONDecoder().decode(CommunityQuizStats.self, from: data),
              stats.hasLiveData else {
            return nil
        }
        return stats
    }

    func saveCached() {
        guard hasLiveData,
              let data = try? JSONEncoder().encode(self) else {
            return
        }
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
    }

    static func resolved(firestore stats: CommunityQuizStats) -> CommunityQuizStats {
        guard stats.hasLiveData else {
            return loadCached() ?? stats
        }
        stats.saveCached()
        return stats
    }

    static func bootstrap() -> CommunityQuizStats {
        loadCached() ?? CommunityQuizStats()
    }
}

struct PopularQuestionRating: Equatable {
    let questionText: String
    let upCount: Int
}

struct ArchetypeDistributionEntry: Identifiable, Equatable {
    let name: String
    let count: Int
    var id: String { name }
}

enum QuestionSubmitStatus: Equatable {
    case idle
    case success
    case error
}

@MainActor
final class CommunityStatsViewModel: ObservableObject {
    @Published private(set) var stats = CommunityQuizStats()
    @Published private(set) var isLoading = true
    @Published private(set) var popularCommunityQuestion: PopularQuestionRating?
    @Published private(set) var popularOriginalQuestion: PopularQuestionRating?
    @Published private(set) var archetypeDistribution: [ArchetypeDistributionEntry] = []
    @Published var questionDraft = ""
    @Published private(set) var isSubmittingQuestion = false
    @Published private(set) var questionSubmitStatus: QuestionSubmitStatus = .idle

    private var statsListener: ListenerRegistration?
    private var ratingsListener: ListenerRegistration?
    private var archetypeListener: ListenerRegistration?

    static let communityQuestionCount: Int = {
        QuizCatalog.questions.filter(\.userSubmitted).count
    }()

    func startListening() {
        guard statsListener == nil else { return }
        stats = CommunityQuizStats.bootstrap()
        isLoading = !stats.hasLiveData

        statsListener = RidgitsFirebaseClient.shared.listenCommunityQuizStats { [weak self] stats in
            Task { @MainActor in
                self?.stats = stats
                self?.isLoading = false
            }
        }

        ratingsListener = RidgitsFirebaseClient.shared.listenQuestionRatings { [weak self] community, original in
            Task { @MainActor in
                self?.popularCommunityQuestion = community
                self?.popularOriginalQuestion = original
            }
        }

        archetypeListener = RidgitsFirebaseClient.shared.listenCommunityArchetypeDistribution { [weak self] distribution in
            Task { @MainActor in
                self?.archetypeDistribution = distribution
                    .sorted { $0.value > $1.value }
                    .map { ArchetypeDistributionEntry(name: $0.key, count: $0.value) }
            }
        }
    }

    func stopListening() {
        statsListener?.remove()
        statsListener = nil
        ratingsListener?.remove()
        ratingsListener = nil
        archetypeListener?.remove()
        archetypeListener = nil
    }

    func submitQuestionIdea() async {
        let trimmed = questionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSubmittingQuestion else { return }

        isSubmittingQuestion = true
        questionSubmitStatus = .idle

        do {
            try await RidgitsFirebaseClient.shared.submitQuestionIdea(
                idea: trimmed,
                userId: Auth.auth().currentUser?.uid
            )
            questionDraft = ""
            questionSubmitStatus = .success
            try? await Task.sleep(for: .seconds(3))
            if questionSubmitStatus == .success {
                questionSubmitStatus = .idle
            }
        } catch {
            questionSubmitStatus = .error
        }

        isSubmittingQuestion = false
    }
}
