import SwiftUI

struct ReferralQuizGatePresentation: Identifiable {
    let id: Int
    let slot: Int
    let pack: RidgitsArchetypePack
}

struct ReferralQuizGateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var referralStore: RidgitsReferralStore

    let slot: Int
    let pack: RidgitsArchetypePack

    @State private var showShareSheet = false
    @State private var didAutoPresentShare = false

    private var referralsCompleted: Int {
        referralStore.referralProfile?.referralsCompleted ?? 0
    }

    @State private var didCopy = false

    private var remaining: Int { max(slot - referralsCompleted, 0) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                hero

                VStack(alignment: .leading, spacing: 6) {
                    Text(remaining == 1 ? "Invite 1 more friend" : "Invite \(remaining) more friends")
                        .font(RidgitsFont.font(26, .regular))
                        .foregroundStyle(RidgitsTile.ink)
                    Text("It unlocks when they finish their quiz.")
                        .font(RidgitsFont.font(16, .regular))
                        .foregroundStyle(RidgitsTile.dim)
                }
                .padding(.horizontal, 4)

                progressDots

                if let referral = referralStore.referralProfile {
                    codeCard(referral.code)

                    Button {
                        showShareSheet = true
                    } label: {
                        Text("Share my code")
                            .font(RidgitsFont.font(16, .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RidgitsTile.ink, in: Capsule())
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                } else if referralStore.isLoadingReferral {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading your code…")
                            .font(RidgitsFont.font(15, .regular))
                            .foregroundStyle(RidgitsTile.dim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(RidgitsTile.card, in: RoundedRectangle(cornerRadius: RidgitsRadius.xl))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .background(RidgitsTile.page)
        .presentationDragIndicator(.visible)
        .task {
            if referralStore.referralProfile == nil {
                await referralStore.loadReferral()
            }
        }
        .onAppear {
            guard !didAutoPresentShare else { return }
            didAutoPresentShare = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if referralStore.shareReferralMessage() != nil {
                    showShareSheet = true
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let message = referralStore.shareReferralMessage() {
                RidgitsShareSheet(items: [message])
            }
        }
    }

    /// The quiz's own photograph, with its name and a lock over it.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text("Locked")
                    .font(RidgitsFont.font(14, .medium))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.2), in: Capsule())

            Spacer(minLength: 70)

            Text(pack.title)
                .font(RidgitsFont.font(34, .regular))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            if let image = pack.ambientImageName {
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .overlay(Color.black.opacity(0.3))
            } else {
                RidgitsTile.graphite
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
        .accessibilityElement(children: .combine)
    }

    /// One dot per friend this quiz needs; filled for each one who has finished.
    private var progressDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<max(slot, 1), id: \.self) { index in
                Circle()
                    .fill(index < referralsCompleted ? RidgitsTile.ink : RidgitsTile.stone)
                    .frame(width: 12, height: 12)
            }
            Text("\(min(referralsCompleted, slot)) of \(slot)")
                .font(RidgitsFont.font(15, .regular))
                .foregroundStyle(RidgitsTile.dim)
                .padding(.leading, 4)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(min(referralsCompleted, slot)) of \(slot) friends have finished")
    }

    /// The code in dark type on a white card, with Copy beside it.
    private func codeCard(_ code: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your code")
                    .font(RidgitsFont.font(14, .regular))
                    .foregroundStyle(RidgitsTile.dim)
                Text(code)
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .foregroundStyle(RidgitsTile.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Button {
                referralStore.copyReferralCodeToClipboard()
                didCopy = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    didCopy = false
                }
            } label: {
                Text(didCopy ? "Copied" : "Copy")
                    .font(RidgitsFont.font(15, .medium))
                    .foregroundStyle(RidgitsTile.ink)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(RidgitsTile.stone, in: Capsule())
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())
        }
        .padding(18)
        .background(RidgitsTile.card, in: RoundedRectangle(cornerRadius: RidgitsRadius.xl))
    }
}
