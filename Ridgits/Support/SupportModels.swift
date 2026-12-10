import SwiftUI

/// One fixed offer for now: a 30-minute, audio-only call.
enum SupportSession {
    static let durationMinutes = 30
    static let priceCents = 6400

    static var priceLabel: String { "$\(priceCents / 100)" }
    static var durationLabel: String { "\(durationMinutes) min" }
}

struct SupportCoach: Identifiable, Hashable {
    let id: String
    let firstName: String
    /// Short bio shown on the card. Empty hides it.
    let bio: String
    let avatarBackgroundHex: UInt32
    let avatarForegroundHex: UInt32

    var initial: String { String(firstName.prefix(1)) }
}

struct SupportSlot: Identifiable, Hashable {
    let coachId: String
    let start: Date

    var id: String { "\(coachId)-\(Int(start.timeIntervalSince1970))" }
    var end: Date { start.addingTimeInterval(TimeInterval(SupportSession.durationMinutes * 60)) }

    var timeLabel: String { start.formatted(date: .omitted, time: .shortened) }
    var dayLabel: String { start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) }
}

/// One calendar day of open slots for a coach.
struct SupportDay: Identifiable, Hashable {
    let date: Date
    let slots: [SupportSlot]

    var id: Date { date }
    var weekdayLabel: String { date.formatted(.dateTime.weekday(.abbreviated)) }
    var dayNumberLabel: String { date.formatted(.dateTime.day()) }
    var isToday: Bool { Calendar.current.isDateInToday(date) }
}

struct SupportBooking: Identifiable, Hashable {
    let id: String
    let coach: SupportCoach
    let slot: SupportSlot
}

/// What the booking sheet opens with: a coach, and optionally a time already picked on the card.
struct SupportBookingRequest: Identifiable {
    let coach: SupportCoach
    let slot: SupportSlot?
    /// Set when moving an existing call instead of booking a new one.
    var rescheduling: SupportBooking?

    var id: String {
        if let rescheduling { return "reschedule-\(rescheduling.id)" }
        return slot?.id ?? coach.id
    }
}

// MARK: - Service seam

/// The backend plugs in here. The UI only talks to `SupportStore`, which only talks to this.
protocol SupportService {
    func fetchCoaches() async throws -> [SupportCoach]
    func fetchAvailability(coachId: String) async throws -> [SupportSlot]
    /// Takes payment and reserves the slot. Returns the booking id.
    func book(slot: SupportSlot) async throws -> String
    /// Moves a paid booking to another open slot. No charge and no refund.
    func reschedule(bookingId: String, to slot: SupportSlot) async throws
}

/// Placeholder data so the UI can be built and reviewed before a backend exists.
struct MockSupportService: SupportService {
    func fetchCoaches() async throws -> [SupportCoach] {
        [
            SupportCoach(
                id: "tanya",
                firstName: "Tanya",
                bio: "Tanya has been married for six years and specializes in serious relationships. Book a call when you want something that lasts: working out whether this person is ready to commit, how to ask for more without pushing them away, and what a healthy long-term relationship looks like day to day.",
                avatarBackgroundHex: 0xD8EDDF,
                avatarForegroundHex: 0x1B4332
            ),
            SupportCoach(
                id: "jillian",
                firstName: "Jillian",
                bio: "Jillian is the call to book when you're in the in-between: you're seeing someone, it isn't defined, and you can't tell where you stand. Bring the texts, the mixed signals and the questions you can't ask your friends, and leave with a clear next step.",
                avatarBackgroundHex: 0xFDE8D8,
                avatarForegroundHex: 0x9A3412
            ),
        ]
    }

    func fetchAvailability(coachId: String) async throws -> [SupportSlot] {
        let calendar = Calendar.current
        let now = Date()
        let earliest = now.addingTimeInterval(2 * 60 * 60)
        let today = calendar.startOfDay(for: now)

        // Sunday = 1 … Saturday = 7
        let weekdays: Set<Int>
        let startHours: [Double]
        let leavesGaps: Bool
        if coachId == "tanya" {
            weekdays = [2, 3, 4, 5]
            startHours = [10, 10.5, 11, 11.5, 13, 13.5, 14]
            leavesGaps = true
        } else {
            // Jillian: Monday to Thursday, 6pm to 9pm (last call starts 8:30pm).
            weekdays = [2, 3, 4, 5]
            startHours = [18, 18.5, 19, 19.5, 20, 20.5]
            leavesGaps = false
        }

        var slots: [SupportSlot] = []
        for dayOffset in 0..<14 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today),
                  weekdays.contains(calendar.component(.weekday, from: day)) else { continue }
            for (index, hour) in startHours.enumerated() {
                // Leave gaps so the calendar looks partly booked.
                if leavesGaps, (dayOffset * 5 + index * 3 + 1) % 4 == 0 { continue }
                let start = day.addingTimeInterval(hour * 60 * 60)
                if start > earliest {
                    slots.append(SupportSlot(coachId: coachId, start: start))
                }
            }
        }
        return slots
    }

    func book(slot: SupportSlot) async throws -> String {
        try await Task.sleep(for: .seconds(1.2))
        return UUID().uuidString
    }

    func reschedule(bookingId: String, to slot: SupportSlot) async throws {
        try await Task.sleep(for: .seconds(0.9))
    }
}
