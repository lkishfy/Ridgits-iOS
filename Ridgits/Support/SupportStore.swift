import Foundation

@MainActor
final class SupportStore: ObservableObject {
    @Published private(set) var coaches: [SupportCoach] = []
    @Published private(set) var bookings: [SupportBooking] = []
    @Published private(set) var isLoading = false
    @Published private(set) var loadFailed = false

    @Published private var slotsByCoach: [String: [SupportSlot]] = [:]

    private let service: SupportService
    private var hasLoaded = false

    init(service: SupportService = MockSupportService()) {
        self.service = service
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
            let loaded = try await service.fetchCoaches()
            var slots: [String: [SupportSlot]] = [:]
            for coach in loaded {
                slots[coach.id] = try await service.fetchAvailability(coachId: coach.id)
            }
            coaches = loaded
            slotsByCoach = slots
            hasLoaded = true
        } catch {
            loadFailed = true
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

    func book(_ slot: SupportSlot, with coach: SupportCoach) async throws -> SupportBooking {
        let id = try await service.book(slot: slot)
        let booking = SupportBooking(id: id, coach: coach, slot: slot)
        bookings.append(booking)
        slotsByCoach[coach.id]?.removeAll { $0.id == slot.id }
        return booking
    }

    /// Moves a booking to a new slot with the same coach and frees the old time.
    func reschedule(_ booking: SupportBooking, to slot: SupportSlot) async throws -> SupportBooking {
        try await service.reschedule(bookingId: booking.id, to: slot)
        let moved = SupportBooking(id: booking.id, coach: booking.coach, slot: slot)
        if let index = bookings.firstIndex(where: { $0.id == booking.id }) {
            bookings[index] = moved
        } else {
            bookings.append(moved)
        }
        slotsByCoach[booking.coach.id]?.removeAll { $0.id == slot.id }
        slotsByCoach[booking.coach.id]?.append(booking.slot)
        return moved
    }
}
