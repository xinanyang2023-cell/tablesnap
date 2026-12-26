import SwiftUI
import StoreKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @EnvironmentObject private var subscription: SubscriptionManager

    @AppStorage("tablesnap.aiEnabled") private var aiEnabled = true
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    membershipCard
                        .padding(.bottom, 22)

                    sectionLabel(String(localized: "settings.engine", defaultValue: "Recognition"))
                    group {
                        row(icon: "sparkles", tint: Color(UIColor(hex: 0x7C3AED)),
                            title: String(localized: "settings.aiPrecision", defaultValue: "AI Precision Mode"),
                            subtitle: String(localized: "settings.aiPrecisionSub", defaultValue: "Best for messy or handwritten tables")) {
                            Toggle("", isOn: $aiEnabled).labelsHidden().tint(Color.brand)
                        }
                    }

                    sectionLabel(String(localized: "settings.privacySection", defaultValue: "Privacy"))
                    group {
                        row(icon: "lock.fill", tint: Color(UIColor(hex: 0x10B981)),
                            title: String(localized: "settings.localOnly", defaultValue: "Stored on this iPhone only"),
                            subtitle: String(localized: "settings.localOnlySub", defaultValue: "Encrypted with Data Protection")) { EmptyView() }
                        divider
                        row(icon: "person.crop.circle.badge.checkmark", tint: Color(UIColor(hex: 0x0EA5E9)),
                            title: String(localized: "settings.noAccount", defaultValue: "No account required"),
                            subtitle: String(localized: "settings.noAccountSub", defaultValue: "We never ask for your email")) { EmptyView() }
                    }

                    sectionLabel(String(localized: "settings.about", defaultValue: "Support"))
                    group {
                        Button { requestReview() } label: {
                            row(icon: "star.fill", tint: Color.proAmber,
                                title: String(localized: "settings.rate", defaultValue: "Rate TableSnap"), subtitle: nil) { chevron }
                        }
                        divider
                        Link(destination: URL(string: "mailto:support@labelforgehq.com")!) {
                            row(icon: "envelope.fill", tint: Color(UIColor(hex: 0x64748B)),
                                title: String(localized: "settings.support", defaultValue: "Contact Support"), subtitle: nil) { chevron }
                        }
                        divider
                        Button { Task { await subscription.restorePurchases() } } label: {
                            row(icon: "arrow.clockwise", tint: .brand,
                                title: String(localized: "paywall.restore", defaultValue: "Restore Purchases"), subtitle: nil) { chevron }
                        }
                    }

                    HStack(spacing: 6) {
                        Text("TableSnap 1.0.0")
                        Text("·")
                        Link(String(localized: "settings.privacy", defaultValue: "Privacy"), destination: URL(string: "https://xinanyang2023-cell.github.io/tablesnap/privacy.html")!)
                        Text("·")
                        Link(String(localized: "settings.terms", defaultValue: "Terms"), destination: URL(string: "https://xinanyang2023-cell.github.io/tablesnap/terms.html")!)
                    }
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(String(localized: "settings.title", defaultValue: "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "common.done", defaultValue: "Done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
        }
    }

    private var membershipCard: some View {
        Button {
            if !subscription.isPro { showPaywall = true }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.title3)
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(subscription.isPro
                         ? String(localized: "settings.proActive", defaultValue: "TableSnap Pro")
                         : String(localized: "settings.upgradeTitle", defaultValue: "Upgrade to Pro"))
                        .font(.body.weight(.heavy))
                    Text(subscription.isPro
                         ? String(localized: "settings.proDesc", defaultValue: "All features unlocked")
                         : String(localized: "settings.freeDesc", defaultValue: "Unlimited scans · Excel export · AI"))
                        .font(.caption)
                        .opacity(0.85)
                }
                Spacer()
                if !subscription.isPro {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color.brand.opacity(0.28), radius: 12, y: 6)
        }
        .buttonStyle(PressableButtonStyle())
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.3)
            .foregroundStyle(Color.inkSecondary)
            .padding(.leading, 6)
            .padding(.bottom, 7)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.hairline.opacity(0.6), lineWidth: 0.5))
            .padding(.bottom, 22)
    }

    private var divider: some View {
        Color.hairline.opacity(0.6).frame(height: 0.5).padding(.leading, 56)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.inkTertiary)
    }

    private func row<Trailing: View>(icon: String, tint: Color, title: String, subtitle: String?, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body).foregroundStyle(Color.ink)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(Color.inkSecondary)
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}
