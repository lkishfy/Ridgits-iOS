import Foundation
import UIKit

@MainActor
final class SupportStore: ObservableObject {
    @Published private(set) var coaches: [SupportCoach] = []
    @Published private(set) var bookings: [SupportBooking] = []
    @Published private(set) var isLoading = false
    @Published private(set) var loadFailed = false
    /// Calls the member has paid for and not yet booked.
    @Published private(set) var callCredits = 0
    /// Set when the signed-in person is a coach: their own card details and upcoming calls.
    @Published private(set) var coachSchedule: SupportCoachSchedule?
    /// The member's finished calls, newest first.
    @Published private(set) var pastCalls: [SupportPastCall] = []
    /// The consultant's document inbox. Empty for members.
    @Published private(set) var documents: [SupportDocumentItem] = []

    @Published private var slotsByCoach: [String: [SupportSlot]] = [:]

    private let service: SupportService
    /// True once a load has finished, so an empty list can be told apart from one still loading.
    @Published private(set) var hasLoaded = false
    /// Used to buy a call through the App Store when the member has no credit.
    private weak var ridgitsStore: RidgitsStore?

    init(service: SupportService? = nil) {
        self.service = service
            ?? (RidgitsFeatureFlags.supportLiveBookingEnabled ? LiveSupportService() : MockSupportService())
    }

    func attach(_ ridgitsStore: RidgitsStore) {
        self.ridgitsStore = ridgitsStore
    }

    /// True when booking spends a call credit the member already has, so no payment is needed now.
    var bookingUsesExistingCredit: Bool {
        service.chargesCallCredits && callCredits > 0
    }

    /// The App Store's own price for a call, falling back to the list price before products load.
    var priceLabel: String {
        ridgitsStore?.supportCallProduct?.displayPrice ?? SupportSession.priceLabel
    }

    var upcomingBookings: [SupportBooking] {
        bookings.sorted { $0.slot.start < $1.slot.start }
    }

    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        await load()
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        loadFailed = false
        defer { isLoading = false }
        do {
            let catalog = try await service.fetchCatalog()
            let loadedBookings = try await service.fetchBookings(coaches: catalog.coaches)
            coaches = catalog.coaches
            slotsByCoach = catalog.slotsByCoach
            callCredits = catalog.callCredits
            // Sample data has no server copy of bookings, so keep what was booked this session.
            if service.chargesCallCredits { bookings = loadedBookings }
            hasLoaded = true
            pastCalls = (try? await service.fetchPastCalls()) ?? pastCalls
            // The coach schedule is extra; a failure here must not hide the rest of the tab.
            coachSchedule = (try? await service.fetchCoachSchedule()) ?? coachSchedule
            if coachSchedule != nil { await loadDocuments() }
        } catch {
            loadFailed = coaches.isEmpty
        }
    }

    /// Open slots grouped by day, soonest first. Days with nothing open are left out.
    func days(for coach: SupportCoach) -> [SupportDay] {
        let calendar = Calendar.current
        let open = (slotsByCoach[coach.id] ?? []).filter { $0.start > Date() }
        let grouped = Dictionary(grouping: open) { calendar.startOfDay(for: $0.start) }
        return grouped.keys.sorted().map { day in
            SupportDay(date: day, slots: (grouped[day] ?? []).sorted { $0.start < $1.start })
        }
    }

    /// Books a call, buying one through the App Store first when the member has no credit.
    /// If the time is gone after paying, the credit stays on the account for another time.
    func book(_ slot: SupportSlot, with coach: SupportCoach) async throws -> SupportBooking {
        if service.chargesCallCredits, callCredits < 1 {
            try await purchaseCall()
        }

        let booking: SupportBooking
        do {
            booking = try await service.book(slot: slot, coach: coach)
        } catch SupportError.creditRequired {
            // The balance we had was stale. Buy a call and try once more.
            try await purchaseCall()
            booking = try await service.book(slot: slot, coach: coach)
        } catch {
            await load()
            throw error
        }

        bookings.removeAll { $0.id == booking.id }
        bookings.append(booking)
        slotsByCoach[coach.id]?.removeAll { $0.id == slot.id }
        if service.chargesCallCredits { callCredits = max(0, callCredits - 1) }
        return booking
    }

    /// Moves a booking to a new slot with the same coach and frees the old time.
    func reschedule(_ booking: SupportBooking, to slot: SupportSlot) async throws -> SupportBooking {
        let moved: SupportBooking
        do {
            moved = try await service.reschedule(booking, to: slot)
        } catch {
            await load()
            throw error
        }
        if let index = bookings.firstIndex(where: { $0.id == booking.id }) {
            bookings[index] = moved
        } else {
            bookings.append(moved)
        }
        slotsByCoach[booking.coach.id]?.removeAll { $0.id == slot.id }
        if booking.status == .confirmed {
            slotsByCoach[booking.coach.id]?.append(booking.slot)
        }
        return moved
    }

    func transcript(for call: SupportPastCall) async throws -> SupportTranscript {
        try await service.fetchTranscript(bookingId: call.id)
    }

    func previewCalendly(token: String) async throws -> SupportCalendlyPreview {
        try await service.previewCalendly(token: token.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Connects the consultant's calendar, then reloads so their real open times show.
    func connectCalendly(token: String, eventTypeURI: String) async throws {
        let status = try await service.connectCalendly(
            token: token.trimmingCharacters(in: .whitespacesAndNewlines),
            eventTypeURI: eventTypeURI
        )
        coachSchedule?.calendar = status
        await load()
    }

    func disconnectCalendly() async throws {
        coachSchedule?.calendar = try await service.disconnectCalendly()
        await load()
    }

    /// A consultant switches their own bookings on or off, then reloads so the member side matches.
    func setTakingBookings(_ takingBookings: Bool) async throws {
        coachSchedule?.shownToMembers = try await service.setTakingBookings(takingBookings)
        await load()
    }

    /// A consultant saves the bio members see on their card.
    func setCoachBio(_ bio: String) async throws {
        let saved = try await service.updateCoachBio(bio.trimmingCharacters(in: .whitespacesAndNewlines))
        coachSchedule?.coach.bio = saved
        if let coachId = coachSchedule?.coach.id, let index = coaches.firstIndex(where: { $0.id == coachId }) {
            coaches[index].bio = saved
        }
    }

    /// Required documents the consultant has not signed. They cannot take calls until this is zero.
    var documentsToSign: Int {
        documents.filter(\.needsSignature).count
    }

    func loadDocuments() async {
        if let loaded = try? await service.fetchDocuments() { documents = loaded }
    }

    func signDocument(_ document: SupportDocumentItem, name: String, signaturePNG: Data) async throws {
        documents = try await service.signDocument(id: document.id, signedName: name, signaturePNG: signaturePNG)
    }

    /// A coach sets the photo on their own card. The image is scaled down before it is sent.
    func setCoachPhoto(_ image: UIImage) async throws {
        guard let jpeg = Self.preparedJPEG(from: image) else {
            throw SupportError.purchaseFailed("That photo couldn't be read. Try another one.")
        }
        let url = try await service.uploadCoachPhoto(jpeg: jpeg)
        coachSchedule?.coach.photoURL = url
        if let coachId = coachSchedule?.coach.id, let index = coaches.firstIndex(where: { $0.id == coachId }) {
            coaches[index].photoURL = url
        }
    }

    /// Square-cropped from the centre and at most 800 points across, so uploads stay small.
    private static func preparedJPEG(from image: UIImage) -> Data? {
        let side = min(image.size.width, image.size.height)
        guard side > 0 else { return nil }
        let target = min(side, 800)
        let scale = target / side
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: target, height: target))
        let square = renderer.image { _ in
            let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(
                x: (target - drawSize.width) / 2,
                y: (target - drawSize.height) / 2,
                width: drawSize.width,
                height: drawSize.height
            ))
        }
        return square.jpegData(compressionQuality: 0.85)
    }

    private func purchaseCall() async throws {
        guard let ridgitsStore else {
            throw SupportError.purchaseFailed("Purchases aren't available right now. Try again shortly.")
        }
        if ridgitsStore.supportCallProduct == nil {
            await ridgitsStore.loadProducts()
        }
        guard let product = ridgitsStore.supportCallProduct else {
            throw SupportError.purchaseFailed("Calls can't be purchased right now. Try again shortly.")
        }
        let purchased = await ridgitsStore.purchase(product: product)
        guard purchased else {
            if let message = ridgitsStore.purchaseError, !message.isEmpty {
                throw SupportError.purchaseFailed(message)
            }
            throw SupportError.purchaseCancelled
        }
        callCredits += 1
    }
}
