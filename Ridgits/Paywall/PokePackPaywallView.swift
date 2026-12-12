import SwiftUI
import StoreKit

struct PokePackOption: Identifiable {
    let id: String
    let credits: Int
    let badge: String?

    static let catalog: [PokePackOption] = [
        PokePackOption(id: RidgitsProductID.pokes5Pack, credits: 5, badge: nil),
        PokePackOption(id: RidgitsProductID.pokes10Pack, credits: 10, badge: "Popular"),
        PokePackOption(id: RidgitsProductID.pokes25Pack, credits: 25, badge: "Best value"),
    ]
}

struct PokePackPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ridgitsStore: RidgitsStore

    @State private var showSubscriptionPaywall = false

    var onPurchaseComplete: (() -> Void)?

    private var canPurchasePokePacks: Bool {
        RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
            ? ridgitsStore.hasNearbyAccess
            : true
    }

    var body: some View {
        // No Close button: the sheet is dismissed by dragging it down.
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                header
                    .padding(.bottom, 4)

                if canPurchasePokePacks {
                    ForEach(PokePackOption.catalog) { option in
                        packRow(option)
                    }
                } else {
                    subscriptionRequiredCard
                }

                if let error = ridgitsStore.purchaseError {
                    Text(error)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                if let footerNote {
                    Text(footerNote)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 24)
        }
        .background(RidgitsColors.feedBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            RidgitsPosthog.capture("paywall_viewed", properties: ["paywall_type": "poke_pack"])
        }
        .task {
            await ridgitsStore.loadProducts()
            await ridgitsStore.refreshAccessInBackground()
        }
        .sheet(isPresented: $showSubscriptionPaywall) {
            SubscriptionPaywallView(
                highlightTier: .plus,
                headline: "Subscribe to buy pokes",
                subheadline: "Ridgits+ members can purchase extra poke credits."
            )
            .environmentObject(ridgitsStore)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 56)
            Text("Get pokes")
                .font(RidgitsFont.font(34, .regular))
                .foregroundStyle(.white)
            Text(canPurchasePokePacks ? "One poke says hi to one person." : "Poke packs come with Ridgits+.")
                .font(RidgitsFont.font(17, .regular))
                .foregroundStyle(.white.opacity(0.92))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            Image("AmbientPlum")
                .resizable()
                .scaledToFill()
        }
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
    }

    private var footerNote: String? {
        canPurchasePokePacks ? "One-time purchase, not a subscription." : nil
    }

    private var subscriptionRequiredCard: some View {
        RidgitsDashboardCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ridgits+ required")
                    .font(RidgitsTypography.label(14))
                    .foregroundStyle(RidgitsColors.textHeadline)
                RidgitsSquareButton(title: "Subscribe to Ridgits+", style: .filled) {
                    showSubscriptionPaywall = true
                }
            }
            .padding(16)
        }
    }

    private func packRow(_ option: PokePackOption) -> some View {
        let product = ridgitsStore.pokePackProduct(id: option.id)
        let price = product?.displayPrice ?? fallbackPrice(for: option.credits)

        return Button {
            guard canPurchasePokePacks else {
                showSubscriptionPaywall = true
                return
            }
            guard let product else {
                ridgitsStore.purchaseError = "Product unavailable. Try again shortly."
                return
            }
            Task {
                let success = await ridgitsStore.purchase(product: product)
                if success {
                    onPurchaseComplete?()
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("\(option.credits) pokes")
                            .font(RidgitsTypography.headline(17))
                            .foregroundStyle(RidgitsColors.textHeadline)
                        if let badge = option.badge {
                            Text(badge)
                                .font(RidgitsTypography.caption(10))
                                .fontWeight(.semibold)
                                .foregroundStyle(Color(hex: 0x15803D))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0xDCFCE7))
                                .clipShape(Capsule())
                        }
                    }
                    if let product {
                        Text("\((product.price / Decimal(option.credits)).formatted(product.priceFormatStyle)) each")
                            .font(RidgitsTypography.caption(13))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                }

                Spacer(minLength: 0)

                Text(price)
                    .font(RidgitsTypography.body(16))
                    .fontWeight(.semibold)
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(RidgitsColors.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                    .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .disabled(ridgitsStore.isPurchasing)
    }

    private func fallbackPrice(for credits: Int) -> String {
        switch credits {
        case 5: return "$5.00"
        case 10: return "$7.99"
        case 25: return "$19.99"
        default: return "$—"
        }
    }
}
