import Combine
import Foundation
import StoreKit

@MainActor
final class CompanionAccess: ObservableObject {
    static let trialID = "au.h-v.in.companion.trial"
    static let unlockID = "au.h-v.in.companion.full"

    @Published private(set) var status: CompanionAccessStatus = .checking
    @Published private(set) var trialProduct: Product?
    @Published private(set) var unlockProduct: Product?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var catalogDetails = "Checking the App Store…"
    @Published private(set) var appPurchaseDetails = "Checking App Store purchase history…"

    private var refreshGeneration = 0
    private var catalogGeneration = 0
    private var latestObservedDate = Date.distantPast

    func run() async {
        async let initialRefresh: Void = refresh()
        async let products: Void = loadInitialProducts()
        async let updates: Void = listenForUpdates()
        _ = await (initialRefresh, products, updates)
    }

    private func listenForUpdates() async {
        for await result in StoreKit.Transaction.updates {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.trialID || transaction.productID == Self.unlockID
            else { continue }
            await refresh()
            await transaction.finish()
        }
    }

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        var hasUnlock = false
        var trialStart: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productType == .nonConsumable,
                  transaction.revocationDate == nil else { continue }
            switch transaction.productID {
            case Self.unlockID:
                hasUnlock = true
            case Self.trialID:
                // A restored transaction must preserve the original start date.
                trialStart = min(trialStart ?? .distantFuture, transaction.originalPurchaseDate)
                latestObservedDate = max(latestObservedDate, transaction.signedDate)
            default:
                break
            }
        }

        var appBuild: String?
        var productionApp = false
        var purchaseDetails = hasUnlock ? "Full Access verified." : "App purchase could not be verified."
        if !hasUnlock, let activation = try? await AppTransaction.shared,
           case .verified(let appTransaction) = activation {
            appBuild = appTransaction.originalAppVersion
            productionApp = appTransaction.environment == .production
            purchaseDetails = "\(String(describing: appTransaction.environment)) · Original app build \(appTransaction.originalAppVersion)"
        }

        guard generation == refreshGeneration, !Task.isCancelled else { return }
        appPurchaseDetails = purchaseDetails
        status = CompanionAccessStatus.resolve(
            hasUnlock: hasUnlock, originalBuild: appBuild, productionApp: productionApp,
            trialStart: trialStart, now: observedNow
        )
    }

    func permitsControl() -> Bool {
        status.permitsControl(at: observedNow)
    }

    private var observedNow: Date {
        latestObservedDate = max(latestObservedDate, Date())
        return latestObservedDate
    }

    func monitorExpiration(_ status: CompanionAccessStatus) async {
        guard case .trial(let end) = status else { return }
        while !Task.isCancelled {
            let remaining = end.timeIntervalSince(observedNow)
            if remaining <= 0 {
                if self.status == status { self.status = .expired }
                return
            }
            do {
                try await Task.sleep(for: .seconds(min(remaining, 15)))
            } catch {
                return
            }
        }
    }

    private var trialProductsAreValid: Bool {
        trialProduct?.price == .zero && unlockProduct != nil
    }

    private func loadInitialProducts() async {
        try? await loadProducts()
    }

    private func loadProducts() async throws {
        catalogGeneration += 1
        let generation = catalogGeneration
        do {
            let products = try await Product.products(for: [Self.trialID, Self.unlockID])
            guard generation == catalogGeneration, !Task.isCancelled else { return }
            trialProduct = products.first { $0.id == Self.trialID && $0.type == .nonConsumable }
            unlockProduct = products.first { $0.id == Self.unlockID && $0.type == .nonConsumable }
            catalogDetails = [Self.trialID, Self.unlockID].map { id in
                guard let product = products.first(where: { $0.id == id }) else {
                    return "\(id) · Apple didn’t return this product"
                }
                let type = product.type == .nonConsumable ? "Non-consumable" : "Unexpected product type"
                return "\(id) · \(type) · \(product.displayPrice)"
            }.joined(separator: "\n")
        } catch {
            if generation == catalogGeneration, !Task.isCancelled {
                let error = error as NSError
                catalogDetails = "App Store product request failed (\(error.domain) \(error.code))."
            }
            throw error
        }
    }

    func startTrial() async {
        guard !busy, status == .ready else { return }
        busy = true
        message = nil
        defer { busy = false }

        if !trialProductsAreValid {
            do {
                try await loadProducts()
                guard status == .ready else { return }
                // Let users read the newly loaded Full Access price before starting.
                message = trialProductsAreValid
                    ? "The price has loaded. Tap Start Free Trial to continue."
                    : "The App Store hasn’t provided a free trial and Full Access price yet."
            } catch {
                message = "Couldn’t connect to the App Store. Please try again."
            }
            return
        }

        if let trialProduct { await purchase(trialProduct) }
    }

    func purchaseApp() async {
        guard !busy, status.canPurchaseApp else { return }
        busy = true
        message = nil
        defer { busy = false }

        if unlockProduct == nil {
            do {
                try await loadProducts()
            } catch {
                message = "Couldn’t connect to the App Store. Please try again."
                return
            }
        }

        guard status.canPurchaseApp else { return }
        guard let unlockProduct else {
            message = "Full Access is unavailable from the App Store right now."
            return
        }
        await purchase(unlockProduct)
    }

    private func purchase(_ product: Product) async {
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      transaction.productID == product.id,
                      transaction.productType == .nonConsumable,
                      transaction.revocationDate == nil else {
                    message = "The App Store transaction could not be verified."
                    return
                }
                await refresh()
                await transaction.finish()
            case .pending:
                message = "Waiting for App Store purchase approval."
            case .userCancelled:
                break
            @unknown default:
                message = "The App Store hasn’t confirmed the purchase yet."
            }
        } catch {
            message = "The purchase could not be completed. Please try again."
        }
    }

    func restore() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refreshStoreAccess()
            if status.canPurchaseApp { try? await loadProducts() }
            switch status {
            case .ready:
                message = "No previous In.Companion purchase or trial was found."
            case .expired:
                message = "Your trial was restored and has already ended."
            case .unavailable:
                message = "The App Store couldn’t verify your access. Please try again."
            default:
                break
            }
        } catch {
            message = "The App Store could not restore purchases. Please try again."
        }
    }

    func retryStore() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }

        await refreshStoreAccess()
        do {
            try await loadProducts()
            if status == .unavailable {
                message = "The App Store couldn’t verify your access. Please try again."
            } else if status.canPurchaseApp && unlockProduct == nil {
                message = "Full Access is unavailable from the App Store right now."
            } else if status == .ready && !trialProductsAreValid {
                message = "The free trial is unavailable from the App Store right now."
            }
        } catch {
            message = "Couldn’t connect to the App Store. Please try again."
        }
    }

    private func refreshStoreAccess() async {
        await refresh()
        if status == .unavailable {
            _ = try? await AppTransaction.refresh()
            await refresh()
        }
    }
}
