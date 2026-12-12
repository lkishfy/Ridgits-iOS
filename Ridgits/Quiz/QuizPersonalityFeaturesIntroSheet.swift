import SwiftUI

struct QuizPersonalityFeaturesIntroSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("A few tools for the questions ahead")
                            .font(RidgitsTypography.headline(22))
                            .foregroundStyle(RidgitsColors.textHeadline)

                        Text("These help you shape how matches are scored. All are optional.")
                            .font(RidgitsTypography.body(14))
                            .foregroundStyle(RidgitsColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    introRow(
                        chip: {
                            QuizIntroFeatureChip(
                                title: "Dealbreaker",
                                systemImage: "exclamationmark.triangle.fill",
                                activeColor: RidgitsTile.oxblood
                            )
                        },
                        body: "Mark a must-have. If a match answers differently, compatibility takes a bigger hit."
                    )

                    introRow(
                        chip: {
                            QuizIntroFeatureChip(
                                title: "Multi-select · 3 left",
                                systemImage: "checklist",
                                activeColor: RidgitsTile.navy
                            )
                        },
                        body: "Choose more than one answer on up to three questions when more than one option fits."
                    )

                    introRow(
                        chip: {
                            QuizIdealAnswerPreviewBar()
                        },
                        body: "Choose how you'd want someone else to answer and how important their answer is to you."
                    )

                    RidgitsPrimaryButton(title: "Got it") {
                        dismiss()
                    }
                    .padding(.top, 4)
                }
                .padding(24)
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func introRow<Chip: View>(
        @ViewBuilder chip: () -> Chip,
        body: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            chip()
            Text(body)
                .font(RidgitsTypography.body(13))
                .foregroundStyle(RidgitsColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Static preview of an active quiz feature chip (matches `modifyFeatureChip` when on).
private struct QuizIntroFeatureChip: View {
    let title: String
    let systemImage: String
    let activeColor: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
            Text(title)
                .font(RidgitsTypography.label(13))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(activeColor)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }
}

private struct QuizIdealAnswerPreviewBar: View {
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Choose their ideal answer")
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsTile.ink)
                Text("Optional")
                    .font(RidgitsTypography.caption(13))
                    .foregroundStyle(RidgitsTile.dim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.up")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RidgitsTile.ink)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(RidgitsTile.stone)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }
}
