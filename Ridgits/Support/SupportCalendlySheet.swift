import SwiftUI
import UIKit

/// Whether a consultant's calendar is connected, and to what.
struct SupportCalendarStatus: Hashable {
    var connected = false
    var accountEmail: String?
    var eventTypeName: String?
}

struct SupportCalendlyEventType: Identifiable, Hashable {
    let uri: String
    let name: String
    let minutes: Int

    var id: String { uri }
}

struct SupportCalendlyPreview {
    let accountName: String
    let accountEmail: String
    let expectedMinutes: Int
    let eventTypes: [SupportCalendlyEventType]
}

/// Lets a consultant connect the Calendly calendar members book into.
struct SupportCalendlySheet: View {
    let status: SupportCalendarStatus

    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var token = ""
    @State private var preview: SupportCalendlyPreview?
    @State private var selectedEventType: SupportCalendlyEventType?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var showForm = false
    @State private var confirmDisconnect = false

    private var showsForm: Bool { showForm || !status.connected }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if status.connected, !showForm {
                        connectedSummary
                    }
                    if showsForm {
                        steps
                        tokenField
                        if let preview {
                            eventTypePicker(preview)
                        }
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.destructive)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Calendar")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .disabled(isWorking)
                }
            }
            .alert("Disconnect your calendar?", isPresented: $confirmDisconnect) {
                Button("Disconnect", role: .destructive) { disconnect() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Members won't be able to book you until you connect again. Calls already booked stay on your calendar.")
            }
        }
    }

    private var connectedSummary: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(RidgitsColors.forestGreen)
                    Text("Calendly is connected")
                        .font(RidgitsTypography.headline(16))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                if let email = status.accountEmail {
                    Text("Account: \(email)")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                if let name = status.eventTypeName {
                    Text("Members book: \(name)")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                Text("Your open times come from this Calendly event type. Change your hours in Calendly and they update here.")
                    .font(RidgitsTypography.body(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                RidgitsSecondaryButton(title: "Connect a different account") { showForm = true }
                RidgitsSquareButton(title: "DISCONNECT", style: .ghost) { confirmDisconnect = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect your Calendly")
                .font(RidgitsTypography.headline(18))
                .foregroundStyle(RidgitsColors.textHeadline)
            Text("Members book straight into your Calendly, so your open times are always your real availability.")
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            step(1, "In Calendly, create a 30-minute event type and set the hours you want to take calls.")
            step(2, "In Calendly, open Integrations & apps, then API and webhooks, and create a personal access token. Tick every permission it offers.")
            step(3, "Copy the token and paste it below.")
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number).")
                .font(RidgitsTypography.label(14))
                .foregroundStyle(RidgitsColors.textHeadline)
            Text(text)
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tokenField: some View {
        VStack(alignment: .leading, spacing: 8) {
            RidgitsFormStyle.fieldLabel("Calendly personal access token", required: true)
            HStack(spacing: 8) {
                SecureField("Paste your token", text: $token)
                    .font(RidgitsTypography.body(13))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RidgitsColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: RidgitsRadius.md)
                            .stroke(RidgitsColors.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                Button("Paste") {
                    if let pasted = UIPasteboard.general.string {
                        token = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .font(RidgitsTypography.label(13))
                .foregroundStyle(RidgitsColors.primaryBlue)
            }
            Text("Ridgits stores it encrypted and uses it only to read your open times and add booked calls.")
                .font(RidgitsTypography.caption(12))
                .foregroundStyle(RidgitsColors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if preview == nil {
                RidgitsPrimaryButton(title: "Find my event types", isLoading: isWorking, isDisabled: token.count < 20) {
                    findEventTypes()
                }
            }
        }
        .onChange(of: token) { _, _ in
            preview = nil
            selectedEventType = nil
        }
    }

    private func eventTypePicker(_ preview: SupportCalendlyPreview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Signed in to Calendly as \(preview.accountEmail)")
                .font(RidgitsTypography.body(13))
                .foregroundStyle(RidgitsColors.textSecondary)

            RidgitsFormStyle.fieldLabel("Which event type should members book?", required: true)

            if preview.eventTypes.isEmpty {
                Text("No active event types were found. Create a \(preview.expectedMinutes)-minute one in Calendly, then try again.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }
            ForEach(preview.eventTypes) { eventType in
                let fits = eventType.minutes == preview.expectedMinutes
                let isSelected = selectedEventType == eventType
                Button {
                    selectedEventType = eventType
                    errorMessage = nil
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.textMuted)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(eventType.name)
                                .font(RidgitsTypography.label(14))
                                .foregroundStyle(fits ? RidgitsColors.textHeadline : RidgitsColors.textMuted)
                            Text(fits ? "\(eventType.minutes) minutes" : "\(eventType.minutes) minutes · calls are \(preview.expectedMinutes) minutes")
                                .font(RidgitsTypography.caption(12))
                                .foregroundStyle(RidgitsColors.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RidgitsColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: RidgitsRadius.md)
                            .stroke(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle(feedback: .selection))
                .disabled(!fits)
            }

            RidgitsPrimaryButton(title: "Connect", isLoading: isWorking, isDisabled: selectedEventType == nil) {
                connect()
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        Task {
            do {
                try await work()
            } catch {
                RidgitsHaptics.play(.error)
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "That didn't work. Check your connection and try again."
            }
            isWorking = false
        }
    }

    private func findEventTypes() {
        run {
            let found = try await store.previewCalendly(token: token)
            preview = found
            let fitting = found.eventTypes.filter { $0.minutes == found.expectedMinutes }
            selectedEventType = fitting.count == 1 ? fitting.first : nil
        }
    }

    private func connect() {
        guard let eventType = selectedEventType else { return }
        run {
            try await store.connectCalendly(token: token, eventTypeURI: eventType.uri)
            RidgitsHaptics.play(.success)
            dismiss()
        }
    }

    private func disconnect() {
        run {
            try await store.disconnectCalendly()
            dismiss()
        }
    }
}
