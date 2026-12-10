import Foundation
import LiveKit

/// Who is on the other end of a call, and which booking it belongs to.
struct SupportCallTarget: Identifiable, Hashable {
    let bookingId: String
    let name: String
    let avatarBackgroundHex: UInt32
    let avatarForegroundHex: UInt32
    let scheduledEnd: Date
    var photoURL: String? = nil

    var id: String { bookingId }
    var initial: String { String(name.prefix(1)) }
}

/// One live audio call between a member and their coach. The other person is always a real
/// person in the Ridgits app; no AI takes part.
@MainActor
final class SupportCallSession: NSObject, ObservableObject {
    enum Phase: Equatable {
        case connecting
        /// Connected, but the other person has not joined yet.
        case waiting
        case connected
        case ended
        case failed(String)
    }

    @Published private(set) var phase: Phase = .connecting
    @Published private(set) var isMuted = false
    @Published private(set) var isSpeakerOn = false

    private let room = Room()
    private var isLive = false

    /// Joins the booking's private audio room.
    func start(bookingId: String) async {
        isLive = true
        do {
            let pass = try await RidgitsAPIClient.shared.joinSupportCall(bookingId: bookingId)
            guard let url = pass["url"] as? String, let token = pass["token"] as? String else {
                throw RidgitsError.decoding
            }
            // Private call: start on the earpiece, not the loudspeaker.
            AudioManager.shared.audioSession.isSpeakerOutputPreferred = false
            room.add(delegate: self)
            try await room.connect(url: url, token: token)
            try await room.localParticipant.setMicrophone(enabled: true)
            guard phase == .connecting else { return }
            phase = room.remoteParticipants.isEmpty ? .waiting : .connected
        } catch {
            await room.disconnect()
            let message = (error as? RidgitsError)?.errorDescription
            phase = .failed(message ?? "The call couldn't connect. Check your connection and try again.")
        }
    }

    /// Sample mode: acts like a call without connecting anything.
    func startSimulated() async {
        try? await Task.sleep(for: .seconds(2))
        if phase == .connecting { phase = .connected }
    }

    func toggleMute() {
        let muted = !isMuted
        isMuted = muted
        guard isLive else { return }
        Task {
            do {
                try await room.localParticipant.setMicrophone(enabled: !muted)
            } catch {
                isMuted = !muted
            }
        }
    }

    func toggleSpeaker() {
        isSpeakerOn.toggle()
        if isLive {
            AudioManager.shared.audioSession.isSpeakerOutputPreferred = isSpeakerOn
        }
    }

    func end() async {
        guard phase != .ended else { return }
        phase = .ended
        if isLive { await room.disconnect() }
    }
}

extension SupportCallSession: RoomDelegate {
    nonisolated func room(_ room: Room, participantDidConnect participant: RemoteParticipant) {
        Task { @MainActor in
            if phase == .waiting || phase == .connecting { phase = .connected }
        }
    }

    nonisolated func room(_ room: Room, participantDidDisconnect participant: RemoteParticipant) {
        Task { @MainActor in
            if phase == .connected, room.remoteParticipants.isEmpty { phase = .waiting }
        }
    }

    nonisolated func room(_ room: Room, didDisconnectWithError error: LiveKitError?) {
        Task { @MainActor in
            guard phase != .ended else { return }
            if case .failed = phase { return }
            phase = error == nil ? .ended : .failed("The call dropped. Tap Join call to reconnect.")
        }
    }
}
