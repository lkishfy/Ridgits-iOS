import SwiftUI

/// Colorful floating chips over hero image stacks — Anti-AI + Solve Quizzes without extra scroll height.
struct HeroFeatureOverlayBadges: View {
    enum Layout {
        case login
        case quizIntro
    }

    var layout: Layout = .login

    @State private var antiAIBob = false
    @State private var solveBob = false

    var body: some View {
        ZStack {
            antiAIBadge
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .offset(x: antiAIOffset.x, y: antiAIOffset.y + (antiAIBob ? -3 : 3))
                .zIndex(10)

            solveQuizzesBadge
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: solveOffset.x, y: solveOffset.y + (solveBob ? 3 : -3))
                .zIndex(10)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                antiAIBob = true
            }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true).delay(0.35)) {
                solveBob = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Anti-AI community matching. Solve quizzes to unlock social handles.")
    }

    private var antiAIOffset: CGPoint {
        switch layout {
        case .login: CGPoint(x: 0, y: 6)
        case .quizIntro: CGPoint(x: -4, y: 4)
        }
    }

    private var solveOffset: CGPoint {
        switch layout {
        case .login: CGPoint(x: -12, y: -10)
        case .quizIntro: CGPoint(x: -8, y: -6)
        }
    }

    private var antiAIBadge: some View {
        HeroFloatingFeatureBadge(
            title: "Anti-AI",
            textColor: Color(hex: 0x991B1B),
            backgroundColor: Color(hex: 0xFEF2F2),
            borderColor: Color(hex: 0xFCA5A5),
            shadowColor: Color(hex: 0xEF4444),
            rotation: -12,
            icon: {
                ZStack {
                    Circle()
                        .fill(Color(hex: 0xFEE2E2))
                        .frame(width: 28, height: 28)

                    Image(systemName: "nosign")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: 0xDC2626))
                }
                .frame(width: 28, height: 28)
            }
        )
    }

    private var solveQuizzesBadge: some View {
        HeroFloatingFeatureBadge(
            title: "Solve Quizzes",
            textColor: Color(hex: 0x9A3412),
            backgroundColor: Color(hex: 0xFFEDD5),
            borderColor: Color(hex: 0xFDBA74),
            shadowColor: Color(hex: 0xEA580C),
            rotation: 11,
            icon: {
                ZStack {
                    Circle()
                        .fill(Color(hex: 0xFED7AA))
                        .frame(width: 28, height: 28)

                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: 0xEA580C))
                }
                .frame(width: 28, height: 28)
            }
        )
    }
}

private struct HeroFloatingFeatureBadge<Icon: View>: View {
    let title: String
    let textColor: Color
    let backgroundColor: Color
    let borderColor: Color
    let shadowColor: Color
    let rotation: Double
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: 8) {
            icon()

            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 7)
        .background(backgroundColor)
        .overlay(
            Capsule()
                .stroke(borderColor, lineWidth: 1.5)
        )
        .clipShape(Capsule())
        .shadow(color: shadowColor.opacity(0.28), radius: 10, x: 0, y: 5)
        .rotationEffect(.degrees(rotation))
    }
}
