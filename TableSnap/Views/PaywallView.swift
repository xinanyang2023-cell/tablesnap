import SwiftUI
import StoreKit

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var subscription: SubscriptionManager

    @State private var selectedPlan: ProProductID = .annual

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    hero
                    featureCard.padding(.top, 20)
                    planList.padding(.top, 18)
                    if selectedPlan == .annual {
                        trialTimeline
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .animation(.easeInOut(duration: 0.2), value: selectedPlan)
            }
            ctaArea
        }
        .background(Color.canvas.ignoresSafeArea())
    }

    // MARK: - Sections

    private var topBar: some View {
        HStack {
            Button(String(localized: "paywall.restoreShort", defaultValue: "Restore")) {
                Task {
                    await subscription.restorePurchases()
                    if subscription.isPro { dismiss() }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.brand)

            Spacer()

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.inkSecondary)
                    .frame(width: 30, height: 30)
                    .background(Color.fillMuted, in: Circle())
            }
            .accessibilityIdentifier("closePaywallButton")
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Image(systemName: "tablecells.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: Color.brand.opacity(0.35), radius: 16, y: 8)

            Text(String(localized: "paywall.headline", defaultValue: "Unlimited scans.\nZero retyping."))
                .font(.system(size: 26, weight: .heavy))
                .tracking(-0.6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.ink)
                .padding(.top, 14)

            Text(String(localized: "paywall.subtitle", defaultValue: "Turn every paper table into a clean spreadsheet in seconds."))
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .padding(.horizontal, 12)
    }

    private var featureCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            featureRow("infinity", String(localized: "paywall.f1", defaultValue: "Unlimited table & text scans"))
            featureRow("tablecells", String(localized: "paywall.f2", defaultValue: "Real Excel .xlsx, CSV & PDF export"))
            featureRow("sparkles", String(localized: "paywall.f3", defaultValue: "AI Precision for messy, handwritten tables"))
            featureRow("lock.fill", String(localized: "paywall.f4", defaultValue: "No ads · No account · Stays on device"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    private func featureRow(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.brand)
                .frame(width: 24, height: 24)
                .background(Color.brandSoft, in: Circle())
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
        }
        .padding(.vertical, 6)
    }

    private var planList: some View {
        VStack(spacing: 10) {
            planCard(
                id: .annual,
                title: String(localized: "paywall.annual", defaultValue: "Annual"),
                detail: String(localized: "paywall.annualDetail", defaultValue: "3-day free trial, then \(annualPrice)/yr"),
                price: annualPrice,
                caption: String(localized: "paywall.perMonth", defaultValue: "$1.67 / mo"),
                ribbon: String(localized: "paywall.save", defaultValue: "SAVE 87%")
            )
            planCard(
                id: .lifetime,
                title: String(localized: "paywall.lifetime", defaultValue: "Lifetime"),
                detail: String(localized: "paywall.lifetimeDetail", defaultValue: "Pay once, yours forever"),
                price: subscription.lifetimeProduct?.displayPrice ?? "$29.99",
                caption: String(localized: "paywall.oneTime", defaultValue: "one-time"),
                ribbon: nil
            )
            planCard(
                id: .weekly,
                title: String(localized: "paywall.weekly", defaultValue: "Weekly"),
                detail: String(localized: "paywall.weeklyDetail", defaultValue: "Cancel anytime"),
                price: subscription.weeklyProduct?.displayPrice ?? "$2.99",
                caption: String(localized: "paywall.perWeek", defaultValue: "per week"),
                ribbon: nil
            )
        }
    }

    private var annualPrice: String {
        subscription.annualProduct?.displayPrice ?? "$19.99"
    }

    private func planCard(id: ProProductID, title: String, detail: String, price: String, caption: String, ribbon: String?) -> some View {
        let isOn = selectedPlan == id
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { selectedPlan = id }
            Haptics.select()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(isOn ? Color.brand : Color.inkTertiary, lineWidth: 2)
                        .frame(width: 22, height: 22)
                    if isOn {
                        Circle().fill(Color.brand).frame(width: 22, height: 22)
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.heavy)).foregroundStyle(Color.ink)
                    Text(detail).font(.caption).foregroundStyle(Color.inkSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(price).font(.title3.weight(.heavy)).foregroundStyle(Color.ink)
                    Text(caption).font(.caption2).foregroundStyle(Color.inkSecondary)
                }
            }
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isOn ? Color.brandSoft : Color.surface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isOn ? Color.brand : Color.hairline, lineWidth: isOn ? 2 : 0.5)
            }
            .overlay(alignment: .topTrailing) {
                if let ribbon {
                    Text(ribbon)
                        .font(.system(size: 10.5, weight: .heavy))
                        .tracking(0.3)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Theme.proGradient, in: Capsule())
                        .offset(x: -14, y: -10)
                }
            }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("plan_\(id.rawValue)")
    }

    private var trialTimeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            timelineRow(icon: "sparkles", filled: true,
                        title: String(localized: "paywall.tlToday", defaultValue: "Today"),
                        detail: String(localized: "paywall.tlTodayDetail", defaultValue: "Full Pro access unlocked instantly"),
                        showLine: true)
            timelineRow(icon: "calendar", filled: false,
                        title: String(localized: "paywall.tlDay3", defaultValue: "Day 3"),
                        detail: String(localized: "paywall.tlDay3Detail", defaultValue: "Trial ends — billed \(annualPrice)/yr unless canceled"),
                        showLine: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
        .padding(.top, 10)
    }

    private func timelineRow(icon: String, filled: Bool, title: String, detail: String, showLine: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(filled ? .white : Color.inkSecondary)
                    .frame(width: 24, height: 24)
                    .background(filled ? Color.brand : Color.fillMuted, in: Circle())
                if showLine {
                    Rectangle().fill(Color.hairline).frame(width: 2, height: 18)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.ink)
                Text(detail).font(.caption).foregroundStyle(Color.inkSecondary)
            }
            .padding(.top, 2)
        }
    }

    private var ctaArea: some View {
        VStack(spacing: 10) {
            Button {
                Task { await purchaseSelected() }
            } label: {
                ZStack {
                    if subscription.isPurchasing {
                        ProgressView().tint(.white)
                    } else {
                        Text(ctaTitle).font(.headline.weight(.heavy))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Color.brand.opacity(0.3), radius: 12, y: 6)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(subscription.isPurchasing)
            .accessibilityIdentifier("paywallContinueButton")

            HStack(spacing: 5) {
                Image(systemName: microIcon)
                Text(microcopy)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.inkSecondary)

            if let error = subscription.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            HStack(spacing: 16) {
                Link(String(localized: "settings.terms", defaultValue: "Terms"), destination: URL(string: "https://xinanyang2023-cell.github.io/tablesnap/terms.html")!)
                Link(String(localized: "settings.privacy", defaultValue: "Privacy"), destination: URL(string: "https://xinanyang2023-cell.github.io/tablesnap/privacy.html")!)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.inkSecondary)

            Text(String(localized: "paywall.legal", defaultValue: "Subscriptions auto-renew unless canceled at least 24 hours before the period ends. Manage in Apple ID settings."))
                .font(.system(size: 10))
                .foregroundStyle(Color.inkTertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.canvas.shadow(color: .black.opacity(0.05), radius: 10, y: -4).ignoresSafeArea(edges: .bottom))
    }

    private var ctaTitle: String {
        switch selectedPlan {
        case .annual: return String(localized: "paywall.startTrial", defaultValue: "Start Free Trial")
        case .lifetime: return String(localized: "paywall.unlockForever", defaultValue: "Unlock Forever")
        case .weekly: return String(localized: "paywall.continue", defaultValue: "Continue")
        }
    }

    private var microcopy: String {
        switch selectedPlan {
        case .annual: return String(localized: "paywall.microAnnual", defaultValue: "No payment due today · Cancel anytime")
        case .lifetime: return String(localized: "paywall.microLifetime", defaultValue: "One-time purchase · No subscription")
        case .weekly: return String(localized: "paywall.microWeekly", defaultValue: "Renews weekly · Cancel anytime")
        }
    }

    private var microIcon: String {
        switch selectedPlan {
        case .annual: return "checkmark.shield.fill"
        case .lifetime: return "lock.fill"
        case .weekly: return "arrow.clockwise"
        }
    }

    private func purchaseSelected() async {
        let target: Product? = switch selectedPlan {
        case .annual: subscription.annualProduct
        case .weekly: subscription.weeklyProduct
        case .lifetime: subscription.lifetimeProduct
        }
        if let target {
            if await subscription.purchase(target) {
                Haptics.success()
                dismiss()
            }
        } else {
            await subscription.loadProducts()
        }
    }
}
