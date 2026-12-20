import Foundation

enum CompanionAccessStatus: Equatable {
    static let firstFreeBuild = 1000
    static let trialDuration: TimeInterval = 14 * 24 * 60 * 60

    case checking
    case unavailable
    case ready
    case trial(until: Date)
    case expired
    case unlocked

    static func resolve(hasUnlock: Bool, originalBuild: String?, productionApp: Bool,
                        trialStart: Date?, now: Date) -> Self {
        if hasUnlock { return .unlocked }
        if productionApp, let originalBuild, let build = Int(originalBuild),
           (1..<firstFreeBuild).contains(build) {
            return .unlocked
        }
        if let trialStart {
            let expires = trialStart.addingTimeInterval(trialDuration)
            return now < expires ? .trial(until: expires) : .expired
        }
        return originalBuild == nil ? .unavailable : .ready
    }

    var canPurchaseApp: Bool {
        self == .ready || self == .expired
    }

    var trialEnd: Date? {
        if case .trial(let end) = self { return end }
        return nil
    }

    func permitsControl(at date: Date) -> Bool {
        if self == .unlocked { return true }
        if let trialEnd { return date < trialEnd }
        return false
    }
}
