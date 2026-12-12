import SwiftUI

/// Pick a day and time with one coach. Books and charges a new call, or, when
/// `rescheduling` is set, moves that existing call to the new time at no charge.
struct SupportBookingSheet: View {
    let coach: SupportCoach
    let initialSlot: SupportSlot?
    var rescheduling: SupportBooking?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SupportStore

    @State private var selectedDayID: Date?
    @State private var selectedSlot: SupportSlot?
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var confirmed: SupportBooking?
    /// A new booking needs this ticked. Rescheduling doesn't ask again.
    @State private var acceptedTerms = false

    private var isRescheduling: Bool { rescheduling != nil }

    private var days: [SupportDay] { store.days(for: coach) }

    private var selectedDay: SupportDay? {
        days.first { $0.id == selectedDayID } ?? days.first
    }

    private var title: String {
        if confirmed != nil { return isRescheduling ? "Rescheduled" : "Booked" }
        if rescheduling?.status == .needsReschedule { return "Pick a new time" }
        return isRescheduling ? "Reschedule call" : "Book a call"
    }

    var body: some View {
        NavigationStack {
            Group {
                if let confirmed {
                    confirmation(confirmed)
                } else {
                    picker
                }
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .disabled(isSubmitting)
                }
            }
        }
        .interactiveDismissDisabled(isSubmitting)
        .onAppear {
            guard selectedSlot == nil, let initialSlot else { return }
            selectedSlot = initialSlot
            selectedDayID = Calendar.current.startOfDay(for: initialSlot.start)
        }
    }

    // MARK: Picker

    private var picker: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        SupportCoachAvatar(coach: coach, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coach.firstName)
                                .font(RidgitsTypography.headline(18))
                                .foregroundStyle(RidgitsColors.textHeadline)
                            Text("\(SupportSession.durationLabel) audio call")
                                .font(RidgitsTypography.body(13))
                                .foregroundStyle(RidgitsColors.textSecondary)
                        }
                    }

                    if let rescheduling, rescheduling.status == .confirmed {
                        currentTimeNotice(rescheduling)
                    }

                    if let selectedDay {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(isRescheduling ? "New day" : "Day")
                                .font(RidgitsTypography.label(13))
                                .foregroundStyle(RidgitsColors.textHeadline)
                            SupportDayStrip(days: days, selectedDayID: selectedDay.id) { day in
                                selectedDayID = day.id
                                if let selectedSlot,
                                   !day.slots.contains(where: { $0.id == selectedSlot.id }) {
                                    self.selectedSlot = nil
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(isRescheduling ? "New time" : "Time")
                                    .font(RidgitsTypography.label(13))
                                    .foregroundStyle(RidgitsColors.textHeadline)
                                Spacer()
                                Text(TimeZone.current.localizedName(for: .shortGeneric, locale: .current) ?? "Your local time")
                                    .font(RidgitsTypography.caption(12))
                                    .foregroundStyle(RidgitsColors.textMuted)
                            }
                            SupportTimeGrid(
                                slots: selectedDay.slots,
                                selectedSlotID: selectedSlot?.id
                            ) { slot in
                                selectedSlot = slot
                                errorMessage = nil
                            }
                        }
                    } else {
                        Text("\(coach.firstName) has no open times in the next two weeks.")
                            .font(RidgitsTypography.body(14))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }

                    if let selectedSlot {
                        summary(for: selectedSlot)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }

            submitBar
        }
    }

    private func currentTimeNotice(_ booking: SupportBooking) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "calendar")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(RidgitsColors.textSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Currently booked")
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                Text("\(booking.slot.dayLabel) at \(booking.slot.timeLabel)")
                    .font(RidgitsTypography.label(14))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RidgitsColors.contextBar)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                .stroke(RidgitsColors.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }

    private func summary(for slot: SupportSlot) -> some View {
        RidgitsCard {
            VStack(spacing: 10) {
                summaryRow("Call with", coach.firstName)
                if let rescheduling, rescheduling.status == .confirmed {
                    summaryRow("Was", "\(rescheduling.slot.dayLabel), \(rescheduling.slot.timeLabel)")
                    summaryRow("Moves to", "\(slot.dayLabel), \(slot.timeLabel)")
                } else {
                    summaryRow("When", "\(slot.dayLabel), \(slot.timeLabel)")
                }
                summaryRow("Length", "\(SupportSession.durationMinutes) minutes, audio only")
                RidgitsSectionDivider()
                HStack {
                    Text(isRescheduling || store.bookingUsesExistingCredit ? "Due now" : "Total")
                        .font(RidgitsTypography.headline(15))
                    Spacer()
                    Text(isRescheduling || store.bookingUsesExistingCredit ? "Nothing, already paid" : store.priceLabel)
                        .font(RidgitsTypography.headline(15))
                        .monospacedDigit()
                }
                .foregroundStyle(RidgitsColors.textHeadline)
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textHeadline)
                .multilineTextAlignment(.trailing)
        }
    }

    private var submitTitle: String {
        if isRescheduling {
            return selectedSlot == nil ? "Pick a new time" : "Move my call"
        }
        if selectedSlot == nil { return "Pick a time" }
        return store.bookingUsesExistingCredit ? "Book with my paid call" : "Pay \(store.priceLabel) and book"
    }

    /// Everything the member agrees to, in one tickable row. It replaces the old pop-up and footnotes.
    private var termsCheckbox: some View {
        Button {
            acceptedTerms.toggle()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: acceptedTerms ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(acceptedTerms ? RidgitsColors.ctaBlack : RidgitsColors.textMuted)
                VStack(alignment: .leading, spacing: 4) {
                    Text("I understand this is peer support, not therapy or medical, legal or financial advice.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("Calls are recorded and transcribed. No refunds, but rescheduling is free. In a crisis, call or text 988, or call 911.")
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .disabled(isSubmitting)
        .accessibilityAddTraits(acceptedTerms ? [.isButton, .isSelected] : .isButton)
    }

    private var submitBar: some View {
        VStack(spacing: 8) {
            if let errorMessage {
                Text(errorMessage)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.destructive)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !isRescheduling {
                termsCheckbox
                    .padding(.bottom, 4)
            }
            RidgitsPrimaryButton(
                title: submitTitle,
                isLoading: isSubmitting,
                // A new booking goes ahead only once the box is ticked.
                isDisabled: selectedSlot == nil || (!isRescheduling && !acceptedTerms)
            ) {
                submit()
            }
            if isRescheduling {
                Text("Rescheduling is free. Calls can't be refunded.")
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(RidgitsColors.surface)
        .overlay(alignment: .top) { RidgitsFullWidthDivider() }
    }

    private func submit() {
        guard let slot = selectedSlot, !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            do {
                if let rescheduling {
                    confirmed = try await store.reschedule(rescheduling, to: slot)
                } else {
                    confirmed = try await store.book(slot, with: coach)
                }
                RidgitsHaptics.play(.success)
            } catch SupportError.purchaseCancelled {
                // The member backed out of the App Store sheet. Nothing to report.
            } catch {
                RidgitsHaptics.play(.error)
                selectedSlot = nil
                errorMessage = failureMessage(for: error)
            }
            isSubmitting = false
        }
    }

    /// The server's own wording when it has one (for example "That time was just taken"),
    /// otherwise a plain statement of what did and did not happen.
    private func failureMessage(for error: Error) -> String {
        if let supportError = error as? SupportError, let message = supportError.errorDescription {
            return message
        }
        if let ridgitsError = error as? RidgitsError, ridgitsError.code != nil,
           let message = ridgitsError.errorDescription {
            return message
        }
        if let rescheduling, rescheduling.status == .confirmed {
            return "Your call wasn't moved. It's still on \(rescheduling.slot.dayLabel) at \(rescheduling.slot.timeLabel). Try again."
        }
        return "Your call wasn't booked. If you paid, the call is saved on your account, so pick a time to use it."
    }

    // MARK: Confirmation

    private func confirmation(_ booking: SupportBooking) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            VStack(spacing: 18) {
                ZStack(alignment: .bottomTrailing) {
                    SupportCoachAvatar(coach: booking.coach, size: 84)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(RidgitsColors.forestGreen)
                        .background(Circle().fill(RidgitsColors.feedBackground))
                        .offset(x: 4, y: 4)
                }

                VStack(spacing: 6) {
                    Text(isRescheduling
                        ? "Your call with \(booking.coach.firstName) is moved"
                        : "You're booked with \(booking.coach.firstName)")
                        .font(RidgitsTypography.headline(22))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.center)
                    Text("\(booking.slot.dayLabel) at \(booking.slot.timeLabel)")
                        .font(RidgitsTypography.body(16))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }

                Text("Open the Support tab at your call time and tap Join call. If you need a different time, tap Reschedule there. Calls can't be refunded.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)

            Spacer(minLength: 24)

            RidgitsPrimaryButton(title: "Done") { dismiss() }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
