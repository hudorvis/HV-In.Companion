import StoreKit
import SwiftUI

@MainActor
final class CompanionAccess: ObservableObject {
    static let trialID = "au.h-v.in.companion.trial"
    static let unlockID = "au.h-v.in.companion.full"

    @Published private(set) var status: CompanionAccessStatus = .checking
    @Published private(set) var trialProduct: Product?
    @Published private(set) var unlockProduct: Product?
    @Published private(set) var busy = false
    @Published private(set) var message: String?

    private var refreshGeneration = 0
    private var latestObservedDate = Date.distantPast

    func run() async {
        async let initialRefresh: Void = refresh()
        async let products: Void = loadProducts()
        async let updates: Void = listenForUpdates()
        _ = await (initialRefresh, products, updates)
    }

    private func listenForUpdates() async {
        for await result in Transaction.updates {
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
        for await result in Transaction.currentEntitlements {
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
        if !hasUnlock, let activation = try? await AppTransaction.shared,
           case .verified(let appTransaction) = activation {
            appBuild = appTransaction.originalAppVersion
            productionApp = appTransaction.environment == .production
        }

        guard generation == refreshGeneration, !Task.isCancelled else { return }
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

    func loadProducts() async {
        do {
            let products = try await Product.products(for: [Self.trialID, Self.unlockID])
            trialProduct = products.first { $0.id == Self.trialID && $0.type == .nonConsumable }
            unlockProduct = products.first { $0.id == Self.unlockID && $0.type == .nonConsumable }
        } catch {
            message = "The App Store is unavailable. Please try again."
        }
    }

    func purchase(_ product: Product) async {
        guard !busy else { return }
        switch product.id {
        case Self.trialID:
            guard status == .ready, product.price == .zero, unlockProduct != nil else { return }
        case Self.unlockID:
            guard status == .ready || status == .expired else { return }
        default:
            return
        }
        busy = true
        message = nil
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      transaction.productID == product.id else {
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
            await refresh()
            if status == .unavailable {
                _ = try? await AppTransaction.refresh()
                await refresh()
            }
            await loadProducts()
            if status == .ready { message = "No previous In.Companion purchase or trial was found." }
        } catch {
            message = "The App Store could not restore purchases. Please try again."
        }
    }
}

