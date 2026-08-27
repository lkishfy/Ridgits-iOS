import Foundation
import FirebaseFirestore

struct RidgitsRidgitPass: Identifiable, Equatable {
    let id: String
    let ridgitId: String
    let ridgitOwnerId: String
    let passerUserId: String
    let passerName: String
    let ridgitTitle: String
    let createdAt: Date?
    let seen: Bool
    let profileVisited: Bool

    var isActionable: Bool {
        !seen || !profileVisited
    }

    static func from(id: String, data: [String: Any]) -> RidgitsRidgitPass? {
        guard let ridgitId = data["ridgitId"] as? String,
              let ridgitOwnerId = data["ridgitOwnerId"] as? String,
              let passerUserId = data["passerUserId"] as? String else { return nil }
        return RidgitsRidgitPass(
            id: id,
            ridgitId: ridgitId,
            ridgitOwnerId: ridgitOwnerId,
            passerUserId: passerUserId,
            passerName: data["passerName"] as? String ?? "Someone nearby",
            ridgitTitle: data["ridgitTitle"] as? String ?? "Ridgit quiz",
            createdAt: (data["createdAt"] as? Timestamp)?.ridgitsDate,
            seen: data["seen"] as? Bool ?? false,
            profileVisited: data["profileVisited"] as? Bool ?? false
        )
    }
}

struct RidgitsPoke: Identifiable, Equatable {
    let id: String
    let fromUserId: String
    let toUserId: String
    let fromName: String
    let toName: String
    let createdAt: Date?
    let seen: Bool
    let profileVisited: Bool

    var isActionable: Bool {
        !seen || !profileVisited
    }

    static func from(id: String, data: [String: Any]) -> RidgitsPoke? {
        guard let fromUserId = data["fromUserId"] as? String,
              let toUserId = data["toUserId"] as? String else { return nil }
        return RidgitsPoke(
            id: id,
            fromUserId: fromUserId,
            toUserId: toUserId,
            fromName: data["fromName"] as? String ?? "Someone nearby",
            toName: data["toName"] as? String ?? "Someone nearby",
            createdAt: (data["createdAt"] as? Timestamp)?.ridgitsDate,
            seen: data["seen"] as? Bool ?? false,
            profileVisited: data["profileVisited"] as? Bool ?? false
        )
    }
}

@MainActor
final class RidgitsPokeInbox: ObservableObject {
    @Published private(set) var receivedPokes: [RidgitsPoke] = []
    @Published private(set) var sentPokes: [RidgitsPoke] = []
    @Published private(set) var sentPokeIdsByUser: [String: String] = [:]
    @Published private(set) var receivedRidgitPasses: [RidgitsRidgitPass] = []

    var unseenCount: Int {
        receivedPokes.filter(\.isActionable).count
            + receivedRidgitPasses.filter(\.isActionable).count
    }

    /// Received pokes, newest first (for Messages inbox).
    var receivedPokesSorted: [RidgitsPoke] {
        receivedPokes.sorted {
            ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast)
        }
    }

    /// Unseen / not-yet-visited pokes (badge + priority inbox rows).
    var actionableReceivedPokes: [RidgitsPoke] {
        receivedPokesSorted.filter(\.isActionable)
    }

    /// Sent pokes, newest first.
    var sentPokesSorted: [RidgitsPoke] {
        sentPokes.sorted {
            ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast)
        }
    }

    /// Ridgit passes on your quizzes, newest first.
    var receivedRidgitPassesSorted: [RidgitsRidgitPass] {
        receivedRidgitPasses.sorted {
            ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast)
        }
    }

    var actionableRidgitPasses: [RidgitsRidgitPass] {
        receivedRidgitPassesSorted.filter(\.isActionable)
    }

    private var receivedListener: ListenerRegistration?
    private var sentListener: ListenerRegistration?
    private var ridgitPassListener: ListenerRegistration?

    func startListening(userId: String) {
        stopListening()
        let db = Firestore.firestore()

        receivedListener = db.collection("pokes")
            .whereField("toUserId", isEqualTo: userId)
            .addSnapshotListener { [weak self] snapshot, _ in
                guard let self else { return }
                Task { @MainActor in
                    self.receivedPokes = snapshot?.documents.compactMap {
                        RidgitsPoke.from(id: $0.documentID, data: $0.data())
                    } ?? []
                }
            }

        sentListener = db.collection("pokes")
            .whereField("fromUserId", isEqualTo: userId)
            .addSnapshotListener { [weak self] snapshot, _ in
                guard let self else { return }
                Task { @MainActor in
                    let docs = snapshot?.documents ?? []
                    self.sentPokes = docs.compactMap {
                        RidgitsPoke.from(id: $0.documentID, data: $0.data())
                    }
                    var map: [String: String] = [:]
                    docs.forEach { doc in
                        if let toUserId = doc.data()["toUserId"] as? String {
                            map[toUserId] = doc.documentID
                        }
                    }
                    self.sentPokeIdsByUser = map
                }
            }

        ridgitPassListener = db.collection("ridgitPasses")
            .whereField("ridgitOwnerId", isEqualTo: userId)
            .addSnapshotListener { [weak self] snapshot, _ in
                guard let self else { return }
                Task { @MainActor in
                    self.receivedRidgitPasses = snapshot?.documents.compactMap {
                        RidgitsRidgitPass.from(id: $0.documentID, data: $0.data())
                    } ?? []
                }
            }
    }

    func stopListening() {
        receivedListener?.remove()
        sentListener?.remove()
        ridgitPassListener?.remove()
        receivedListener = nil
        sentListener = nil
        ridgitPassListener = nil
        receivedPokes = []
        sentPokes = []
        sentPokeIdsByUser = [:]
        receivedRidgitPasses = []
    }
}
