import SwiftUI

struct RidgitsSocialHandleEditor: View {
    @Binding var platform: RidgitsSocialPlatform?
    @Binding var handle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pick one channel")
                .font(RidgitsTypography.caption(12))
                .foregroundStyle(RidgitsColors.textMuted)

            HStack(spacing: 8) {
                ForEach(RidgitsSocialPlatform.allCases, id: \.self) { option in
                    platformButton(option)
                }
            }

            RidgitsTextField(
                placeholder: platform == .instagram ? "@instagram" : (platform == .tiktok ? "@tiktok" : "@username"),
                text: $handle
            )

            if platform == nil, !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Choose Instagram or TikTok to save your handle.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.destructive)
            }

            // Why it is asked for and who sees it: a closed lock, in the app's own neutrals.
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(width: 36, height: 36)
                    .background(RidgitsColors.surface, in: Circle())
                    .accessibilityHidden(true)

                Text("Private until you and a match pass each other's Ridgit quiz.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RidgitsTile.stone.opacity(0.6), in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
            .accessibilityElement(children: .combine)
        }
    }

    private func platformButton(_ option: RidgitsSocialPlatform) -> some View {
        let isSelected = platform == option
        return Button {
            platform = option
            RidgitsHaptics.play(.light)
        } label: {
            Text(option.displayName)
                .font(RidgitsTypography.label(13))
                .foregroundStyle(isSelected ? Color.white : RidgitsColors.textHeadline)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.hoverSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: RidgitsRadius.sm)
                        .stroke(isSelected ? RidgitsColors.ctaBlack : RidgitsColors.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.sm))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }
}
