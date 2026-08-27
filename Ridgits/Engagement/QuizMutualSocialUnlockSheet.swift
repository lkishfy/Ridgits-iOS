import SwiftUI

extension Notification.Name {
    static let ridgitsShowSocialUnlock = Notification.Name("ridgitsShowSocialUnlock")
}

struct RidgitsPairSocialUnlock: Equatable {
    let otherUserId: String
    let otherUserName: String
    let otherUserImage: String?
    let otherSocial: RidgitsSocialInfo
    let viewerSocial: RidgitsSocialInfo

    static func fromDictionary(_ data: [String: Any]) -> RidgitsPairSocialUnlock? {
        guard data["unlocked"] as? Bool == true,
              let otherUserId = data["otherUserId"] as? String else { return nil }
        let otherName = (data["otherUserName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let otherImage = (data["otherUserImage"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let otherPlatform = RidgitsSocialPlatform.from(storageValue: data["otherSocialPlatform"] as? String)
        let otherHandle = (data["otherSocialHandle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let viewerPlatform = RidgitsSocialPlatform.from(storageValue: data["viewerSocialPlatform"] as? String)
        let viewerHandle = (data["viewerSocialHandle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return RidgitsPairSocialUnlock(
            otherUserId: otherUserId,
            otherUserName: otherName.isEmpty ? "Someone nearby" : otherName,
            otherUserImage: otherImage?.isEmpty == false ? otherImage : nil,
            otherSocial: RidgitsSocialInfo(platform: otherPlatform, handle: otherHandle),
            viewerSocial: RidgitsSocialInfo(platform: viewerPlatform, handle: viewerHandle)
        )
    }
}

/// Celebration bottom sheet after mutual Ridgit quiz passes — shows both social handles.
struct QuizMutualSocialUnlockSheet: View {
    let otherUserId: String
    let onDismiss: () -> Void

    @State private var unlock: RidgitsPairSocialUnlock?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            sheetDragIndicator

            if isLoading {
                ProgressView()
                    .padding(.top, 40)
                Spacer()
            } else if let unlock {
                unlockContent(unlock)
            } else {
                VStack(spacing: 12) {
                    Text("Couldn't load social info")
                        .font(RidgitsTypography.headline(17))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text(errorMessage ?? "Try again from their profile.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .multilineTextAlignment(.center)
                    RidgitsPrimaryButton(title: "Done", action: onDismiss)
                }
                .padding(24)
                Spacer()
            }
        }
        .background(RidgitsColors.feedBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .task(id: otherUserId) {
            await load()
        }
    }

    @ViewBuilder
    private func unlockContent(_ unlock: RidgitsPairSocialUnlock) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                HStack {
                    Spacer()
                    Button("Done", action: onDismiss)
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }

                VStack(spacing: 8) {
                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x7C3AED))
                    Text("You're connected!")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("You both passed each other's Ridgit quiz. Here's each other's social info.")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)

                socialPartyCard(
                    title: unlock.otherUserName,
                    imageURL: unlock.otherUserImage,
                    social: unlock.otherSocial,
                    isViewer: false
                )

                socialPartyCard(
                    title: "You",
                    imageURL: nil,
                    social: unlock.viewerSocial,
                    isViewer: true
                )

                RidgitsPrimaryButton(title: "Done", action: onDismiss)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private func socialPartyCard(
        title: String,
        imageURL: String?,
        social: RidgitsSocialInfo,
        isViewer: Bool
    ) -> some View {
        RidgitsCard {
            VStack(spacing: 12) {
                if !isViewer {
                    RidgitsCachedProfileImage(remoteURL: imageURL) {
                        RidgitsColors.border
                    }
                    .frame(width: 72, height: 72)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(RidgitsColors.border, lineWidth: 1))
                }

                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(RidgitsColors.textHeadline)

                if social.isEmpty {
                    Text("No handle saved yet")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textMuted)
                } else {
                    Text(social.displayText)
                        .font(RidgitsTypography.headline(17))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.center)

                    if let url = socialExternalURL(for: social) {
                        Link(destination: url) {
                            Text("Open in \(social.platform?.displayName ?? "app")")
                                .font(RidgitsTypography.label(13))
                                .foregroundStyle(RidgitsColors.textHeadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    private var sheetDragIndicator: some View {
        Capsule()
            .fill(RidgitsColors.textMuted.opacity(0.35))
            .frame(width: 36, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
    }

    @MainActor
    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            unlock = try await RidgitsAPIClient.shared.fetchPairSocialUnlock(for: otherUserId)
            if unlock == nil {
                errorMessage = "Social unlock isn't available yet."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func socialExternalURL(for social: RidgitsSocialInfo) -> URL? {
        let handle = social.handle.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
        guard !handle.isEmpty else { return nil }
        switch social.platform {
        case .instagram:
            return URL(string: "https://instagram.com/\(handle)")
        case .tiktok:
            return URL(string: "https://tiktok.com/@\(handle)")
        case .none:
            return nil
        }
    }
}
