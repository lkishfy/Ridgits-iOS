import SwiftUI

/// A finished call in a consultant's history. Members do not see transcripts.
struct SupportPastCall: Identifiable, Hashable {
    enum TranscriptState: String {
        case ready
        case pending
        case unavailable
    }

    let id: String
    let memberName: String
    let start: Date
    let transcript: TranscriptState

    var dateLabel: String { start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) }
}

struct SupportTranscript {
    struct Line: Identifiable {
        let id: Int
        /// 0 or 1: the service tells the two voices apart but not which person is which.
        let speaker: Int
        let text: String
    }

    let lines: [Line]
    let fullText: String
}

/// A consultant's finished calls, each with its transcript once it is ready.
struct SupportPastCallsSection: View {
    let calls: [SupportPastCall]
    let onOpen: (SupportPastCall) -> Void

    var body: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Past calls")
                    .font(RidgitsTypography.headline(18))
                    .foregroundStyle(RidgitsColors.textHeadline)

                ForEach(Array(calls.enumerated()), id: \.element.id) { index, call in
                    if index > 0 { RidgitsSectionDivider() }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Call with \(call.memberName)")
                                .font(RidgitsTypography.label(15))
                                .foregroundStyle(RidgitsColors.textHeadline)
                            Text(call.dateLabel)
                                .font(RidgitsTypography.body(13))
                                .foregroundStyle(RidgitsColors.textSecondary)
                        }
                        Spacer(minLength: 8)
                        switch call.transcript {
                        case .ready:
                            Button {
                                onOpen(call)
                            } label: {
                                Text("Transcript")
                                    .font(RidgitsTypography.label(13))
                                    .foregroundStyle(RidgitsColors.textHeadline)
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                            .stroke(RidgitsColors.optionBorder, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(RidgitsHapticPlainButtonStyle())
                        case .pending:
                            Text("Transcript on its way")
                                .font(RidgitsTypography.caption(12))
                                .foregroundStyle(RidgitsColors.textMuted)
                        case .unavailable:
                            Text("No transcript")
                                .font(RidgitsTypography.caption(12))
                                .foregroundStyle(RidgitsColors.textMuted)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Shows a consultant the transcript of one of their own calls.
struct SupportTranscriptView: View {
    let call: SupportPastCall

    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var transcript: SupportTranscript?
    @State private var loadFailed = false

    var body: some View {
        NavigationStack {
            Group {
                if let transcript {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("\(call.dateLabel) · Call with \(call.memberName)")
                                .font(RidgitsTypography.body(13))
                                .foregroundStyle(RidgitsColors.textSecondary)

                            if transcript.lines.isEmpty {
                                Text(transcript.fullText.isEmpty ? "Nothing was picked up on this call." : transcript.fullText)
                                    .font(RidgitsTypography.body(15))
                                    .foregroundStyle(RidgitsColors.textPrimary)
                            }
                            ForEach(transcript.lines) { line in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Speaker \(line.speaker + 1)")
                                        .font(RidgitsTypography.label(12))
                                        .foregroundStyle(line.speaker == 0 ? RidgitsColors.forestGreen : RidgitsColors.primaryBlue)
                                    Text(line.text)
                                        .font(RidgitsTypography.body(15))
                                        .foregroundStyle(RidgitsColors.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                            }

                            Text("Transcripts are made automatically and can contain mistakes.")
                                .font(RidgitsTypography.caption(12))
                                .foregroundStyle(RidgitsColors.textMuted)
                                .padding(.top, 6)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        .padding(.bottom, 32)
                    }
                } else if loadFailed {
                    VStack(spacing: 12) {
                        Text("This transcript couldn't be loaded.")
                            .font(RidgitsTypography.body(14))
                            .foregroundStyle(RidgitsColors.textSecondary)
                        RidgitsSecondaryButton(title: "Try again") {
                            Task { await load() }
                        }
                        .frame(maxWidth: 200)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView()
                        .tint(RidgitsColors.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Transcript")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        loadFailed = false
        do {
            transcript = try await store.transcript(for: call)
        } catch {
            loadFailed = true
        }
    }
}
