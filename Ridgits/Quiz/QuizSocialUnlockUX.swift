import SwiftUI

/// Explains mutual Ridgit quiz completion unlocking social handles (in-app, not nearby share).
struct QuizSocialUnlockUX: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x7C3AED))

                Text("Quiz unlock")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .tracking(0.3)
            }

            Text("Social handles stay private until you both pass each other's Ridgit quiz.")
                .font(RidgitsTypography.body(13))
                .foregroundStyle(RidgitsColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                unlockStep(
                    number: "1",
                    title: "Take their quiz",
                    detail: "In Matches, tap Take quiz next to Poke on someone you like."
                )
                unlockStep(
                    number: "2",
                    title: "They take yours",
                    detail: "They pass your Ridgit quiz too — you'll see it in Inbox."
                )
                unlockStep(
                    number: "3",
                    title: "Connect",
                    detail: "When you both pass, Instagram or TikTok unlocks in the app."
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xF5F3FF))
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                .stroke(Color(hex: 0xDDD6FE), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Quiz unlock: pass each other's Ridgit quiz to unlock Instagram or TikTok in the app."
        )
    }

    private func unlockStep(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(RidgitsTypography.label(12))
                .foregroundStyle(Color(hex: 0x7C3AED))
                .frame(width: 26, height: 26)
                .background(Color(hex: 0xEDE9FE))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)

                Text(detail)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
