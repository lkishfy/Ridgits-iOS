import SwiftUI

struct SupportView: View {
    @EnvironmentObject private var store: SupportStore

    @State private var bookingRequest: SupportBookingRequest?
    @State private var activeCall: SupportBooking?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                header

                ForEach(store.upcomingBookings) { booking in
                    SupportUpcomingCallCard(booking: booking) {
                        activeCall = booking
                    }
                }

                if store.coaches.isEmpty {
                    emptyState
                } else {
                    ForEach(store.coaches) { coach in
                        SupportCoachCard(
                            coach: coach,
                            days: store.days(for: coach),
                            onPickSlot: { slot in
                                bookingRequest = SupportBookingRequest(coach: coach, slot: slot)
                            },
                            onSeeAllTimes: {
                                bookingRequest = SupportBookingRequest(coach: coach, slot: nil)
                            }
                        )
                    }

                    Text("Calls are private and audio only. You pay when you book, and the call happens here in the app.")
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .ridgitsTabBarScrollTracking()
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .ridgitsFloatingTabBarPadding()
        }
        .coordinateSpace(name: "ridgitsTabScroll")
        .background(RidgitsColors.feedBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Support")
                    .font(RidgitsTypography.navLabel(15))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
        }
        .task { await store.loadIfNeeded() }
        .sheet(item: $bookingRequest) { request in
            SupportBookingSheet(coach: request.coach, initialSlot: request.slot)
                .environmentObject(store)
        }
        .fullScreenCover(item: $activeCall) { booking in
            SupportCallView(booking: booking)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Situationship Support")
                    .font(RidgitsTypography.headline(24))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Text("Talk it through, one to one, with someone who can help you work out what to do next.")
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                SupportFactPill(icon: "clock", text: SupportSession.durationLabel)
                SupportFactPill(icon: "creditcard", text: "\(SupportSession.priceLabel) per call")
                SupportFactPill(icon: "waveform", text: "Audio only")
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.loadFailed {
            RidgitsCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Couldn't load availability")
                        .font(RidgitsTypography.headline(16))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("Check your connection and try again.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                    RidgitsSecondaryButton(title: "Try again") {
                        Task { await store.load() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ProgressView()
                .tint(RidgitsColors.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        }
    }
}

// MARK: - Coach card

struct SupportCoachCard: View {
    let coach: SupportCoach
    let days: [SupportDay]
    let onPickSlot: (SupportSlot) -> Void
    let onSeeAllTimes: () -> Void

    @State private var selectedDayID: Date?

    private static let maxDaysOnCard = 7
    private static let maxTimesOnCard = 6

    private var cardDays: [SupportDay] { Array(days.prefix(Self.maxDaysOnCard)) }

    private var selectedDay: SupportDay? {
        cardDays.first { $0.id == selectedDayID } ?? cardDays.first
    }

    var body: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    SupportCoachAvatar(coach: coach, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coach.firstName)
                            .font(RidgitsTypography.headline(18))
                            .foregroundStyle(RidgitsColors.textHeadline)
                        Text(coach.role)
                            .font(RidgitsTypography.body(13))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(SupportSession.priceLabel)
                            .font(RidgitsTypography.headline(18))
                            .foregroundStyle(RidgitsColors.textHeadline)
                        Text(SupportSession.durationLabel)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                }

                Text(coach.tagline)
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 8) {
                    Text("How \(coach.firstName) can help")
                        .font(RidgitsTypography.label(13))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    ForEach(coach.helpsWith, id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(RidgitsColors.forestGreen)
                            Text(item)
                                .font(RidgitsTypography.body(14))
                                .foregroundStyle(RidgitsColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                RidgitsSectionDivider()

                availability
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var availability: some View {
        if let selectedDay {
            VStack(alignment: .leading, spacing: 12) {
                Text("Pick a time")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)

                SupportDayStrip(days: cardDays, selectedDayID: selectedDay.id) { day in
                    selectedDayID = day.id
                }

                SupportTimeGrid(
                    slots: Array(selectedDay.slots.prefix(Self.maxTimesOnCard)),
                    selectedSlotID: nil,
                    onSelect: onPickSlot
                )

                Button(action: onSeeAllTimes) {
                    HStack(spacing: 4) {
                        Text("See all times")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        } else {
            Text("\(coach.firstName) has no open times in the next two weeks.")
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textSecondary)
        }
    }
}

// MARK: - Upcoming call

struct SupportUpcomingCallCard: View {
    let booking: SupportBooking
    let onJoin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SupportCoachAvatar(coach: booking.coach, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your call with \(booking.coach.firstName)")
                        .font(RidgitsTypography.headline(16))
                        .foregroundStyle(.white)
                    Text("\(booking.slot.dayLabel) at \(booking.slot.timeLabel)")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }

            Button(action: onJoin) {
                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Join call")
                        .font(RidgitsTypography.label(15))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .foregroundStyle(RidgitsColors.textHeadline)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
            }
            .buttonStyle(RidgitsHapticPrimaryButtonStyle())
        }
        .padding(16)
        .background(RidgitsColors.charcoal)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
    }
}

// MARK: - Shared pieces

struct SupportCoachAvatar: View {
    let coach: SupportCoach
    var size: CGFloat = 48

    var body: some View {
        Circle()
            .fill(Color(hex: coach.avatarBackgroundHex))
            .frame(width: size, height: size)
            .overlay(
                Text(coach.initial)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(Color(hex: coach.avatarForegroundHex))
            )
            .accessibilityHidden(true)
    }
}

struct SupportFactPill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
            Text(text)
                .font(RidgitsTypography.label(12))
                .lineLimit(1)
        }
        .foregroundStyle(RidgitsColors.textHeadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RidgitsColors.surface)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
    }
}

struct SupportDayStrip: View {
    let days: [SupportDay]
    let selectedDayID: Date?
    let onSelect: (SupportDay) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(days) { day in
                    let isSelected = day.id == selectedDayID
                    Button {
                        onSelect(day)
                    } label: {
                        VStack(spacing: 2) {
                            Text(day.isToday ? "Today" : day.weekdayLabel)
                                .font(RidgitsTypography.caption(11))
                                .foregroundStyle(isSelected ? .white.opacity(0.75) : RidgitsColors.textSecondary)
                            Text(day.dayNumberLabel)
                                .font(RidgitsTypography.headline(16))
                                .foregroundStyle(isSelected ? .white : RidgitsColors.textHeadline)
                        }
                        .frame(width: 52, height: 54)
                        .background(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                                .stroke(isSelected ? Color.clear : RidgitsColors.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle(feedback: .selection))
                    .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 1)
            .padding(.horizontal, 1)
        }
    }
}

struct SupportTimeGrid: View {
    let slots: [SupportSlot]
    let selectedSlotID: String?
    let onSelect: (SupportSlot) -> Void

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(slots) { slot in
                let isSelected = slot.id == selectedSlotID
                Button {
                    onSelect(slot)
                } label: {
                    Text(slot.timeLabel)
                        .font(RidgitsTypography.label(14))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? .white : RidgitsColors.textHeadline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                .stroke(isSelected ? Color.clear : RidgitsColors.optionBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle(feedback: .selection))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
