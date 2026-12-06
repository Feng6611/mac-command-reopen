import Defaults
import Foundation
import KikiAnalytics
#if APPSTORE
import KikiCommerceCore
#endif

/// Owns the long-lived application graph. Compatibility `shared` properties
/// forward here; they never construct a second mutable service.
@MainActor
final class AppComposition {
    static let shared = AppComposition()

    lazy var accessController = AppAccessController.makeDefault()
    lazy var analytics: KikiAnalytics = CommandReopenAnalytics.make(
        entitlementState: { [weak self] in self?.accessController.entitlementState ?? .expired },
        trialNotStarted: { [weak self] in self?.isTrialNotStarted ?? false }
    )

    /// Read only after commerce has loaded, so tracking an event never
    /// constructs the access model ahead of the launch order.
    private var isTrialNotStarted: Bool {
#if APPSTORE
        accessController.hasLoadedCommerceStateSource && commandAccess.status == .notStarted
#else
        false
#endif
    }
    private var milestoneReviewTask: Task<Void, Never>?

    lazy var reopenStats: ReopenStatsStore = {
        let store = ReopenStatsStore(isReviewAudienceEligible: { [weak self] in
            // Only ask someone the app is currently working for.
            self?.accessController.isCoreFeatureAvailable ?? false
        })
        store.onReopenRecorded = { [weak self] todayCount in
            guard let self else { return }
#if APPSTORE
            Task { await self.commandAccess.recordSuccessfulReopen() }
#endif
            self.reopenHints.reopenSucceeded(totalReopens: self.reopenStats.totalSuccessfulReopens)
            self.router.handleTrialUsage(todayReopenCount: todayCount)
            self.scheduleMilestoneReviewRequest()
        }
        return store
    }()

    /// Reaches satisfied background users after a brief natural pause following
    /// a successful reopen, cancelled if another switch starts immediately.
    private func scheduleMilestoneReviewRequest() {
        milestoneReviewTask?.cancel()
        milestoneReviewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled,
                  let self,
                  !OnboardingWindowController.shared.isVisible,
                  !self.settingsNavigation.isPresenting else {
                return
            }
            _ = self.reopenStats.requestReviewIfEligible(for: .reopenMilestone)
        }
    }
    lazy var reopenHints = ReopenHintPresenter(isOnboardingComplete: {
        Defaults[AppDefaults.hasSeenOnboarding]
    })
    lazy var settingsNavigation = SettingsNavigationModel()
    lazy var settingsWindow: SettingsWindowController = SettingsWindowController(navigation: settingsNavigation) { [weak self] in
        Task { await self?.lifecycle.refreshCommerceStateForSettings() }
    }
    lazy var router: AppRouter = AppRouter(
        accessController: accessController,
        prepareSettings: { [weak self] tab, paywall in
            self?.settingsWindow.prepareForSettingsScene(initialTab: tab, presentsPaywall: paywall)
        },
        openSettings: { [weak self] tab, paywall in
            self?.settingsWindow.show(initialTab: tab, presentsPaywall: paywall)
        },
        isSettingsVisible: { [weak self] in
            self?.settingsWindow.isVisible ?? false
        }
    )
    lazy var activationMonitor: ActivationMonitor = ActivationMonitor(
        reopenStatsStore: reopenStats,
        accessController: accessController,
        onExpiredReopenNeeded: { [weak self] in self?.router.handleExpiredAccess(trigger: .activation) },
        onReopenOpportunity: { [weak self] in self?.analytics.track(CommandReopenEvent.reopenOpportunity) },
        onReopenResult: { [weak self] result in self?.analytics.track(CommandReopenEvent.reopenResult(result)) }
    )
    .withLastWindowHandOff { [weak self] appName in
        guard let self else { return }
        self.reopenHints.lastWindowClosed(appName: appName, totalReopens: self.reopenStats.totalSuccessfulReopens)
    }
    lazy var menuBarIconSettings = MenuBarIconSettings.shared
    lazy var statusBar = StatusBarMenuController(iconSettings: menuBarIconSettings)
    lazy var lifecycle: AppLifecycleCoordinator = AppLifecycleCoordinator(
        accessController: accessController,
        statusBarController: statusBar,
        activationMonitor: activationMonitor,
        reopenStatsStore: reopenStats,
        router: router,
        launchSource: SystemLaunchSource(),
        iconSettings: menuBarIconSettings
    )
#if APPSTORE
    lazy var commandAccess: CommandAccessModel = {
#if DEBUG
        if DebugNewInstallSession.isActive {
            let model = CommandAccessModel(
                defaults: DebugNewInstallSession.makeDefaults(),
                postHogUserID: analytics.installationID.uuidString
            )
            model.beginSimulatedNewInstall()
            return model
        }
#endif
        return CommandAccessModel(postHogUserID: analytics.installationID.uuidString)
    }()
    lazy var commerceSource = ProCommerceStateSource(proStatusManager: commandAccess)
#endif
}
