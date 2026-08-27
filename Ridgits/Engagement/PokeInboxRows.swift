import SwiftUI

struct PokeInboxRow: View {
    let poke: RidgitsPoke
    let sentPokeBack: Bool
    var subtitle: String = "Poked you"
    let onViewProfile: () -> Void
    let onPokeBack: () -> Void

    @State private var imageURL = ""
    @State private var subscriptionTier: String?
    @State private var profilePhotoVerified = false

    private var isUnread: Bool { poke.isActionable }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onViewProfile) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        ChatAvatar(
                            imageURL: imageURL,
                            initial: String(poke.fromName.prefix(1)).uppercased(),
                            size: 56
                        )

                        if isUnread {
                            Circle()
                                .fill(RidgitsColors.destructive)
                                .frame(width: 10, height: 10)
                                .offset(x: -2, y: -2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(poke.fromName)
                                .font(.system(size: 16, weight: isUnread ? .semibold : .regular))
                                .foregroundStyle(RidgitsColors.textHeadline)
                                .lineLimit(1)
                            RidgitsProfileTrustBadges(
                                subscriptionTier: subscriptionTier,
                                profilePhotoVerified: profilePhotoVerified,
                                showPhotoVerified: false,
                                badgeSize: 16
                            )
                            Spacer(minLength: 0)
                            if let timestamp = RidgitsMessageFormatting.relativeTimestamp(poke.createdAt) {
                                Text(timestamp)
                                    .font(.system(size: 14))
                                    .foregroundStyle(RidgitsColors.textMuted)
                            }
                        }
                        Text(subtitle)
                            .font(.system(size: 15))
                            .foregroundStyle(isUnread ? RidgitsColors.textHeadline : RidgitsColors.textSecondary)
                            .lineLimit(2)
                    }
                }
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())

            if sentPokeBack {
                Text("Poked")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(RidgitsColors.textMuted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .overlay(
                        Capsule()
                            .stroke(RidgitsColors.border, lineWidth: 1)
                    )
            } else {
                Button(action: onPokeBack) {
                    Text("Poke back")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(RidgitsColors.ctaBlack)
                        .clipShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .task(id: poke.fromUserId) {
            if let cached = RidgitsPublicProfileCache.shared.profile(for: poke.fromUserId) {
                imageURL = cached.image
                subscriptionTier = cached.subscriptionTier
                profilePhotoVerified = cached.profilePhotoVerified
            } else if let profile = await RidgitsFirebaseClient.shared.fetchPublicProfile(uid: poke.fromUserId) {
                imageURL = profile.image
                subscriptionTier = profile.subscriptionTier
                profilePhotoVerified = profile.profilePhotoVerified
                RidgitsPublicProfileCache.shared.save(profile)
            }
        }
    }
}

struct SentPokeInboxRow: View {
    let poke: RidgitsPoke
    let onViewProfile: () -> Void

    @State private var imageURL = ""
    @State private var subscriptionTier: String?
    @State private var profilePhotoVerified = false

    var body: some View {
        Button(action: onViewProfile) {
            HStack(alignment: .center, spacing: 12) {
                ChatAvatar(
                    imageURL: imageURL,
                    initial: String(poke.toName.prefix(1)).uppercased(),
                    size: 56
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(poke.toName)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .lineLimit(1)
                        RidgitsProfileTrustBadges(
                            subscriptionTier: subscriptionTier,
                            profilePhotoVerified: profilePhotoVerified,
                            showPhotoVerified: false,
                            badgeSize: 16
                        )
                        Spacer(minLength: 0)
                        if let timestamp = RidgitsMessageFormatting.relativeTimestamp(poke.createdAt) {
                            Text(timestamp)
                                .font(.system(size: 14))
                                .foregroundStyle(RidgitsColors.textMuted)
                        }
                    }
                    Text("You poked")
                        .font(.system(size: 15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .task(id: poke.toUserId) {
            if let cached = RidgitsPublicProfileCache.shared.profile(for: poke.toUserId) {
                imageURL = cached.image
                subscriptionTier = cached.subscriptionTier
                profilePhotoVerified = cached.profilePhotoVerified
            } else if let profile = await RidgitsFirebaseClient.shared.fetchPublicProfile(uid: poke.toUserId) {
                imageURL = profile.image
                subscriptionTier = profile.subscriptionTier
                profilePhotoVerified = profile.profilePhotoVerified
                RidgitsPublicProfileCache.shared.save(profile)
            }
        }
    }
}

struct RidgitPassInboxRow: View {
    let pass: RidgitsRidgitPass
    let passerHasQuiz: Bool
    let onViewProfile: () -> Void
    let onTakeQuiz: () -> Void

    @State private var imageURL = ""
    @State private var subscriptionTier: String?
    @State private var profilePhotoVerified = false

    private var isUnread: Bool { pass.isActionable }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onViewProfile) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        ChatAvatar(
                            imageURL: imageURL,
                            initial: String(pass.passerName.prefix(1)).uppercased(),
                            size: 56
                        )
                        if isUnread {
                            Circle()
                                .fill(RidgitsColors.destructive)
                                .frame(width: 10, height: 10)
                                .offset(x: -2, y: -2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(pass.passerName)
                                .font(.system(size: 16, weight: isUnread ? .semibold : .regular))
                                .foregroundStyle(RidgitsColors.textHeadline)
                                .lineLimit(1)
                            RidgitsProfileTrustBadges(
                                subscriptionTier: subscriptionTier,
                                profilePhotoVerified: profilePhotoVerified,
                                showPhotoVerified: false,
                                badgeSize: 16
                            )
                            Spacer(minLength: 0)
                            if let timestamp = RidgitsMessageFormatting.relativeTimestamp(pass.createdAt) {
                                Text(timestamp)
                                    .font(.system(size: 14))
                                    .foregroundStyle(RidgitsColors.textMuted)
                            }
                        }
                        Text("Passed your Ridgit quiz")
                            .font(.system(size: 15))
                            .foregroundStyle(isUnread ? RidgitsColors.textHeadline : RidgitsColors.textSecondary)
                            .lineLimit(2)
                    }
                }
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())

            if passerHasQuiz {
                Button(action: onTakeQuiz) {
                    Text("Take Quiz")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RidgitsColors.ctaBlack)
                        .clipShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .task(id: pass.passerUserId) {
            if let cached = RidgitsPublicProfileCache.shared.profile(for: pass.passerUserId) {
                imageURL = cached.image
                subscriptionTier = cached.subscriptionTier
                profilePhotoVerified = cached.profilePhotoVerified
            } else if let profile = await RidgitsFirebaseClient.shared.fetchPublicProfile(uid: pass.passerUserId) {
                imageURL = profile.image
                subscriptionTier = profile.subscriptionTier
                profilePhotoVerified = profile.profilePhotoVerified
                RidgitsPublicProfileCache.shared.save(profile)
            }
        }
    }
}
