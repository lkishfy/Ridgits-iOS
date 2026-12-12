import SwiftUI

enum RidgitsLogoView {
    /// White squircle grid on black — matches `Ridgits/ridgits/src/assets/logo.png` on dark backgrounds (login circle, loading).
    static func onDark(size: CGFloat) -> some View {
        Image("RidgitsLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }

    /// Inverted for light backgrounds — matches web home nav `filter: invert(1) brightness(0)`.
    static func onLight(size: CGFloat) -> some View {
        Image("RidgitsLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .colorInvert()
            .brightness(-1)
    }
}

/// Top navigation logo with the active subscription tier badge in the bottom-right corner.
struct RidgitsNavLogoView: View {
    let membershipTier: RidgitsSubscriptionTier
    let isMembershipActive: Bool
    var size: CGFloat = 22
    /// Use the white mark when the bar behind it is dark.
    var onDarkBackground = false

    var body: some View {
        Group {
            if onDarkBackground {
                RidgitsLogoView.onDark(size: size)
            } else {
                RidgitsLogoView.onLight(size: size)
            }
        }
            .overlay(alignment: .bottomTrailing) {
                if let badgeTier {
                    // No backing disc: a white circle behind the scalloped seal showed as white
                    // spots around its edge once anything dark scrolled under the bar.
                    RidgitsVerifiedBadge(tier: badgeTier, size: badgeSize)
                        .offset(x: 5, y: 5)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
    }

    private var badgeTier: RidgitsSubscriptionTier? {
        guard isMembershipActive, membershipTier.showsVerifiedBadge else { return nil }
        return membershipTier
    }

    private var badgeSize: CGFloat {
        max(14, size * 0.72)
    }

    private var accessibilityLabel: String {
        if let badgeTier {
            return "Ridgits, \(badgeTier.displayName) subscriber"
        }
        return "Ridgits"
    }
}


/// Puts the Ridgits logo, with the member's badge, in the centre of the navigation bar: the same
/// top of page on every tab.
struct RidgitsLogoNavBar: ViewModifier {
    var enabled = true
    @EnvironmentObject private var ridgitsStore: RidgitsStore

    func body(content: Content) -> some View {
        if enabled {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        RidgitsNavLogoView(
                            membershipTier: ridgitsStore.membershipTier,
                            isMembershipActive: ridgitsStore.isMembershipActive
                        )
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    func ridgitsLogoNavBar() -> some View {
        modifier(RidgitsLogoNavBar())
    }
}
