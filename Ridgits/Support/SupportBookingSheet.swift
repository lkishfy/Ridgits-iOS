import SwiftUI

/// Pick a day and time with one coach, review the charge, and book.
struct SupportBookingSheet: View {
    let coach: SupportCoach
    let initialSlot: SupportSlot?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SupportStore

    @State private var selectedDayID: Date?
    @State private var selectedSlot: SupportSlot?
    @State private var isPaying = false
    @State private var errorMessage: String?
    @State private var confirmed: SupportBooking?

    private var days: [SupportDay] { store.days(for: coach) }

    private var selectedDay: SupportDay? {
        days.first { $0.id == selectedDayID } ?? days.first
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
                    Text(confirmed == nil ? "Book a call" : "Booked")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .disabled(isPaying)
                }
            }
        }
        .interactiveDismissDisabled(isPaying)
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
                            Text("\(coach.role) · \(SupportSession.durationLabel) audio call")
                                .font(RidgitsTypography.body(13))
                                .foregroundStyle(RidgitsColors.textSecondary)
                        }
                    }

                    if let selectedDay {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Day")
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
                                Text("Time")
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

            payBar
        }
    }

    private func summary(for slot: SupportSlot) -> some View {
        RidgitsCard {
            VStack(spacing: 10) {
                summaryRow("Call with", coach.firstName)
                summaryRow("When", "\(slot.dayLabel), \(slot.timeLabel)")
                summaryRow("Length", "\(SupportSession.durationMinutes) minutes, audio only")
                RidgitsSectionDivider()
                HStack {
                    Text("Total")
                        .font(RidgitsTypography.headline(15))
                    Spacer()
                    Text(SupportSession.priceLabel)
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

    private var payBar: some View {
        VStack(spacing: 8) {
            if let errorMessage {
                Text(errorMessage)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.destructive)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            RidgitsPrimaryButton(
                title: selectedSlot == nil ? "Pick a time" : "Pay \(SupportSession.priceLabel) and book",
                isLoading: isPaying,
                isDisabled: selectedSlot == nil
            ) {
                pay()
            }
            Text("You're charged when you book.")
                .font(RidgitsTypography.caption(11))
                .foregroundStyle(RidgitsColors.textMuted)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(RidgitsColors.surface)
        .overlay(alignment: .top) { RidgitsFullWidthDivider() }
    }

    private func pay() {
        guard let slot = selectedSlot, !isPaying else { return }
        isPaying = true
        errorMessage = nil
        Task {
            do {
                let booking = try await store.book(slot, with: coach)
                RidgitsHaptics.play(.success)
                confirmed = booking
            } catch {
                RidgitsHaptics.play(.error)
                errorMessage = "Your call wasn't booked and you weren't charged. Try again."
            }
            isPaying = false
        }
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
                    Text("You're booked with \(booking.coach.firstName)")
                        .font(RidgitsTypography.headline(22))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.center)
                    Text("\(booking.slot.dayLabel) at \(booking.slot.timeLabel)")
                        .font(RidgitsTypography.body(16))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }

                Text("Open the Support tab at your call time and tap Join call. The call is audio only and runs for \(SupportSession.durationMinutes) minutes.")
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
