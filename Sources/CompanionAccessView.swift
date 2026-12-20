import SwiftUI

@MainActor
struct CompanionAccessView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var access = CompanionAccess()

    var body: some View {
        #if DEBUG && APP_STORE_SCREENSHOTS && targetEnvironment(simulator)
        if AppStoreScreenshot.current != nil {
            SurfaceView(trialEnd: nil, allowsNewPress: { true })
        } else {
            gatedContent
        }
        #else
        gatedContent
        #endif
    }

    private var gatedContent: some View {
        Group {
            switch access.status {
            case .unlocked, .trial:
                SurfaceView(trialEnd: access.status.trialEnd, allowsNewPress: { access.permitsControl() })
            case .checking:
                ProgressView("Checking App Store access…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .unavailable, .ready, .expired:
                purchaseScreen
            }
        }
        .background { Color(white: 0.035).ignoresSafeArea() }
        .task { await access.run() }
        .task(id: access.status) { await access.monitorExpiration(access.status) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await access.refresh() }
            }
        }
    }

    private var purchaseScreen: some View {
        ScrollView {
            VStack(spacing: 18) {
                (Text("In") + Text(".").foregroundColor(.yellow) + Text("Companion"))
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                switch access.status {
                case .expired:
                    Text("Your 14-day trial has ended").font(.title2.bold())
                    Text("Unlock In.Companion to reconnect to your servers and control your buttons.")
                case .unavailable:
                    Text("App Store access is unavailable").font(.title2.bold())
                    Text("Connect to the App Store to check your access or restore an earlier purchase.")
                default:
                    Text("Try In.Companion free for 14 days").font(.title2.bold())
                    Text("Connect to Bitfocus Companion, trigger cues and see live button feedback. Connection and button control lock when the trial ends.")
                }

                if let full = access.unlockProduct, access.status != .unavailable {
                    Text("Full access is a one-time purchase of \(full.displayPrice). The trial never charges automatically.")
                    if access.status == .ready, let trial = access.trialProduct, trial.price == .zero {
                        Button("Start Free Trial") { Task { await access.purchase(trial) } }
                            .buttonStyle(.borderedProminent)
                            .tint(.yellow)
                            .foregroundStyle(.black)
                    }
                    Button("Unlock In.Companion · \(full.displayPrice)") {
                        Task { await access.purchase(full) }
                    }
                    .buttonStyle(.bordered)
                }

                Button("Restore Purchases") { Task { await access.restore() } }
                if access.unlockProduct == nil || access.status == .unavailable ||
                    (access.status == .ready && access.trialProduct?.price != .zero) {
                    Button("Retry App Store") {
                        Task {
                            await access.refresh()
                            await access.loadProducts()
                        }
                    }
                }
                if access.busy { ProgressView() }
                if let message = access.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .disabled(access.busy)
            .frame(maxWidth: 440)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}
