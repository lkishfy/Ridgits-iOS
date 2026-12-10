import SwiftUI

/// Audio-only call screen for a member or a coach. With live booking on it joins the real
/// call; in sample mode it only acts like one.
struct SupportCallView: View {
    let target: SupportCallTarget

    @Environment(\.dismiss) private var dismiss
    @StateObject private var session = SupportCallSession()

    @State private var now = Date()
    @State private var simulatedSecondsLeft = SupportSession.durationMinutes * 60
    @State private var isPulsing = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var isLive: Bool { RidgitsFeatureFlags.supportLiveBookingEnabled }

    var body: some View {
        ZStack {
            RidgitsColors.charcoal.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Private audio call")
                        .font(RidgitsTypography.label(12))
                }
                .foregroundStyle(.white.opacity(0.55))
                .padding(.top, 16)

                Spacer()

                avatar

                VStack(spacing: 8) {
                    Text(target.name)
                        .font(RidgitsTypography.heroTitle(34))
                        .foregroundStyle(.white)
                    Text(statusText)
                        .font(RidgitsTypography.body(16))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.numericText())
                }
                .padding(.top, 28)

                Spacer()

                if case .failed = session.phase {
                    Button {
                        dismiss()
                    } label: {
                        Text("Close")
                            .font(RidgitsTypography.label(15))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .padding(.bottom, 28)
                } else {
                    controls
                        .padding(.bottom, 28)
                }
            }
            .padding(.horizontal, 24)
        }
        .preferredColorScheme(.dark)
        .task {
            isPulsing = true
            if isLive {
                await session.start(bookingId: target.bookingId)
            } else {
                await session.startSimulated()
            }
        }
        .onChange(of: session.phase) { _, phase in
            switch phase {
            case .connected: RidgitsHaptics.play(.success)
            case .failed: RidgitsHaptics.play(.error)
            default: break
            }
        }
        .onReceive(ticker) { date in
            now = date
            guard !isLive, session.phase == .connected else { return }
            if simulatedSecondsLeft > 0 {
                simulatedSecondsLeft -= 1
            } else {
                endCall()
            }
        }
        .onDisappear {
            Task { await session.end() }
        }
    }

    private var secondsLeft: Int {
        isLive ? max(0, Int(target.scheduledEnd.timeIntervalSince(now))) : simulatedSecondsLeft
    }

    private var statusText: String {
        switch session.phase {
        case .connecting: return "Connecting…"
        case .waiting: return "Waiting for \(target.name) to join…"
        case .connected:
            return secondsLeft > 0 ? "\(Self.clock(secondsLeft)) left" : "Time's up. Wrap up when you're ready."
        case .ended: return "Call ended"
        case .failed(let message): return message
        }
    }

    private var isActive: Bool {
        session.phase == .connected || session.phase == .waiting
    }

    private var avatar: some View {
        ZStack {
            if session.phase == .connecting || isActive {
                ForEach(0..<2, id: \.self) { ring in
                    Circle()
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                        .frame(width: 132, height: 132)
                        .scaleEffect(isPulsing ? 1.55 + CGFloat(ring) * 0.3 : 1)
                        .opacity(isPulsing ? 0 : 1)
                        .animation(
                            .easeOut(duration: 2.2)
                                .repeatForever(autoreverses: false)
                                .delay(Double(ring) * 0.7),
                            value: isPulsing
                        )
                }
            }
            RidgitsCachedProfileImage(remoteURL: target.photoURL) {
                Color(hex: target.avatarBackgroundHex)
                    .overlay(
                        Text(target.initial)
                            .font(.system(size: 56, weight: .semibold))
                            .foregroundStyle(Color(hex: target.avatarForegroundHex))
                    )
            }
            .frame(width: 132, height: 132)
            .clipShape(Circle())
            .accessibilityHidden(true)
        }
        .frame(width: 240, height: 240)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            callControl(
                icon: session.isMuted ? "mic.slash.fill" : "mic.fill",
                label: session.isMuted ? "Unmute" : "Mute",
                isOn: session.isMuted
            ) {
                session.toggleMute()
            }
            .disabled(!isActive)
            .opacity(isActive ? 1 : 0.4)

            Button(action: endCall) {
                VStack(spacing: 8) {
                    Circle()
                        .fill(RidgitsColors.destructive)
                        .frame(width: 72, height: 72)
                        .overlay(
                            Image(systemName: "phone.down.fill")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                    Text("End")
                        .font(RidgitsTypography.label(12))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle(feedback: .medium))
            .accessibilityLabel("End call")

            callControl(
                icon: session.isSpeakerOn ? "speaker.wave.3.fill" : "speaker.wave.1.fill",
                label: "Speaker",
                isOn: session.isSpeakerOn
            ) {
                session.toggleSpeaker()
            }
            .disabled(!isActive)
            .opacity(isActive ? 1 : 0.4)
        }
    }

    private func callControl(
        icon: String,
        label: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Circle()
                    .fill(isOn ? Color.white : Color.white.opacity(0.14))
                    .frame(width: 60, height: 60)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(isOn ? RidgitsColors.charcoal : .white)
                    )
                Text(label)
                    .font(RidgitsTypography.label(12))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(width: 72)
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func endCall() {
        Task {
            await session.end()
            try? await Task.sleep(for: .seconds(0.6))
            dismiss()
        }
    }

    private static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
