import StoreKit
import SwiftUI

enum ProTier: Int {
    case none = 0
    case devicePro = 1
    case sync = 2
}

@MainActor
@Observable
final class PurchaseManager {
    static let shared = PurchaseManager()

    private(set) var tier: ProTier = .none
    private(set) var isLoading: Bool = false
    private(set) var error: String?

    var isPro: Bool { tier != .none }
    var isSync: Bool { tier == .sync }

    #if os(iOS)
    private let deviceProProductID = "com.george.river.pro"
    #elseif os(macOS)
    private let deviceProProductID = "com.george.river.mac.pro"
    #else
    private let deviceProProductID = "com.george.river.pro"
    #endif
    private let syncProductID = "com.george.river.sync"

    private(set) var hasCheckedEntitlements = false
    #if DEBUG
    let debugTier: ProTier = .devicePro
    #endif

    private init() {
        #if DEBUG
        if debugTier != .none {
            tier = debugTier
            hasCheckedEntitlements = true
            return
        }
        #endif
        Task { await checkPurchaseStatus() }
        observeTransactionUpdates()
    }

    // MARK: - Status Check

    func checkPurchaseStatus() async {
        defer { hasCheckedEntitlements = true }
        #if DEBUG
        if debugTier != .none {
            tier = debugTier
            return
        }
        #endif

        var highest: ProTier = .none
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil {
                if transaction.productID == syncProductID {
                    highest = .sync
                    break
                } else if transaction.productID == deviceProProductID && highest == .none {
                    highest = .devicePro
                }
            }
        }
        tier = highest
    }

    // MARK: - Purchase

    func purchaseDevicePro() async {
        await purchase(productID: deviceProProductID)
    }

    func purchaseSync() async {
        await purchase(productID: syncProductID)
    }

    private func purchase(productID: String) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: [productID])
            guard let product = products.first else {
                error = "Product not available."
                return
            }
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await checkPurchaseStatus()
                } else {
                    error = "Apple couldn’t verify this purchase. Try restoring purchases."
                }
            case .userCancelled:
                break
            case .pending:
                await MainActor.run { error = "Purchase is pending approval." }
            @unknown default:
                break
            }
        } catch {
            await MainActor.run { self.error = error.localizedDescription }
        }
    }

    // MARK: - Restore

    func restorePurchases() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            try await AppStore.sync()
            await checkPurchaseStatus()
        } catch {
            await MainActor.run { self.error = "Restore failed: \(error.localizedDescription)" }
        }
    }

    // MARK: - Transaction Updates

    private func observeTransactionUpdates() {
        Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await checkPurchaseStatus()
                }
            }
        }
    }
}

// MARK: - Pro Feature Lock View (iOS only)

#if os(iOS)
struct ProFeatureLock: View {
    let feature: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(AppColors.focusBlue)
                Text(feature)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textSecondary)
                Spacer()
                Text("Pro")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColors.focusBlue)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(AppColors.focusBlueSoft)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
#endif
