//
//  RevenueCatConfiguration.swift
//  CmdReopen
//
//  Created by Codex on 2026/4/26.
//

import Foundation
import KikiCommerceCore
import KikiRevenueCat

extension CommercePlan {
    /// Command Reopen's win-back plan. Same entitlement as `.lifetime`, lower
    /// price, offered only when the trial ended without a purchase.
    nonisolated static let winbackLifetime = CommercePlan("winbackLifetime")
}

enum RevenueCatConfiguration {
    nonisolated static let apiKeyInfoKey = "CmdReopenRevenueCatAPIKey"
    nonisolated static var apiKey: String {
        let configuredKey = (Bundle.main.object(forInfoDictionaryKey: apiKeyInfoKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let configuredKey, !configuredKey.isEmpty {
            return configuredKey
        }

        return ""
    }
    nonisolated static let entitlementIdentifier = "command reopen Pro"
    nonisolated static let offeringIdentifier = "default"
    nonisolated static let yearlyProductIdentifier = "com.dev.kkuk.CommandReopen.yearly"
    nonisolated static let lifetimeProductIdentifier = "com.dev.kkuk.CommandReopen.lifetime"
    /// The win-back SKU: the same lifetime unlock at a lower price, sold only from
    /// the retention card during its two-day window. A separate product
    /// rather than a code because macOS has no in-app redemption sheet — a
    /// code would send the user hunting for the App Store's redeem screen at
    /// the exact moment they are already leaving.
    nonisolated static let winbackLifetimeProductIdentifier = "com.dev.kkuk.CommandReopen.lifetime20"
    nonisolated static let grandfatheringCutoffVersion = "1.2.0"
    /// Trial length for installs that first launch on 1.5.3 or later. Installs
    /// from 1.5.2 already stored 2 days and keep them.
    nonisolated static let trialDuration: TimeInterval = 7 * 24 * 60 * 60
    /// Trial length of installs that already had a trial before 1.5.2. They
    /// keep the 14 days they were promised when it started.
    nonisolated static let legacyTrialDuration: TimeInterval = 14 * 24 * 60 * 60
    nonisolated static let trialDurationDaysKey = "cmdreopenTrialDurationDays"

    /// The trial length this install is entitled to, decided once and stored.
    ///
    /// An install that already has a trial start date predates the stored
    /// decision and keeps 14 days; any other install gets the current length.
    /// An install that stored a length (2 days on 1.5.2) keeps it. The answer is
    /// written on first resolution so it cannot change when the start date
    /// is written later. Call after legacy key migration.
    nonisolated static func resolveTrialDuration(defaults: UserDefaults) -> TimeInterval {
        if let storedDays = defaults.object(forKey: trialDurationDaysKey) as? Int, storedDays > 0 {
            return TimeInterval(storedDays) * 24 * 60 * 60
        }

        let isExistingTrial = defaults.object(forKey: "cmdreopenTrialStartDate") != nil
        let duration = isExistingTrial ? legacyTrialDuration : trialDuration
        defaults.set(Int(duration / (24 * 60 * 60)), forKey: trialDurationDaysKey)
        return duration
    }

    nonisolated static var commerceConfiguration: CommerceConfiguration {
        CommerceConfiguration(
            entitlementIdentifier: entitlementIdentifier,
            productIdentifiers: [
                .yearly: yearlyProductIdentifier,
                .lifetime: lifetimeProductIdentifier,
                .winbackLifetime: winbackLifetimeProductIdentifier
            ],
            entitlementMatchingPolicy: .configuredEntitlementOrProductOnly,
            legacyPaidApp: .grandfatheredPaidApp(
                cutoffOriginalAppVersion: grandfatheringCutoffVersion,
                entitlementIdentifier: entitlementIdentifier,
                mapsToPlan: .lifetime,
                productIdentifier: lifetimeProductIdentifier
            ),
            logSubsystem: Bundle.main.bundleIdentifier ?? "com.dev.kkuk.CmdReopen",
            logCategory: "Purchase"
        )
    }

    nonisolated static func providerConfiguration(postHogUserID: String? = nil) -> KikiRevenueCat.RevenueCatConfiguration {
        KikiRevenueCat.RevenueCatConfiguration(
            apiKey: apiKey,
            offeringIdentifier: offeringIdentifier,
            postHogUserID: postHogUserID
        )
    }

    nonisolated static var accessConfiguration: KikiAccessConfiguration {
        accessConfiguration(trialDuration: trialDuration)
    }

    nonisolated static func accessConfiguration(trialDuration: TimeInterval) -> KikiAccessConfiguration {
        KikiAccessConfiguration(
            plans: [
                KikiAccessPlan(
                    id: CommercePlan.yearly.rawValue,
                    commercePlan: .yearly,
                    title: String(localized: "Yearly"),
                    fallbackDisplayPrice: "$5.99",
                    billingDetail: String(localized: "per year"),
                    subtitle: String(localized: "Auto-renews annually")
                ),
                KikiAccessPlan(
                    id: CommercePlan.lifetime.rawValue,
                    commercePlan: .lifetime,
                    title: String(localized: "Lifetime"),
                    fallbackDisplayPrice: "$10.99",
                    billingDetail: String(localized: "once"),
                    subtitle: String(localized: "Pay once, use forever")
                ),
                // Sold only from the retention card; `visiblePaywallPlanIDs`
                // keeps it off the regular paywall so the discount never sits
                // beside the price it undercuts.
                KikiAccessPlan(
                    id: CommercePlan.winbackLifetime.rawValue,
                    commercePlan: .winbackLifetime,
                    title: String(localized: "Lifetime"),
                    fallbackDisplayPrice: "$8.79",
                    billingDetail: String(localized: "once"),
                    subtitle: String(localized: "Pay once, use forever")
                )
            ],
            defaultPlanID: CommercePlan.lifetime.rawValue,
            commerceConfiguration: commerceConfiguration,
            // Onboarding's last step starts the trial; leaving onboarding
            // without a choice starts it too (D-013).
            trialPolicy: .time(duration: trialDuration, startsOn: .explicit),
            storageKeys: KikiAccessStorageKeys(
                trialStartedAt: "cmdreopenTrialStartDate",
                debugProAccessOverride: "CmdReopen.Access.debugOverride",
                usageCountPrefix: "CmdReopen.Access.usage"
            )
        )
    }

    /// Plans the regular paywall lists. Excludes the win-back SKU, which is
    /// sold only from the retention card.
    nonisolated static var visiblePaywallPlanIDs: [String] {
        [CommercePlan.lifetime.rawValue]
    }
}
