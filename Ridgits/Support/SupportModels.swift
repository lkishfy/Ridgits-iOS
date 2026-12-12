import SwiftUI

/// One fixed offer for now: a 30-minute, audio-only call.
enum SupportSession {
    static let durationMinutes = 30
    static let priceCents = 5999

    /// Shown until the App Store returns its own price for the call.
    static var priceLabel: String {
        priceCents % 100 == 0 ? "$\(priceCents / 100)" : String(format: "$%d.%02d", priceCents / 100, priceCents % 100)
    }
    static var durationLabel: String { "\(durationMinutes) min" }
}

struct SupportCoach: Identifiable, Hashable, Codable {
    let id: String
    let firstName: String
    /// Short bio shown on the card. Empty hides it.
    var bio: String
    let avatarBackgroundHex: UInt32
    let avatarForegroundHex: UInt32
    /// The coach's own photo, set by the coach in the app. Nil shows their initial.
    var photoURL: String? = nil

    var initial: String { String(firstName.prefix(1)) }
}

/// What a signed-in coach sees: their own card details and the calls booked with them.
struct SupportCoachSchedule {
    var coach: SupportCoach
    var calls: [SupportCoachCall]
    /// The calendar members book into. Until it is connected, members cannot see this consultant.
    var calendar = SupportCalendarStatus()
    /// False while Ridgits has the consultant's card switched off for members.
    var shownToMembers = true
}

struct SupportSlot: Identifiable, Hashable, Codable {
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

enum SupportBookingStatus: String, Hashable, Codable {
    /// On the coach's calendar.
    case confirmed
    /// Paid, but the time fell through (for example the coach canceled). The member picks a new time for free.
    case needsReschedule
}

struct SupportBooking: Identifiable, Hashable, Codable {
    let id: String
    let coach: SupportCoach
    let slot: SupportSlot
    var status: SupportBookingStatus = .confirmed
}

/// A call on a coach's schedule, as the coach sees it.
struct SupportCoachCall: Identifiable, Hashable {
    let id: String
    let memberName: String
    let start: Date
    let end: Date

    var timeLabel: String { start.formatted(date: .omitted, time: .shortened) }
    var dayLabel: String {
        Calendar.current.isDateInToday(start)
            ? "Today"
            : start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    var callTarget: SupportCallTarget {
        SupportCallTarget(
            bookingId: id,
            name: memberName,
            avatarBackgroundHex: 0xE5E5E5,
            avatarForegroundHex: 0x0A0A0A,
            scheduledEnd: end
        )
    }
}

extension SupportBooking {
    var callTarget: SupportCallTarget {
        SupportCallTarget(
            bookingId: id,
            name: coach.firstName,
            avatarBackgroundHex: coach.avatarBackgroundHex,
            avatarForegroundHex: coach.avatarForegroundHex,
            scheduledEnd: slot.end,
            photoURL: coach.photoURL
        )
    }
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

// MARK: - Service

struct SupportCatalog {
    let coaches: [SupportCoach]
    let slotsByCoach: [String: [SupportSlot]]
    /// Calls the member has paid for and not yet booked.
    let callCredits: Int
}

enum SupportError: LocalizedError {
    /// The member has no call credit; a purchase is needed first.
    case creditRequired
    case purchaseCancelled
    case purchaseFailed(String)

    var errorDescription: String? {
        switch self {
        case .creditRequired: return "Buy a call to book this time."
        case .purchaseCancelled: return nil
        case .purchaseFailed(let message): return message
        }
    }
}

/// The backend behind the Support tab. `SupportStore` is the only caller.
protocol SupportService {
    /// True when a booking spends a call credit bought through the App Store.
    var chargesCallCredits: Bool { get }
    func fetchCatalog() async throws -> SupportCatalog
    func fetchBookings(coaches: [SupportCoach]) async throws -> [SupportBooking]
    /// Books the slot with one call credit. Throws `SupportError.creditRequired` when there is none.
    func book(slot: SupportSlot, coach: SupportCoach) async throws -> SupportBooking
    /// Moves a paid booking to another open slot. No charge and no refund.
    func reschedule(_ booking: SupportBooking, to slot: SupportSlot) async throws -> SupportBooking
    /// The signed-in coach's own details and upcoming calls, or nil when the person is not a coach.
    func fetchCoachSchedule() async throws -> SupportCoachSchedule?
    /// Sets the signed-in coach's photo from JPEG data and returns its address.
    func uploadCoachPhoto(jpeg: Data) async throws -> String
    /// Checks a consultant's Calendly token and lists their event types.
    func previewCalendly(token: String) async throws -> SupportCalendlyPreview
    /// Connects the signed-in consultant's Calendly to the chosen event type.
    func connectCalendly(token: String, eventTypeURI: String) async throws -> SupportCalendarStatus
    func disconnectCalendly() async throws -> SupportCalendarStatus
    /// The member's finished calls, newest first.
    func fetchPastCalls() async throws -> [SupportPastCall]
    /// The transcript of one of the signed-in consultant's own calls. Members cannot read transcripts.
    func fetchTranscript(bookingId: String) async throws -> SupportTranscript
    /// Switches the signed-in consultant's bookings on or off and returns the saved state.
    func setTakingBookings(_ takingBookings: Bool) async throws -> Bool
    /// Saves the signed-in consultant's bio and returns it as stored.
    func updateCoachBio(_ bio: String) async throws -> String
    /// The signed-in consultant's document inbox.
    func fetchDocuments() async throws -> [SupportDocumentItem]
    /// Signs a document with the consultant's typed full name and drawn signature (PNG), and returns the refreshed inbox.
    func signDocument(id: String, signedName: String, signaturePNG: Data) async throws -> [SupportDocumentItem]
}

// MARK: - Live service (ridgits-api, Calendly-backed)

struct LiveSupportService: SupportService {
    let chargesCallCredits = true

    func fetchCatalog() async throws -> SupportCatalog {
        let json = try await RidgitsAPIClient.shared.fetchSupportCatalog()
        var coaches: [SupportCoach] = []
        var slots: [String: [SupportSlot]] = [:]
        for item in json["coaches"] as? [[String: Any]] ?? [] {
            guard let id = item["id"] as? String, let firstName = item["firstName"] as? String else { continue }
            coaches.append(SupportCoach(
                id: id,
                firstName: firstName,
                bio: item["bio"] as? String ?? "",
                avatarBackgroundHex: Self.hex(item["avatarBackgroundHex"]) ?? 0xE5E5E5,
                avatarForegroundHex: Self.hex(item["avatarForegroundHex"]) ?? 0x0A0A0A,
                photoURL: item["photoUrl"] as? String
            ))
            slots[id] = (item["slots"] as? [String] ?? [])
                .compactMap(Self.date)
                .map { SupportSlot(coachId: id, start: $0) }
        }
        return SupportCatalog(coaches: coaches, slotsByCoach: slots, callCredits: json["callCredits"] as? Int ?? 0)
    }

    func fetchBookings(coaches: [SupportCoach]) async throws -> [SupportBooking] {
        let json = try await RidgitsAPIClient.shared.fetchSupportBookings()
        return (json["bookings"] as? [[String: Any]] ?? []).compactMap { Self.booking($0, coaches: coaches) }
    }

    func book(slot: SupportSlot, coach: SupportCoach) async throws -> SupportBooking {
        do {
            let json = try await RidgitsAPIClient.shared.createSupportBooking(
                coachId: coach.id,
                startTime: Self.iso(slot.start),
                timezone: TimeZone.current.identifier
            )
            guard let item = json["booking"] as? [String: Any],
                  let booking = Self.booking(item, coaches: [coach]) else { throw RidgitsError.decoding }
            return booking
        } catch let error as RidgitsError where error.code == "SUPPORT_CALL_CREDIT_REQUIRED" {
            throw SupportError.creditRequired
        }
    }

    func reschedule(_ booking: SupportBooking, to slot: SupportSlot) async throws -> SupportBooking {
        let json = try await RidgitsAPIClient.shared.rescheduleSupportBooking(
            id: booking.id,
            startTime: Self.iso(slot.start)
        )
        guard let item = json["booking"] as? [String: Any],
              let moved = Self.booking(item, coaches: [booking.coach]) else { throw RidgitsError.decoding }
        return moved
    }

    func fetchCoachSchedule() async throws -> SupportCoachSchedule? {
        let json = try await RidgitsAPIClient.shared.fetchSupportCoachSchedule()
        guard json["isCoach"] as? Bool == true, let coachId = json["coachId"] as? String else { return nil }
        let calls: [SupportCoachCall] = (json["calls"] as? [[String: Any]] ?? []).compactMap { item in
            guard let id = item["id"] as? String,
                  let start = Self.date(item["startTime"] as? String ?? ""),
                  let end = Self.date(item["endTime"] as? String ?? "") else { return nil }
            return SupportCoachCall(id: id, memberName: item["memberName"] as? String ?? "Member", start: start, end: end)
        }
        let coach = SupportCoach(
            id: coachId,
            firstName: json["firstName"] as? String ?? "Coach",
            bio: json["bio"] as? String ?? "",
            avatarBackgroundHex: Self.hex(json["avatarBackgroundHex"]) ?? 0xE5E5E5,
            avatarForegroundHex: Self.hex(json["avatarForegroundHex"]) ?? 0x0A0A0A,
            photoURL: json["photoUrl"] as? String
        )
        return SupportCoachSchedule(
            coach: coach,
            calls: calls,
            calendar: Self.calendar(json["calendly"] as? [String: Any]),
            shownToMembers: json["shownToMembers"] as? Bool ?? true
        )
    }

    private static func calendar(_ json: [String: Any]?) -> SupportCalendarStatus {
        SupportCalendarStatus(
            connected: json?["connected"] as? Bool ?? false,
            accountEmail: json?["accountEmail"] as? String,
            eventTypeName: json?["eventTypeName"] as? String
        )
    }

    func previewCalendly(token: String) async throws -> SupportCalendlyPreview {
        let json = try await RidgitsAPIClient.shared.connectSupportCoachCalendly(token: token, eventTypeURI: nil)
        let account = json["account"] as? [String: Any] ?? [:]
        let eventTypes: [SupportCalendlyEventType] = (json["eventTypes"] as? [[String: Any]] ?? []).compactMap { item in
            guard let uri = item["uri"] as? String, let name = item["name"] as? String else { return nil }
            return SupportCalendlyEventType(uri: uri, name: name, minutes: Int((item["durationMinutes"] as? Double) ?? 0))
        }
        return SupportCalendlyPreview(
            accountName: account["name"] as? String ?? "",
            accountEmail: account["email"] as? String ?? "",
            expectedMinutes: json["expectedMinutes"] as? Int ?? SupportSession.durationMinutes,
            eventTypes: eventTypes
        )
    }

    func connectCalendly(token: String, eventTypeURI: String) async throws -> SupportCalendarStatus {
        let json = try await RidgitsAPIClient.shared.connectSupportCoachCalendly(token: token, eventTypeURI: eventTypeURI)
        return Self.calendar(json["calendly"] as? [String: Any])
    }

    func disconnectCalendly() async throws -> SupportCalendarStatus {
        let json = try await RidgitsAPIClient.shared.disconnectSupportCoachCalendly()
        return Self.calendar(json["calendly"] as? [String: Any])
    }

    func uploadCoachPhoto(jpeg: Data) async throws -> String {
        let json = try await RidgitsAPIClient.shared.uploadSupportCoachPhoto(imageBase64: jpeg.base64EncodedString())
        guard let url = json["photoUrl"] as? String else { throw RidgitsError.decoding }
        return url
    }

    func setTakingBookings(_ takingBookings: Bool) async throws -> Bool {
        let json = try await RidgitsAPIClient.shared.setSupportCoachTakingBookings(takingBookings)
        return json["shownToMembers"] as? Bool ?? takingBookings
    }

    func fetchPastCalls() async throws -> [SupportPastCall] {
        // Finished calls and their transcripts belong to the consultant side only.
        let json = try await RidgitsAPIClient.shared.fetchSupportCoachSchedule()
        return (json["pastCalls"] as? [[String: Any]] ?? []).compactMap { item in
            guard let id = item["id"] as? String, let start = Self.date(item["startTime"] as? String ?? "") else { return nil }
            return SupportPastCall(
                id: id,
                memberName: item["memberName"] as? String ?? "Member",
                start: start,
                transcript: SupportPastCall.TranscriptState(rawValue: item["transcript"] as? String ?? "") ?? .unavailable
            )
        }
    }

    func fetchTranscript(bookingId: String) async throws -> SupportTranscript {
        let json = try await RidgitsAPIClient.shared.fetchSupportTranscript(bookingId: bookingId)
        let lines = (json["lines"] as? [[String: Any]] ?? []).enumerated().map { index, item in
            SupportTranscript.Line(id: index, speaker: item["speaker"] as? Int ?? 0, text: item["text"] as? String ?? "")
        }
        return SupportTranscript(lines: lines, fullText: json["text"] as? String ?? "")
    }

    func updateCoachBio(_ bio: String) async throws -> String {
        let json = try await RidgitsAPIClient.shared.updateSupportCoachBio(bio)
        return json["bio"] as? String ?? bio
    }

    func fetchDocuments() async throws -> [SupportDocumentItem] {
        Self.documents(try await RidgitsAPIClient.shared.fetchSupportCoachDocuments())
    }

    func signDocument(id: String, signedName: String, signaturePNG: Data) async throws -> [SupportDocumentItem] {
        Self.documents(try await RidgitsAPIClient.shared.signSupportCoachDocument(
            id: id,
            signedName: signedName,
            signatureImageBase64: signaturePNG.base64EncodedString()
        ))
    }

    private static func documents(_ json: [String: Any]) -> [SupportDocumentItem] {
        (json["documents"] as? [[String: Any]] ?? []).compactMap { item in
            guard let id = item["id"] as? String, let title = item["title"] as? String else { return nil }
            return SupportDocumentItem(
                id: id,
                title: title,
                summary: item["summary"] as? String ?? "",
                version: item["version"] as? String ?? "",
                requiresSignature: item["requiresSignature"] as? Bool ?? false,
                acknowledgement: item["acknowledgement"] as? String ?? "",
                fileURL: (item["fileUrl"] as? String).flatMap(URL.init(string:)),
                signedName: item["signedName"] as? String,
                signedAt: (item["signedAt"] as? String).flatMap(date),
                signatureURL: (item["signatureUrl"] as? String).flatMap(URL.init(string:))
            )
        }
    }

    private static func booking(_ item: [String: Any], coaches: [SupportCoach]) -> SupportBooking? {
        guard let id = item["id"] as? String,
              let coachId = item["coachId"] as? String,
              let start = date(item["startTime"] as? String ?? "") else { return nil }
        let status: SupportBookingStatus
        switch item["status"] as? String {
        case "confirmed": status = .confirmed
        case "needs_reschedule": status = .needsReschedule
        default: return nil
        }
        let coach = coaches.first { $0.id == coachId } ?? SupportCoach(
            id: coachId,
            firstName: item["coachFirstName"] as? String ?? "Your coach",
            bio: "",
            avatarBackgroundHex: 0xE5E5E5,
            avatarForegroundHex: 0x0A0A0A
        )
        return SupportBooking(id: id, coach: coach, slot: SupportSlot(coachId: coachId, start: start), status: status)
    }

    private static func hex(_ value: Any?) -> UInt32? {
        guard let text = value as? String else { return nil }
        return UInt32(text.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16)
    }

    private static func date(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    private static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}

// MARK: - Mock service (used while `supportLiveBookingEnabled` is off)

/// Placeholder data: nothing is charged and nothing is saved.
struct MockSupportService: SupportService {
    let chargesCallCredits = false

    func fetchCatalog() async throws -> SupportCatalog {
        let coaches = [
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
        var slots: [String: [SupportSlot]] = [:]
        for coach in coaches { slots[coach.id] = Self.availability(coachId: coach.id) }
        return SupportCatalog(coaches: coaches, slotsByCoach: slots, callCredits: 0)
    }

    func fetchBookings(coaches: [SupportCoach]) async throws -> [SupportBooking] { [] }

    func book(slot: SupportSlot, coach: SupportCoach) async throws -> SupportBooking {
        try await Task.sleep(for: .seconds(1.2))
        return SupportBooking(id: UUID().uuidString, coach: coach, slot: slot)
    }

    func reschedule(_ booking: SupportBooking, to slot: SupportSlot) async throws -> SupportBooking {
        try await Task.sleep(for: .seconds(0.9))
        return SupportBooking(id: booking.id, coach: booking.coach, slot: slot)
    }

    func fetchCoachSchedule() async throws -> SupportCoachSchedule? { nil }

    func updateCoachBio(_ bio: String) async throws -> String { bio }

    func previewCalendly(token: String) async throws -> SupportCalendlyPreview {
        SupportCalendlyPreview(accountName: "", accountEmail: "", expectedMinutes: SupportSession.durationMinutes, eventTypes: [])
    }

    func connectCalendly(token: String, eventTypeURI: String) async throws -> SupportCalendarStatus { SupportCalendarStatus() }

    func disconnectCalendly() async throws -> SupportCalendarStatus { SupportCalendarStatus() }

    func setTakingBookings(_ takingBookings: Bool) async throws -> Bool { takingBookings }

    func fetchPastCalls() async throws -> [SupportPastCall] { [] }

    func fetchTranscript(bookingId: String) async throws -> SupportTranscript {
        SupportTranscript(lines: [], fullText: "")
    }

    func fetchDocuments() async throws -> [SupportDocumentItem] { [] }

    func signDocument(id: String, signedName: String, signaturePNG: Data) async throws -> [SupportDocumentItem] { [] }

    func uploadCoachPhoto(jpeg: Data) async throws -> String {
        throw SupportError.purchaseFailed("Photos can't be changed in sample mode.")
    }

    private static func availability(coachId: String) -> [SupportSlot] {
        let calendar = Calendar.current
        let now = Date()
        let earliest = now.addingTimeInterval(2 * 60 * 60)
        let today = calendar.startOfDay(for: now)

        // Sunday = 1 … Saturday = 7
        let weekdays: Set<Int> = [2, 3, 4, 5]
        let startHours: [Double]
        let leavesGaps: Bool
        if coachId == "tanya" {
            startHours = [10, 10.5, 11, 11.5, 13, 13.5, 14]
            leavesGaps = true
        } else {
            // Jillian: Monday to Thursday, 6pm to 9pm (last call starts 8:30pm).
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
}
