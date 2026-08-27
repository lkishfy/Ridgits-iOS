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

            if platform != nil || !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if platform == nil {
                    Text("Choose Instagram or TikTok to save your handle.")
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }
                RidgitsTextField(
                    placeholder: platform == .instagram ? "@instagram" : (platform == .tiktok ? "@tiktok" : "@username"),
                    text: $handle
                )

                if !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, platform != nil {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x7C3AED))
                            .frame(width: 28, height: 28)
                            .background(Color(hex: 0xEDE9FE))
                            .clipShape(Circle())

                        Text("Your handle stays private on your profile. It unlocks in the app only when you and a match both pass each other's Ridgit quiz.")
                            .font(RidgitsTypography.caption(11))
                            .foregroundStyle(RidgitsColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .background(Color(hex: 0xF5F3FF))
                    .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                }
            }
        }
    }

    private func platformButton(_ option: RidgitsSocialPlatform) -> some View {
        let isSelected = platform == option
        return Button {
            if isSelected {
                platform = nil
                handle = ""
            } else {
                platform = option
            }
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
