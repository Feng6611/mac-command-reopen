//
//  AppDefaults.swift
//  CmdReopen
//
//  Created by Codex on 2026/4/29.
//

import Defaults
import Foundation

enum AppDefaults {
    enum RawKey {
        static let featureEnabled = "cmdreopenAutoHelpEnabled"
        static let automaticSwitcherReordering = "cmdreopenAutomaticSwitcherReordering"
        static let excludedBundleIDs = "cmdreopenExcludedBundleIDs"
        static let defaultExcludedBundlesMigrated = "cmdreopenDefaultExcludedBundlesMigrated"
        static let universalControlExcludedMigrated = "cmdreopenUniversalControlExcludedMigrated"
        static let trialStartDate = "cmdreopenTrialStartDate"
        static let hasSeenOnboarding = "cmdreopenHasSeenOnboarding"
        static let didResetLegacyLoginItem = "cmdreopenDidResetLegacyLoginItem"
        static let preferredLanguage = "cmdreopenPreferredLanguage"
        static let showsMenuBarIcon = "cmdreopenShowsMenuBarIcon"
        static let advancedWindowRestoreEnabled = "cmdreopenAdvancedWindowRestoreEnabled"
        static let advancedWindowRestoreAllWindows = "cmdreopenAdvancedWindowRestoreAllWindows"
        static let advancedWindowRestoreDockClickCycle = "cmdreopenAdvancedWindowRestoreDockClickCycle"
        /// When the win-back offer was first presented. The 20%-off window
        /// runs a fixed time from this moment and never reopens; see
        /// `TrialExitOffer`.
        static let winbackOfferFirstShownAt = "cmdreopenWinbackOfferFirstShownAt"
#if DEBUG
        static let pendingOnboardingRelaunch = "cmdreopenPendingOnboardingRelaunch"
        /// Set by Debug Settings to hold the win-back window open without an
        /// expired trial behind it. Read only from DEBUG builds.
        static let winbackDebugForced = "cmdreopenWinbackDebugForced"
#endif
    }

    enum LegacyRawKey {
        static let featureEnabled = "comtabAutoHelpEnabled"
        static let excludedBundleIDs = "comtabExcludedBundleIDs"
        static let defaultExcludedBundlesMigrated = "comtabDefaultExcludedBundlesMigrated"
        static let universalControlExcludedMigrated = "comtabUniversalControlExcludedMigrated"
        static let trialStartDate = "comtabTrialStartDate"
        static let hasSeenOnboarding = "comtabHasSeenOnboarding"
    }

    enum NamespacedLegacyRawKey {
        static let featureEnabled = "com.comtab.autoHelpEnabled"
        static let excludedBundleIDs = "com.comtab.excludedBundleIDs"
        static let defaultExcludedBundlesMigrated = "com.comtab.defaultExcludedBundlesMigrated"
        static let universalControlExcludedMigrated = "com.comtab.universalControlExcludedMigrated"
        static let trialStartDate = "com.comtab.trialStartDate"
        static let hasSeenOnboarding = "com.comtab.hasSeenOnboarding"
    }

    static let featureEnabled = Defaults.Key<Bool>(RawKey.featureEnabled, default: true)
    static let automaticSwitcherReordering = Defaults.Key<Bool>(RawKey.automaticSwitcherReordering, default: true)
    static let excludedBundleIDs = Defaults.Key<[String]>(RawKey.excludedBundleIDs, default: [])
    static let defaultExcludedBundlesMigrated = Defaults.Key<Bool>(RawKey.defaultExcludedBundlesMigrated, default: false)
    static let universalControlExcludedMigrated = Defaults.Key<Bool>(RawKey.universalControlExcludedMigrated, default: false)
    static let trialStartDate = Defaults.Key<Date?>(RawKey.trialStartDate, default: nil)
    static let hasSeenOnboarding = Defaults.Key<Bool>(RawKey.hasSeenOnboarding, default: false)
    /// The menu bar icon is the app's shortcut into Settings, so it is present
    /// until the user asks for a quiet menu bar.
    static let showsMenuBarIcon = Defaults.Key<Bool>(RawKey.showsMenuBarIcon, default: true)
    static let advancedWindowRestoreEnabled = Defaults.Key<Bool>(RawKey.advancedWindowRestoreEnabled, default: false)
    static let advancedWindowRestoreAllWindows = Defaults.Key<Bool>(RawKey.advancedWindowRestoreAllWindows, default: false)
    static let advancedWindowRestoreDockClickCycle = Defaults.Key<Bool>(RawKey.advancedWindowRestoreDockClickCycle, default: false)
    static let winbackOfferFirstShownAt = Defaults.Key<Date?>(RawKey.winbackOfferFirstShownAt, default: nil)
#if DEBUG
    static let winbackDebugForced = Defaults.Key<Bool>(RawKey.winbackDebugForced, default: false)
#endif

    static func migrateLegacyKeys(in defaults: UserDefaults = .standard) {
        migrate(from: LegacyRawKey.featureEnabled, to: RawKey.featureEnabled, in: defaults)
        migrate(from: LegacyRawKey.excludedBundleIDs, to: RawKey.excludedBundleIDs, in: defaults)
        migrate(from: LegacyRawKey.defaultExcludedBundlesMigrated, to: RawKey.defaultExcludedBundlesMigrated, in: defaults)
        migrate(from: LegacyRawKey.universalControlExcludedMigrated, to: RawKey.universalControlExcludedMigrated, in: defaults)
        migrate(from: LegacyRawKey.trialStartDate, to: RawKey.trialStartDate, in: defaults)
        migrate(from: LegacyRawKey.hasSeenOnboarding, to: RawKey.hasSeenOnboarding, in: defaults)
        migrate(from: NamespacedLegacyRawKey.featureEnabled, to: RawKey.featureEnabled, in: defaults)
        migrate(from: NamespacedLegacyRawKey.excludedBundleIDs, to: RawKey.excludedBundleIDs, in: defaults)
        migrate(from: NamespacedLegacyRawKey.defaultExcludedBundlesMigrated, to: RawKey.defaultExcludedBundlesMigrated, in: defaults)
        migrate(from: NamespacedLegacyRawKey.universalControlExcludedMigrated, to: RawKey.universalControlExcludedMigrated, in: defaults)
        migrate(from: NamespacedLegacyRawKey.trialStartDate, to: RawKey.trialStartDate, in: defaults)
        migrate(from: NamespacedLegacyRawKey.hasSeenOnboarding, to: RawKey.hasSeenOnboarding, in: defaults)
    }

    private static func migrate(from legacyKey: String, to currentKey: String, in defaults: UserDefaults) {
        guard let legacyValue = defaults.object(forKey: legacyKey) else {
            return
        }

        defaults.set(legacyValue, forKey: currentKey)
        defaults.removeObject(forKey: legacyKey)
    }
}
