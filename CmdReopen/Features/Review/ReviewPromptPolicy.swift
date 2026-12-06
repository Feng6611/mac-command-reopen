import AppKit
import Foundation
import KikiReview

protocol AppReviewPrompting {
    @MainActor
    func requestSystemReview() -> CommandReopenEvent.ReviewHost
}

enum ReviewPromptTrigger: Equatable {
    /// A purchase is a high-confidence moment of customer satisfaction and
    /// does not require reopen-count, active-day, or cooldown thresholds.
    case purchaseCompleted
    case statsOpened
    case settingsOpened
    /// Fired after a natural pause following a successful reopen, reaching
    /// satisfied background users who rarely open Settings.
    case reopenMilestone

    var requiresEngagementHistory: Bool {
        self != .purchaseCompleted
    }

    var analyticsLabel: CommandReopenEvent.ReviewTriggerLabel {
        switch self {
        case .purchaseCompleted: .purchaseCompleted
        case .statsOpened: .statsOpened
        case .settingsOpened: .settingsOpened
        case .reopenMilestone: .reopenMilestone
        }
    }
}

@MainActor
final class StoreKitAppReviewPrompter: AppReviewPrompting {
    func requestSystemReview() -> CommandReopenEvent.ReviewHost {
        let hostViewController = NSApp.keyWindow?.contentViewController
            ?? NSApp.windows.first(where: { $0.isVisible && $0.contentViewController != nil })?.contentViewController
        KikiSystemReviewRequest.request(in: hostViewController)
        return hostViewController != nil ? .window : .legacy
    }
}

/// Owns App Store review request pacing and persisted request history, backed
/// by `KikiReviewRequestPolicy` and StoreKit's native prompt only.
@MainActor
final class ReviewPromptPolicy {
    enum Constants {
        static let minimumSuccessfulReopens = 10
        static let minimumActiveDays = 2
        /// Progressive cooldown between non-purchase system review requests:
        /// 2 days after the 1st request, 7 days after the 2nd request.
        static let firstRetryInterval: TimeInterval = 2 * 24 * 60 * 60
        static let secondRetryInterval: TimeInterval = 7 * 24 * 60 * 60
        static let maximumRequestsPerYear = 3
        static let rollingWindow: TimeInterval = 365 * 24 * 60 * 60
        /// Pre-1.5.7 `.applicationLaunched` burned 3 requests within days;
        /// collapse bursts narrower than 14 days during one-time migration.
        static let legacyBurstWindow: TimeInterval = 14 * 24 * 60 * 60
        static let requestTimestampsKey = "cmdreopenReviewPromptRequestTimestamps"
        static let lastRequestedVersionKey = "cmdreopenReviewPromptLastRequestedVersion"
        static let migratedHistoryKey = "cmdreopenReviewPromptMigratedHistory"
        static let migratedBurstKey = "cmdreopenReviewPromptMigratedV157Burst"
        static let legacyCustomPromptShownKey = "cmdreopenCustomReviewPromptShown"

        // Previous builds stored milestones rather than dates. Retain these
        // keys only to migrate their request count into the rolling cap.
        static let promptedMilestonesKey = "cmdreopenReviewPromptedReopenMilestones"
        static let legacyPromptedMilestonesKey = "comtabReviewPromptedReopenMilestones"
    }

    private let defaults: UserDefaults
    private let distributionChannel: DistributionChannel
    private let appReviewPrompter: any AppReviewPrompting
    private let isAudienceEligible: @MainActor () -> Bool
    private var currentNow: Date = Date()
    private lazy var kikiPolicy: KikiReviewRequestPolicy = {
        KikiReviewRequestPolicy(
            rules: KikiReviewRequestRules(
                minimumQualifyingEvents: Constants.minimumSuccessfulReopens,
                minimumInterval: Constants.firstRetryInterval,
                maximumRequestsPerYear: Constants.maximumRequestsPerYear,
                // Let StoreKit suppress repeat prompts once the user rates this
                // version, while allowing a "Not Now" user to be asked again
                // after the progressive 2d/7d cooldown without waiting for a new build.
                oncePerAppVersion: false
            ),
            defaults: defaults,
            keys: KikiReviewRequestStorageKeys(
                requestTimestamps: Constants.requestTimestampsKey,
                lastRequestedVersion: Constants.lastRequestedVersionKey
            ),
            now: { [weak self] in self?.currentNow ?? Date() }
        )
    }()

    /// - Parameter isAudienceEligible: whether the app is working for this user
    ///   right now. An expired trial has switched the feature off and has just
    ///   been shown a paywall; asking that user for a review invites a rating
    ///   of the price rather than the product.
    init(
        defaults: UserDefaults = .standard,
        distributionChannel: DistributionChannel = .current,
        appReviewPrompter: (any AppReviewPrompting)? = nil,
        isAudienceEligible: @escaping @MainActor () -> Bool = { true }
    ) {
        self.defaults = defaults
        self.distributionChannel = distributionChannel
        self.appReviewPrompter = appReviewPrompter ?? StoreKitAppReviewPrompter()
        self.isAudienceEligible = isAudienceEligible
    }

    /// Called during store initialization, after its snapshot migration.
    func migrateLegacyHistoryIfNeeded() {
        Self.migrateArray(
            defaults: defaults,
            from: Constants.legacyPromptedMilestonesKey,
            to: Constants.promptedMilestonesKey
        )
        let migratedFromLegacyMilestones = Self.migrateReviewPromptHistoryIfNeeded(defaults: defaults)
        if migratedFromLegacyMilestones {
            // Synthetic timestamps migrated from milestone-only history represent
            // valid prior prompts, not a pre-1.5.7 launch burst.
            defaults.set(true, forKey: Constants.migratedBurstKey)
            defaults.removeObject(forKey: Constants.legacyCustomPromptShownKey)
        } else {
            Self.migrateLaunchBurstHistoryIfNeeded(defaults: defaults)
        }
    }

    /// Requests an App Store review via StoreKit's system prompt only.
    /// StoreKit may still decide not to display the dialog.
    @discardableResult
    func requestReviewIfEligible(
        for trigger: ReviewPromptTrigger,
        totalSuccessfulReopens: Int,
        activeDays: Int,
        now: Date = Date()
    ) -> Bool {
        guard distributionChannel == .appStore else {
            return false
        }

        currentNow = now
        let audienceEligible = isAudienceEligible()
        guard audienceEligible else {
            return false
        }

        if trigger.requiresEngagementHistory {
            guard activeDays >= Constants.minimumActiveDays else {
                return false
            }
            guard !isWithinProgressiveCooldown(now: now) else {
                return false
            }
            guard kikiPolicy.evaluate(
                qualifyingEvents: totalSuccessfulReopens,
                isAudienceEligible: true
            ) == .request else {
                return false
            }
        } else {
            // Purchase completion is a deliberate moment of satisfaction:
            // bypass engagement and 2d/7d cooldown, while still enforcing
            // once-per-launch and the rolling 3/year cap. Check the annual cap
            // explicitly because Kiki evaluates `tooSoon` before `yearlyLimitReached`.
            guard recentRequestCount(now: now) < Constants.maximumRequestsPerYear else {
                return false
            }
            let decision = kikiPolicy.evaluate(
                qualifyingEvents: Constants.minimumSuccessfulReopens,
                isAudienceEligible: true
            )
            switch decision {
            case .request, .skip(.tooSoon):
                break
            case .skip:
                return false
            }
        }

        kikiPolicy.recordRequest()
        let host = appReviewPrompter.requestSystemReview()
        CommandReopenAnalytics.track(CommandReopenEvent.reviewPromptRequested(
            trigger: trigger.analyticsLabel,
            host: host,
            reopenCount: totalSuccessfulReopens,
            activeDays: activeDays
        ))
        return true
    }

#if DEBUG
    /// Triggers the native StoreKit system review sheet directly for local
    /// verification without consuming production quota or cooldown state.
    func requestSystemReviewForDebug() {
        _ = appReviewPrompter.requestSystemReview()
    }
#endif

    private func recentRequestTimestamps(now: Date) -> [Double] {
        let current = now.timeIntervalSince1970
        return (defaults.array(forKey: Constants.requestTimestampsKey) as? [Double] ?? [])
            .filter { current - $0 < Constants.rollingWindow }
    }

    private func recentRequestCount(now: Date) -> Int {
        recentRequestTimestamps(now: now).count
    }

    private func isWithinProgressiveCooldown(now: Date) -> Bool {
        let current = now.timeIntervalSince1970
        let recent = recentRequestTimestamps(now: now)
        guard let last = recent.max() else {
            return false
        }
        let requiredInterval = recent.count >= 2
            ? Constants.secondRetryInterval
            : Constants.firstRetryInterval
        return current - last < requiredInterval
    }

    private static func migrateArray(defaults: UserDefaults, from legacyKey: String, to currentKey: String) {
        guard defaults.object(forKey: currentKey) == nil,
              let legacyValue = defaults.array(forKey: legacyKey) else {
            return
        }

        defaults.set(legacyValue, forKey: currentKey)
        defaults.removeObject(forKey: legacyKey)
    }

    @discardableResult
    private static func migrateReviewPromptHistoryIfNeeded(defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: Constants.migratedHistoryKey) else {
            return false
        }

        defer { defaults.set(true, forKey: Constants.migratedHistoryKey) }

        guard defaults.object(forKey: Constants.requestTimestampsKey) == nil else {
            return false
        }

        let legacyRequestCount = min(
            Constants.maximumRequestsPerYear,
            (defaults.array(forKey: Constants.promptedMilestonesKey) as? [Int] ?? []).count
        )
        guard legacyRequestCount > 0 else {
            return false
        }

        let timestamp = Date().timeIntervalSince1970
        defaults.set(
            Array(repeating: timestamp, count: legacyRequestCount),
            forKey: Constants.requestTimestampsKey
        )
        return true
    }

    /// Earlier releases fired `.applicationLaunched` with no cooldown interval,
    /// burning multiple annual timestamps within days while no window was open.
    /// Collapse any rapid cluster (consecutive requests < 14 days apart) to the
    /// newest timestamp in that cluster so older legitimate history stays intact
    /// while burned slots are recovered.
    private static func migrateLaunchBurstHistoryIfNeeded(defaults: UserDefaults) {
        guard !defaults.bool(forKey: Constants.migratedBurstKey) else {
            return
        }
        defer { defaults.set(true, forKey: Constants.migratedBurstKey) }

        defaults.removeObject(forKey: Constants.legacyCustomPromptShownKey)

        guard let timestamps = defaults.array(forKey: Constants.requestTimestampsKey) as? [Double],
              timestamps.count >= 2 else {
            return
        }

        let sorted = timestamps.sorted()
        var collapsed: [Double] = []
        for ts in sorted {
            if let last = collapsed.last, ts - last < Constants.legacyBurstWindow {
                collapsed[collapsed.count - 1] = ts
            } else {
                collapsed.append(ts)
            }
        }
        if collapsed.count != timestamps.count {
            defaults.set(collapsed, forKey: Constants.requestTimestampsKey)
        }
    }
}
