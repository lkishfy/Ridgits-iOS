import Foundation

// The quiz model types, copied word for word from Ridgits/Models/RidgitsModels.swift, which
// cannot be compiled here because it imports Firebase. `ModelCopyTests` fails if any
// declaration below no longer appears verbatim in that file, so this copy cannot drift.

// BEGIN COPY
struct QuizOption: Identifiable, Equatable, Hashable {
    let value: Int
    let label: String
    var id: Int { value }
}

struct QuizQuestion: Identifiable, Equatable {
    let id: String
    let category: String
    let text: String
    let options: [QuizOption]
    let multiSelect: Bool
    let isSpicy: Bool
    let userSubmitted: Bool
}

enum QuizImportance: Int, CaseIterable, Identifiable {
    case irrelevant = 1
    case aLittle = 10
    case somewhat = 50
    case very = 250
    case mandatory = 1000

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .irrelevant: return "Irrelevant"
        case .aLittle: return "A little"
        case .somewhat: return "Somewhat"
        case .very: return "Very"
        case .mandatory: return "Mandatory"
        }
    }

    var subtitle: String {
        switch self {
        case .irrelevant: return "Doesn't matter"
        case .aLittle: return "Nice to have"
        case .somewhat: return "Matters to me"
        case .very: return "Important"
        case .mandatory: return "Must match"
        }
    }
}

struct QuizAnswerRecord: Codable, Equatable {
    var answer: Int?
    var answers: [Int]?
    var preferredAnswers: [Int]
    var importance: Int
    var dealbreaker: Bool
}

struct LoadedQuizProgress: Equatable {
    var answers: [String: QuizAnswerRecord]
    var currentQuestion: Int
    var completed: Bool
    var freePassesRemaining: Int
    var questionsAnswered: Int
}
// END COPY
