import SwiftUI
import UIKit

struct RidgitsPrimaryButton: View {
    let title: String
    var isLoading = false
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                }
                Text(title)
                    .font(RidgitsTypography.label(15))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .foregroundStyle(isDisabled ? RidgitsColors.textSecondary : .white)
            .background(isDisabled ? RidgitsColors.hoverSurface : RidgitsColors.ctaBlack)
            .overlay {
                if isDisabled {
                    RoundedRectangle(cornerRadius: RidgitsRadius.md)
                        .stroke(RidgitsColors.border, lineWidth: 1)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
        .buttonStyle(RidgitsHapticPrimaryButtonStyle())
        .disabled(isDisabled || isLoading)
    }
}

struct RidgitsSquareButton: View {
    enum Style {
        case filled
        case outlined
        case ghost
        case destructive
    }

    let title: String
    var style: Style = .filled
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(RidgitsTypography.label(12))
                .tracking(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .foregroundStyle(foreground)
                .background(background)
                .overlay(
                    RoundedRectangle(cornerRadius: RidgitsRadius.md)
                        .stroke(border, lineWidth: style == .filled ? 0 : (style == .outlined ? 2 : 1))
                )
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    private var foreground: Color {
        switch style {
        case .filled: return .white
        case .outlined: return RidgitsColors.textHeadline
        case .ghost: return RidgitsColors.textSecondary
        case .destructive: return .white
        }
    }

    private var background: Color {
        switch style {
        case .filled: return RidgitsColors.ctaBlack
        case .outlined, .ghost: return RidgitsColors.surface
        case .destructive: return RidgitsColors.destructive
        }
    }

    private var border: Color {
        switch style {
        case .filled: return .clear
        case .outlined: return RidgitsColors.ctaBlack
        case .ghost: return RidgitsColors.dashboardBorder
        case .destructive: return RidgitsColors.destructive
        }
    }
}

struct RidgitsSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(RidgitsTypography.label(15))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .foregroundStyle(RidgitsColors.textHeadline)
                .background(RidgitsColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: RidgitsRadius.md)
                        .stroke(RidgitsColors.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }
}

struct RidgitsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .background(RidgitsColors.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                    .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
    }
}

/// Small bold label that names the block of the page below it.
struct RidgitsSectionLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(RidgitsTypography.headline(20))
            .foregroundStyle(RidgitsColors.textHeadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// White rounded card used for each block on Home: no outline, lifted off the grey page by a soft shadow.
    func ridgitsHomeCard() -> some View {
        self
            .background(RidgitsColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 2)
    }
}

/// A person's own words, set large under a small label ("About Heidi" / their bio).
/// Short text is set biggest; longer text steps down so a full bio still reads comfortably.
struct RidgitsStatementCard: View {
    let label: String
    let text: String
    /// Caps the lines shown (for lists); nil shows everything.
    var lineLimit: Int? = nil

    private var textSize: CGFloat {
        switch text.count {
        case ..<70: return 28
        case ..<160: return 24
        default: return 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(RidgitsTypography.eyebrow(11))
                .foregroundStyle(RidgitsColors.textSecondary)
            Text(text)
                .font(RidgitsTypography.display(textSize))
                .foregroundStyle(RidgitsColors.textHeadline)
                .lineSpacing(4)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
        .ridgitsHomeCard()
        .accessibilityElement(children: .combine)
    }
}

/// One fact about a person: an icon, the fact, and an optional line of detail.
struct RidgitsDetailRow: View {
    let systemImage: String
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(RidgitsColors.textHeadline)
                .frame(width: 24, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(RidgitsTypography.label(16))
                    .foregroundStyle(RidgitsColors.textHeadline)
                if let detail {
                    Text(detail)
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .lineSpacing(2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

/// Colour-coded status pill. Each status has one soft background and a darker text of the same hue.
struct RidgitsStatusPill: View {
    enum Tone {
        case green
        case amber
        case purple
        case grey

        var background: Color {
            switch self {
            case .green: return Color(hex: 0xDCFCE7)
            case .amber: return Color(hex: 0xFEF3C7)
            case .purple: return Color(hex: 0xEDE9FE)
            case .grey: return Color(hex: 0xF0F0F1)
            }
        }

        var foreground: Color {
            switch self {
            case .green: return Color(hex: 0x166534)
            case .amber: return Color(hex: 0x92400E)
            case .purple: return Color(hex: 0x5B21B6)
            case .grey: return Color(hex: 0x555555)
            }
        }
    }

    let text: String
    let tone: Tone
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(RidgitsFont.font(13, .semibold))
        }
        .foregroundStyle(tone.foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tone.background, in: Capsule())
        .fixedSize()
    }
}

struct RidgitsFullWidthDivider: View {
    var body: some View {
        Rectangle()
            .fill(RidgitsColors.border)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }
}

struct RidgitsDashboardCard<Content: View>: View {
    var edgeToEdge: Bool = false
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if edgeToEdge {
                content
                    .background(RidgitsColors.surface)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(RidgitsColors.dashboardBorder)
                            .frame(height: 1)
                    }
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(RidgitsColors.dashboardBorder)
                            .frame(height: 1)
                    }
            } else {
                content
                    .background(RidgitsColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                            .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
            }
        }
    }
}

struct RidgitsSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(RidgitsTypography.headline(20))
                .foregroundStyle(RidgitsColors.textHeadline)
            if let subtitle {
                Text(subtitle)
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RidgitsCompatibilityBadge: View {
    let percent: Int

    var body: some View {
        Text("\(percent)%")
            .font(RidgitsTypography.label(13))
            .foregroundStyle(RidgitsColors.textHeadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RidgitsColors.contextBar)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
    }
}

struct RidgitQuizCompatibilityCard: View {
    let creatorFirstName: String
    let compatibility: RidgitsCompatibility

    private var resolved: RidgitsCompatibility {
        compatibility.withDerivedOverallIfNeeded()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your compatibility")
                        .font(RidgitsTypography.label(13))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("with \(creatorFirstName)")
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                Spacer(minLength: 12)
                RidgitsCompatibilityBadge(percent: resolved.overall)
            }

            VStack(spacing: 8) {
                dimensionRow("Communication", resolved.communication)
                dimensionRow("Relational Depth", resolved.intimacy)
                dimensionRow("Values", resolved.values)
                dimensionRow("Social", resolved.social)
                dimensionRow("Life Direction", resolved.commitment)
            }
        }
        .padding(14)
        .background(RidgitsColors.contextBar)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                .stroke(RidgitsColors.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }

    private func dimensionRow(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                Text("\(value)%")
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .monospacedDigit()
            }

            Capsule()
                .fill(RidgitsColors.surface)
                .frame(maxWidth: .infinity)
                .frame(height: 5)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(RidgitsColors.ctaBlack)
                            .frame(width: max(0, geo.size.width * CGFloat(value) / 100))
                    }
                }
                .clipShape(Capsule())
        }
    }
}

struct RidgitsLoadingView: View {
    @State private var isSpinning = false

    var body: some View {
        ZStack {
            RidgitsColors.surface.ignoresSafeArea()
            VStack(spacing: 16) {
                RidgitsLogoView.onLight(size: 48)
                    .rotationEffect(.degrees(isSpinning ? 360 : 0))
                    .animation(
                        .linear(duration: 1.1).repeatForever(autoreverses: false),
                        value: isSpinning
                    )

                Text("Signing you in to Ridgits…")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }
        }
        .onAppear { isSpinning = true }
    }
}

enum RidgitsFormStyle {
    static func fieldLabel(_ title: String, required: Bool = false) -> some View {
        HStack(spacing: 2) {
            Text(title)
                .font(RidgitsTypography.label(13))
                .foregroundStyle(RidgitsColors.textHeadline)
            if required {
                Text("*")
                    .foregroundStyle(RidgitsColors.destructive)
            }
        }
    }
}

struct RidgitsTextField: View {
    let placeholder: String
    @Binding var text: String
    var axis: Axis = .horizontal
    var lineLimit: ClosedRange<Int>? = nil
    var keyboard: UIKeyboardType = .default
    var textContentType: UITextContentType? = nil
    var textInputAutocapitalization: TextInputAutocapitalization? = nil
    var autocorrectionDisabled = false

    var body: some View {
        Group {
            if let lineLimit, axis == .vertical {
                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(lineLimit)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .font(RidgitsTypography.body(13))
        .foregroundStyle(RidgitsColors.textHeadline)
        .tint(RidgitsColors.ctaBlack)
        .colorScheme(.light)
        .keyboardType(keyboard)
        .modifier(RidgitsTextFieldInputModifiers(
            textContentType: textContentType,
            textInputAutocapitalization: textInputAutocapitalization,
            autocorrectionDisabled: autocorrectionDisabled
        ))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RidgitsColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                .stroke(RidgitsColors.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }
}

private struct RidgitsTextFieldInputModifiers: ViewModifier {
    let textContentType: UITextContentType?
    let textInputAutocapitalization: TextInputAutocapitalization?
    let autocorrectionDisabled: Bool

    func body(content: Content) -> some View {
        var view = AnyView(content)
        if let textContentType {
            view = AnyView(view.textContentType(textContentType))
        }
        if let textInputAutocapitalization {
            view = AnyView(view.textInputAutocapitalization(textInputAutocapitalization))
        }
        if autocorrectionDisabled {
            view = AnyView(view.autocorrectionDisabled())
        }
        return view
    }
}

struct RidgitsSectionDivider: View {
    var body: some View {
        Rectangle()
            .fill(RidgitsColors.border)
            .frame(height: 1)
    }
}

struct GoogleSignInButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image("Glogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                Text("Continue with Google")
                    .font(RidgitsFont.font(16, .semibold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle(feedback: .medium))
    }
}

struct RidgitsBlockingLoaderOverlay: View {
    let title: String
    var subtitle: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: RidgitsColors.ctaBlack))
                    .scaleEffect(1.15)

                Text(title.uppercased())
                    .font(RidgitsTypography.sectionLabel(11))
                    .tracking(1.2)
                    .foregroundStyle(RidgitsColors.textHeadline)

                if let subtitle {
                    Text(subtitle)
                        .font(RidgitsTypography.body(13))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .background(RidgitsColors.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
        }
    }
}

private struct RidgitsBlockingLoaderModifier: ViewModifier {
    let isPresented: Bool
    let title: String
    let subtitle: String?

    func body(content: Content) -> some View {
        content.overlay {
            if isPresented {
                RidgitsBlockingLoaderOverlay(title: title, subtitle: subtitle)
            }
        }
    }
}

extension View {
    func ridgitsBlockingLoader(
        isPresented: Bool,
        title: String,
        subtitle: String? = nil
    ) -> some View {
        modifier(RidgitsBlockingLoaderModifier(
            isPresented: isPresented,
            title: title,
            subtitle: subtitle
        ))
    }
}

// MARK: - Multiline text editor (visible typed text in light & dark mode)

struct RidgitsMultilineTextEditor: View {
    @Binding var text: String
    var placeholder: String = ""
    var minHeight: CGFloat = 132

    var body: some View {
        ZStack(alignment: .topLeading) {
            RidgitsTextEditorRepresentable(text: $text)
                .frame(minHeight: minHeight)

            if !placeholder.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(placeholder)
                    .font(RidgitsTypography.body(16))
                    .foregroundStyle(RidgitsColors.textMuted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .allowsHitTesting(false)
            }
        }
        .background(RidgitsColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                .stroke(RidgitsColors.border, lineWidth: 1)
        )
    }
}

private struct RidgitsTextEditorRepresentable: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.textColor = UIColor(red: 10 / 255, green: 10 / 255, blue: 10 / 255, alpha: 1)
        textView.tintColor = UIColor(red: 10 / 255, green: 10 / 255, blue: 10 / 255, alpha: 1)
        textView.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        textView.textContainer.lineFragmentPadding = 0
        textView.isScrollEnabled = true
        textView.text = text
        textView.overrideUserInterfaceStyle = .light
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding var text: String

        init(text: Binding<String>) {
            _text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text
        }
    }
}

// MARK: - AI markdown rendering (Quick Tools)

enum RidgitsAIMarkdown {
    /// Normalizes common AI markdown shapes before Swift's markdown parser runs.
    static func normalize(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Lines like "**Header:** body" → bullet with bold header
        text = text.replacingOccurrences(
            of: "(?m)^\\s*\\*\\*(.+?)\\*\\*\\s*:",
            with: "- **$1:**",
            options: .regularExpression
        )

        return text
    }

    static func attributedString(from raw: String) -> AttributedString {
        let normalized = normalize(raw)
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        if let attributed = try? AttributedString(markdown: normalized, options: options) {
            return attributed
        }
        return AttributedString(raw)
    }
}

struct RidgitsFormattedAIText: View {
    let content: String
    var font: Font = RidgitsTypography.body(14)
    var foreground: Color = RidgitsColors.textSecondary
    var lineSpacing: CGFloat = 4

    var body: some View {
        Text(RidgitsAIMarkdown.attributedString(from: content))
            .font(font)
            .foregroundStyle(foreground)
            .lineSpacing(lineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
