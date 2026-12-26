import Foundation
import StoreKit

enum ProProductID: String, CaseIterable {
    case weekly = "com.labelforgehq.tablesnap.pro.weekly"
    case annual = "com.labelforgehq.tablesnap.pro.annual"
    case lifetime = "com.labelforgehq.tablesnap.pro.lifetime"
}

@MainActor
final class SubscriptionManager: ObservableObject {
    @Published var products: [Product] = []
    @Published var isPro: Bool = false
    @Published var isPurchasing: Bool = false
    @Published var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    var annualProduct: Product? {
        products.first { $0.id == ProProductID.annual.rawValue }
    }

    var weeklyProduct: Product? {
        products.first { $0.id == ProProductID.weekly.rawValue }
    }

    var lifetimeProduct: Product? {
        products.first { $0.id == ProProductID.lifetime.rawValue }
    }

    func loadProducts() async {
        do {
            let ids = ProProductID.allCases.map(\.rawValue)
            let fetched = try await Product.products(for: ids)
            self.products = fetched.sorted { $0.price < $1.price }
        } catch {
            // Keep UI graceful with fallback display labels if offline
        }
    }

    func refreshEntitlements() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if ProProductID(rawValue: transaction.productID) != nil && transaction.revocationDate == nil {
                    unlocked = true
                    break
                }
            }
        }
        self.isPro = unlocked
    }

    func purchase(_ product: Product) async -> Bool {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    return true
                } else {
                    errorMessage = String(localized: "paywall.verifyFailed", defaultValue: "Could not verify purchase.")
                    return false
                }
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restorePurchases() async {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
