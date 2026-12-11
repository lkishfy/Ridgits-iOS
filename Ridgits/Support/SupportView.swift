import PhotosUI
import SwiftUI

struct SupportView: View {
    @EnvironmentObject private var store: SupportStore
    @EnvironmentObject private var ridgitsStore: RidgitsStore

    @State private var bookingRequest: SupportBookingRequest?
    @State private var activeCall: SupportCallTarget?
    @State private var showDocuments = false
    @State private var openTranscript: SupportPastCall?
    /// Consultants can flip between taking calls and using Ridgits as a member.
    @AppStorage("ridgits_support_consultant_mode") private var consultantMode = true

    private var showsConsultantSide: Bool { store.coachSchedule != nil && consultantMode }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                if store.coachSchedule != nil {
                    Picker("Side", selection: $consultantMode) {
                        Text("Consultant").tag(true)
                        Text("Member").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .ridgitsSelectionHaptic(trigger: consultantMode)
                }

                if showsConsultantSide, let schedule = store.coachSchedule {
                    SupportCoachScheduleCard(
                        schedule: schedule,
                        onStart: { call in activeCall = call.callTarget },
                        onOpenDocuments: { showDocuments = true }
                    )

                    if !store.pastCalls.isEmpty {
                        SupportPastCallsSection(calls: store.pastCalls) { call in
                            openTranscript = call
                        }
                    }
                } else {
                    memberSide
                }
            }
            .ridgitsTabBarScrollTracking()
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .ridgitsFloatingTabBarPadding()
        }
        .coordinateSpace(name: "ridgitsTabScroll")
        .background(RidgitsColors.feedBackground)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .task {
            store.attach(ridgitsStore)
            await store.loadIfNeeded()
        }
        .refreshable { await store.load() }
        .sheet(item: $bookingRequest) { request in
            SupportBookingSheet(
                coach: request.coach,
                initialSlot: request.slot,
                rescheduling: request.rescheduling
            )
                .environmentObject(store)
        }
        .sheet(isPresented: $showDocuments) {
            SupportDocumentsView()
                .environmentObject(store)
        }
        .sheet(item: $openTranscript) { call in
            SupportTranscriptView(call: call)
                .environmentObject(store)
        }
        .fullScreenCover(item: $activeCall) { target in
            SupportCallView(target: target)
        }
    }

    /// What every member sees: their own booked calls and the consultants they can book.
    @ViewBuilder
    private var memberSide: some View {
                ForEach(store.upcomingBookings) { booking in
                    SupportUpcomingCallCard(
                        booking: booking,
                        onJoin: { activeCall = booking.callTarget },
                        onReschedule: {
                            bookingRequest = SupportBookingRequest(
                                coach: booking.coach,
                                slot: nil,
                                rescheduling: booking
                            )
                        }
                    )
                }

                if store.coaches.isEmpty {
                    emptyState
                } else {
                    peerSupportNote
                    ForEach(store.coaches) { coach in
                        SupportCoachCard(
                            coach: coach,
                            days: store.days(for: coach),
                            hasPaidCall: store.bookingUsesExistingCredit,
                            onPickSlot: { slot in
                                bookingRequest = SupportBookingRequest(coach: coach, slot: slot)
                            },
                            onSeeAllTimes: {
                                bookingRequest = SupportBookingRequest(coach: coach, slot: nil)
                            }
                        )
                    }
                }
    }

    /// Says what this is before anyone picks a person. The full terms are agreed to at booking.
    private var peerSupportNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(RidgitsColors.ctaBlack, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Peer support")
                    .font(RidgitsTypography.headline(17))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Text("Talk live with a real person about dating and relationships. Not therapy.")
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RidgitsColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
        .accessibilityElement(children: .combine)
    }

    /// Pinned title in the navigation bar's place, left aligned.
    private var header: some View {
        Text("Situationship Support")
            .font(RidgitsTypography.headline(22))
            .foregroundStyle(RidgitsColors.textHeadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(RidgitsColors.feedBackground)
            .accessibilityAddTraits(.isHeader)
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
        } else if store.hasLoaded {
            RidgitsCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No one is taking calls right now")
                        .font(RidgitsTypography.headline(16))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("Consultants will show up here as soon as they have open times. Pull down to check again.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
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
    /// True when the member already holds a call, bought earlier or included with Ultimate.
    var hasPaidCall = false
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
                    Text(coach.firstName)
                        .font(RidgitsTypography.headline(18))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(hasPaidCall ? "Included" : SupportSession.priceLabel)
                            .font(RidgitsTypography.headline(18))
                            .foregroundStyle(RidgitsColors.textHeadline)
                        Text(SupportSession.durationLabel)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                }

                if !coach.bio.isEmpty {
                    Text(coach.bio)
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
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

// MARK: - Coach schedule

/// Shown only to a coach: the calls members have booked with them.
struct SupportCoachScheduleCard: View {
    let schedule: SupportCoachSchedule
    let onStart: (SupportCoachCall) -> Void
    let onOpenDocuments: () -> Void

    @EnvironmentObject private var store: SupportStore
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isUploadingPhoto = false
    @State private var photoError: String?
    @State private var showBioEditor = false
    @State private var showCalendar = false
    @State private var isSavingBookings = false
    @State private var bookingsError: String?

    private var calls: [SupportCoachCall] { schedule.calls }

    var body: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 12) {
                photoRow

                if let photoError {
                    Text(photoError)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                RidgitsSectionDivider()

                bookingsRow

                RidgitsSectionDivider()

                calendarRow

                RidgitsSectionDivider()

                bioRow

                RidgitsSectionDivider()

                documentsRow

                RidgitsSectionDivider()

                Text("Your calls")
                    .font(RidgitsTypography.headline(18))
                    .foregroundStyle(RidgitsColors.textHeadline)

                if mustSign {
                    Text("Read and sign your documents before you can start a call.")
                        .font(RidgitsTypography.body(13))
                        .foregroundStyle(RidgitsColors.pokeOrange)
                }

                if calls.isEmpty {
                    Text("No calls are booked with you yet. New bookings show up here.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                } else {
                    ForEach(Array(calls.enumerated()), id: \.element.id) { index, call in
                        if index > 0 { RidgitsSectionDivider() }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(call.memberName)
                                    .font(RidgitsTypography.label(15))
                                    .foregroundStyle(RidgitsColors.textHeadline)
                                Text("\(call.dayLabel) at \(call.timeLabel)")
                                    .font(RidgitsTypography.body(13))
                                    .foregroundStyle(RidgitsColors.textSecondary)
                            }
                            Spacer(minLength: 8)
                            Button {
                                onStart(call)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "phone.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Start call")
                                        .font(RidgitsTypography.label(13))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(mustSign ? RidgitsColors.textMuted : RidgitsColors.ctaBlack)
                                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                            }
                            .buttonStyle(RidgitsHapticPrimaryButtonStyle())
                            .disabled(mustSign)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: pickedPhoto) { _, item in
            Task { await upload(item) }
        }
        .sheet(isPresented: $showCalendar) {
            SupportCalendlySheet(status: schedule.calendar)
                .environmentObject(store)
        }
        .sheet(isPresented: $showBioEditor) {
            SupportBioEditor(initialBio: schedule.coach.bio)
                .environmentObject(store)
        }
    }

    private var mustSign: Bool { store.documentsToSign > 0 }

    /// The consultant's own switch for whether members can see and book them.
    private var bookingsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { schedule.shownToMembers },
                set: { newValue in setTakingBookings(newValue) }
            )) {
                Text("Take bookings")
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
            .tint(RidgitsColors.forestGreen)
            .disabled(isSavingBookings)

            if let bookingsError {
                Text(bookingsError)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.destructive)
            }
        }
    }

    private func setTakingBookings(_ takingBookings: Bool) {
        guard !isSavingBookings else { return }
        isSavingBookings = true
        bookingsError = nil
        RidgitsHaptics.play(.selection)
        Task {
            do {
                try await store.setTakingBookings(takingBookings)
            } catch {
                RidgitsHaptics.play(.error)
                bookingsError = (error as? LocalizedError)?.errorDescription ?? "That didn't save. Try again."
            }
            isSavingBookings = false
        }
    }

    /// Whether the consultant's calendar is connected, with a way to connect it.
    private var calendarRow: some View {
        let connected = schedule.calendar.connected
        return Button {
            showCalendar = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: connected ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(connected ? RidgitsColors.forestGreen : RidgitsColors.pokeOrange)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Calendar")
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text(calendarLine)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(connected ? RidgitsColors.textSecondary : RidgitsColors.pokeOrange)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Text(connected ? "Manage" : "Connect")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.primaryBlue)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    private var calendarLine: String {
        guard schedule.calendar.connected else {
            return "Connect your Calendly so members can book you."
        }
        let name = schedule.calendar.eventTypeName ?? "Calendly"
        return schedule.shownToMembers
            ? "Connected: \(name). Members can book you."
            : "Connected: \(name). Turn on Take bookings so members can book you."
    }

    /// The consultant's bio as members see it, with a way to edit it.
    private var bioRow: some View {
        Button {
            showBioEditor = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your bio")
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text(schedule.coach.bio.isEmpty ? "Add a short bio so members know who they're booking." : schedule.coach.bio)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Text("Edit")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.primaryBlue)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    /// Opens the document inbox, and flags anything still to sign.
    private var documentsRow: some View {
        Button(action: onOpenDocuments) {
            HStack(spacing: 12) {
                Image(systemName: mustSign ? "signature" : "tray.full")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(mustSign ? RidgitsColors.pokeOrange : RidgitsColors.textSecondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Documents")
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text(mustSign
                        ? "\(store.documentsToSign) to read and sign"
                        : (store.documents.isEmpty ? "Nothing here yet" : "\(store.documents.count) in your inbox"))
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(mustSign ? RidgitsColors.pokeOrange : RidgitsColors.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(RidgitsColors.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    /// The coach's own photo as members see it, with a way to add or change it.
    private var photoRow: some View {
        PhotosPicker(selection: $pickedPhoto, matching: .images) {
            HStack(spacing: 12) {
                SupportCoachAvatar(coach: schedule.coach, size: 56)
                    .overlay {
                        if isUploadingPhoto {
                            Circle().fill(Color.black.opacity(0.35))
                            ProgressView().tint(.white)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(schedule.coach.firstName)
                        .font(RidgitsTypography.headline(18))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text(isUploadingPhoto
                        ? "Uploading…"
                        : (schedule.coach.photoURL == nil ? "Add your photo" : "Change your photo"))
                        .font(RidgitsTypography.label(13))
                        .foregroundStyle(RidgitsColors.primaryBlue)
                    Text("Members see this on your card.")
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .disabled(isUploadingPhoto)
    }

    private func upload(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        isUploadingPhoto = true
        photoError = nil
        defer {
            isUploadingPhoto = false
            pickedPhoto = nil
        }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            photoError = "That photo couldn't be loaded. Try another one."
            return
        }
        do {
            try await store.setCoachPhoto(image)
            RidgitsHaptics.play(.success)
        } catch {
            RidgitsHaptics.play(.error)
            photoError = (error as? LocalizedError)?.errorDescription ?? "Your photo wasn't saved. Try again."
        }
    }
}

/// Lets a consultant write the bio members see on their card.
struct SupportBioEditor: View {
    let initialBio: String

    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var bio = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private static let limit = 600

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Members read this on your card before they book. Say who you are and what you're good to talk to about.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                RidgitsMultilineTextEditor(text: $bio, placeholder: "Your bio", minHeight: 180)

                HStack {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.destructive)
                    }
                    Spacer()
                    Text("\(bio.count)/\(Self.limit)")
                        .font(RidgitsTypography.caption(12))
                        .monospacedDigit()
                        .foregroundStyle(bio.count > Self.limit ? RidgitsColors.destructive : RidgitsColors.textMuted)
                }

                RidgitsPrimaryButton(title: "Save", isLoading: isSaving, isDisabled: bio.count > Self.limit) {
                    save()
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Your bio")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .disabled(isSaving)
                }
            }
        }
        .onAppear { bio = initialBio }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await store.setCoachBio(bio)
                RidgitsHaptics.play(.success)
                dismiss()
            } catch {
                RidgitsHaptics.play(.error)
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Your bio wasn't saved. Try again."
            }
            isSaving = false
        }
    }
}

// MARK: - Upcoming call

struct SupportUpcomingCallCard: View {
    let booking: SupportBooking
    let onJoin: () -> Void
    let onReschedule: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SupportCoachAvatar(coach: booking.coach, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(needsNewTime
                        ? "Your call with \(booking.coach.firstName) needs a new time"
                        : "Your call with \(booking.coach.firstName)")
                        .font(RidgitsTypography.headline(16))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(needsNewTime
                        ? "It's already paid for. Pick a time that works."
                        : "\(booking.slot.dayLabel) at \(booking.slot.timeLabel)")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }

            if needsNewTime {
                solidButton(title: "Pick a new time", icon: "calendar", action: onReschedule)
            } else {
                solidButton(title: "Join call", icon: "phone.fill", action: onJoin)

                Button(action: onReschedule) {
                    Text("Reschedule")
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .overlay(
                            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                .stroke(Color.white.opacity(0.28), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        }
        .padding(16)
        .background(RidgitsColors.charcoal)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
    }

    private var needsNewTime: Bool { booking.status == .needsReschedule }

    private func solidButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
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
}

// MARK: - Shared pieces

struct SupportCoachAvatar: View {
    let coach: SupportCoach
    var size: CGFloat = 48

    var body: some View {
        RidgitsCachedProfileImage(remoteURL: coach.photoURL) {
            Color(hex: coach.avatarBackgroundHex)
                .overlay(
                    Text(coach.initial)
                        .font(RidgitsFont.font(size * 0.42, .semibold))
                        .foregroundStyle(Color(hex: coach.avatarForegroundHex))
                )
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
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
