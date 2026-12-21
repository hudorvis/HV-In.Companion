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
        ZStack {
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

    private var storeDetails: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "In.Companion \(version) (\(build))\n\(access.appPurchaseDetails)\n\(access.catalogDetails)"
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

                if let full = access.unlockProduct, access.status.canPurchaseApp {
                    Text("Full access is a one-time purchase of \(full.displayPrice). The trial never charges automatically.")
                }
                if access.status == .ready {
                    Button("Start Free Trial") { Task { await access.startTrial() } }
                        .buttonStyle(.borderedProminent)
                        .tint(.yellow)
                }
                if access.status.canPurchaseApp {
                    Button("Purchase App") { Task { await access.purchaseApp() } }
                        .buttonStyle(.borderedProminent)
                }
                Button("Restore Purchase") { Task { await access.restore() } }
                Button("Retry App Store") { Task { await access.retryStore() } }
                if access.busy { ProgressView() }
                DisclosureGroup("App Store details") {
                    Text(storeDetails)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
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
