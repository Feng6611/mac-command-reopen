//
//  OnboardingView.swift
//  CmdReopen
//
//  Created by CHEN on 2026/3/28.
//

import AppKit
import Combine
import ConfettiSwiftUI
import KikiAnalytics
import KikiOnboarding
import SwiftUI
import os
#if APPSTORE
import KikiCommerceCore
#endif

// MARK: - Flow

@MainActor
enum CommandReopenOnboardingFlow {
    static let windowSize = CGSize(width: 680, height: 600)
#if APPSTORE
    static let stepCount = 5
#else
    static let stepCount = 4
#endif

    enum StepID {
        static let welcome = "welcome"
        static let tryMinimize = "tryMinimize"
        static let success = "success"
        static let finish = "finish"
        static let paywall = "paywall"
    }

    static var tryMinimizeStepID: String { "custom.\(StepID.tryMinimize)" }

    static func makeCoordinator(
        tryMinimizeModel: OnboardingTryMinimizeModel,
        onMinimize: @escaping () -> Void,
        onSkipDemo: @escaping () -> Void,
        onFinished: @escaping @MainActor () -> Void
    ) -> KikiOnboardingCoordinator {
        var steps: [KikiOnboardingStep] = [
            .custom(id: StepID.welcome) { navigation in
                AnyView(WelcomeStepView(navigation: navigation))
            },
            .custom(id: StepID.tryMinimize) { _ in
                AnyView(TryMinimizeStepView(model: tryMinimizeModel, onMinimize: onMinimize, onSkip: onSkipDemo))
            },
            .custom(id: StepID.success) { navigation in
                AnyView(SuccessStepView(model: tryMinimizeModel, navigation: navigation))
            },
            .custom(id: StepID.finish) { navigation in
                AnyView(FinishStepView(navigation: navigation))
            }
        ]
#if APPSTORE
        steps.append(.custom(id: StepID.paywall) { navigation in
            AnyView(PaywallStepView(navigation: navigation))
        })
#endif

        return KikiOnboardingCoordinator(
            configuration: KikiOnboardingConfiguration(
                appName: "Command Reopen",
                steps: steps,
                // Same storage isFirstLaunch uses.
                completionKey: AppDefaults.RawKey.hasSeenOnboarding,
                canSkip: false,
                tint: DS.Colors.brandPrimary,
                // An empty AppKit autosave name disables frame persistence; Kiki 0.10.1 centers the window.
                windowAutosaveName: "",
                windowTitle: AppLanguage.shared.string("Welcome"),
                windowSize: windowSize,
                minimumWindowSize: windowSize,
                closeDisposition: .keepPending
            ),
            onFinished: onFinished
        )
    }
}

/// Onboarding ends on the paywall step, where the trial starts, unless the
/// person already owns Pro.
enum OnboardingPaywallPolicy {
    static func shouldPresentPaywall(ownsPro: Bool) -> Bool { !ownsPro }
}

// MARK: - Step Views

private struct WelcomeStepView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    let navigation: KikiOnboardingNavigation

    var body: some View {
        KikiOnboardingScaffold(
            appName: "Command Reopen",
            title: AppLanguage.shared.string("Fix Cmd+Tab for minimized and closed windows"),
            bodyText: AppLanguage.shared.string("You minimize a window, Cmd+Tab back — but the window is gone. Command Reopen fixes that."),
            appIcon: NSApp.applicationIconImage,
            primaryAction: KikiOnboardingAction(title: AppLanguage.shared.string("Continue"), action: navigation.advance),
            tint: DS.Colors.brandPrimary,
            size: CommandReopenOnboardingFlow.windowSize,
            stepIndex: 0,
            stepCount: CommandReopenOnboardingFlow.stepCount,
            background: .plain,
            contentAlignment: .centered
        ) {
            OnboardingFlowDiagram()
                .padding(.horizontal, DS.Spacing.xxxl)
                .padding(.top, DS.Spacing.lg)
        }
    }
}

private struct TryMinimizeStepView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    @ObservedObject var model: OnboardingTryMinimizeModel
    let onMinimize: () -> Void
    let onSkip: () -> Void

    var body: some View {
        KikiOnboardingScaffold(
            appName: "Command Reopen",
            title: AppLanguage.shared.string("See it work"),
            appIcon: NSApp.applicationIconImage,
            primaryAction: KikiOnboardingAction(
                title: AppLanguage.shared.string("Minimize This Window"),
                isEnabled: !model.isAttemptingMinimize
            ) {
                guard !model.isAttemptingMinimize else { return }
                model.clearRetryHint()
                onMinimize()
            },
            tint: DS.Colors.brandPrimary,
            size: CommandReopenOnboardingFlow.windowSize,
            stepIndex: 1,
            stepCount: CommandReopenOnboardingFlow.stepCount,
            background: .plain,
            contentAlignment: .centered
        ) {
            VStack(spacing: DS.Spacing.xl) {
                HStack(spacing: DS.Spacing.sm) {
                    keyCap(glyph: "⌘", label: "command")
                    keyCap(glyph: "⇥", label: "tab")
                }
                .padding(.top, DS.Spacing.lg)

                Text(appLanguage.string(localized: "Click below, then press Command-Tab and choose Command Reopen. This window comes right back.",
                    comment: "Onboarding tutorial instruction under the key-cap visual. Does not promise a single key press: the user may need to hold Command and press Tab more than once to reach the app."))
                    .font(.body)
                    .foregroundStyle(.secondary)

                skipButton
            }
            .multilineTextAlignment(.center)
            .animation(.easeInOut(duration: 0.18), value: model.showsStuckOptions)
        }
        .overlay(alignment: .top) {
            if model.showsRetryHint {
                retryHint
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.showsRetryHint)
    }

    /// Key caps drawn like real Apple keyboard keys: opaque key face with a
    /// hard bottom "lip" shadow for depth, the glyph centered above a small
    /// lowercase legend — matching the legend layout of Apple keyboards.
    /// Glyphs and legends stay verbatim across locales, like the keys do.
    private func keyCap(glyph: String, label: String) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(verbatim: glyph)
                .font(.title)
            Spacer(minLength: 0)
            Text(verbatim: label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, DS.Spacing.md)
        .padding(.bottom, DS.Spacing.sm)
        .frame(width: 88, height: 84)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.22), radius: 0.5, y: 1.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(DS.Colors.cardBorder, lineWidth: 1)
        )
    }

    /// The way past the step is there from the start, quietly, so nobody is
    /// trapped behind a gesture they can't complete. After the first time the
    /// user does not come back it becomes a real button. Cmd+Tab keeps working
    /// either way.
    @ViewBuilder
    private var skipButton: some View {
        if model.showsStuckOptions {
            skipButtonBase
                .buttonStyle(.bordered)
                .controlSize(.large)
                .transition(.opacity)
        } else {
            skipButtonBase
                .buttonStyle(.plain)
                .font(.callout)
                .foregroundStyle(.secondary)
                .transition(.opacity)
        }
    }

    private var skipButtonBase: some View {
        Button(appLanguage.string(localized: "Skip This Step",
            comment: "Onboarding: skips the minimize-and-Cmd+Tab tutorial and goes on to the next step.")) {
            onSkip()
        }
    }

    private var retryHint: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "arrow.uturn.backward")
            Text(appLanguage.string("Didn’t come back? No worries — try again."))
        }
        .font(.callout.weight(.medium))
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(DS.Colors.cardBorder, lineWidth: 0.5))
        .padding(.top, DS.Spacing.xl)
    }
}

private struct SuccessStepView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: OnboardingTryMinimizeModel
    let navigation: KikiOnboardingNavigation

    @State private var showsWedge = false
    @State private var confettiTrigger = 0

    var body: some View {
        KikiOnboardingScaffold(
            appName: "Command Reopen",
            // Someone who skipped the tutorial has not seen it work: the same
            // page, without the claim and without the celebration.
            title: model.demoWasSkipped
                ? appLanguage.string(localized: "Try it anytime",
                    comment: "Onboarding success step title for someone who skipped the minimize tutorial.")
                : AppLanguage.shared.string("It works!"),
            bodyText: model.demoWasSkipped
                ? appLanguage.string(localized: "Minimize any window, then press Command-Tab — Command Reopen brings it back.",
                    comment: "Onboarding success step subtitle for someone who skipped the minimize tutorial.")
                : AppLanguage.shared.string("Cmd+Tab now brings your windows back."),
            appIcon: NSApp.applicationIconImage,
            primaryAction: KikiOnboardingAction(title: AppLanguage.shared.string("Continue"), action: navigation.advance),
            tint: DS.Colors.brandPrimary,
            size: CommandReopenOnboardingFlow.windowSize,
            stepIndex: 2,
            stepCount: CommandReopenOnboardingFlow.stepCount,
            background: .plain,
            contentAlignment: .centered
        ) {
            // The single takeaway of this step: the product's wedge. A quiet
            // material panel (not a stark white card) keeps it native. The
            // confetti cannon fires from an invisible anchor — celebration
            // without a celebratory icon competing with the content.
            VStack(spacing: DS.Spacing.sm) {
                Color.clear
                    .frame(width: 1, height: 1)
                    .confettiCannon(
                        trigger: $confettiTrigger,
                        num: 30,
                        confettis: [.shape(.circle), .shape(.roundedCross)],
                        colors: [DS.Colors.brandPrimary, .orange, .purple, .pink],
                        confettiSize: 8,
                        rainHeight: 420,
                        radius: 260
                    )

                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(DS.Colors.brandPrimary)
                    .padding(.bottom, DS.Spacing.xs)

                Text(appLanguage.string("Zero permissions"))
                    .font(.title2.bold())

                Text(appLanguage.string("Core restore needs no Accessibility or Screen Recording."))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                // The story explains this card: why and how it needs no permissions.
                Button(appLanguage.string(localized: "Read the Story",
                    comment: "Link that opens the developer's write-up of why Command Reopen exists and how it works without permissions, on kkuk.dev, in the browser.")) {
                    DevelopmentStory.open(from: .onboardingSuccess)
                }
                .buttonStyle(.link)
                .padding(.top, DS.Spacing.xs)
            }
            .padding(.vertical, DS.Spacing.xxl)
            .padding(.horizontal, DS.Spacing.xxl)
            .frame(maxWidth: .infinity)
            .background(
                .thinMaterial,
                in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .strokeBorder(DS.Colors.cardBorder, lineWidth: 1)
            )
            .padding(.top, DS.Spacing.lg)
            .scaleEffect(showsWedge ? 1 : 0.94)
            .opacity(showsWedge ? 1 : 0)
        }
        .onAppear {
            // Nothing to celebrate after a skip: the card appears, nothing else.
            guard !model.demoWasSkipped else {
                showsWedge = true
                return
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            // Reduce Motion turns the celebration off, not the payoff: the
            // wedge appears at once with no spring, and the confetti — pure
            // decoration — is skipped entirely.
            guard !reduceMotion else {
                showsWedge = true
                return
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.15)) {
                showsWedge = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                confettiTrigger += 1
            }
        }
    }
}

/// The setup step, and the only one that changes anything about the machine.
///
/// It answers "what happens now": the app keeps running across restarts, and
/// — for the free build — what it costs and how it gets funded. In the App
/// Store build the paywall step follows; otherwise this is the last moment the
/// user is looking at a window, and after it the app lives in the menu bar.
private struct FinishStepView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
#if APPSTORE
    @ObservedObject private var accessModel = CommandAccessModel.shared
#endif
    @StateObject private var launchAtLoginManager = LaunchAtLoginManager()
    let navigation: KikiOnboardingNavigation

    var body: some View {
        scaffold
    }

    private var leadsToPaywall: Bool {
#if APPSTORE
        OnboardingPaywallPolicy.shouldPresentPaywall(ownsPro: accessModel.status.isPro)
#else
        false
#endif
    }

    private func getStarted() {
        if leadsToPaywall {
            navigation.advance()
        } else {
            navigation.finish()
        }
    }

    private var scaffold: some View {
        KikiOnboardingScaffold(
            appName: "Command Reopen",
            title: AppLanguage.shared.string("You’re all set"),
            bodyText: bodyText,
            appIcon: NSApp.applicationIconImage,
            primaryAction: KikiOnboardingAction(
                title: leadsToPaywall ? AppLanguage.shared.string("Continue") : AppLanguage.shared.string("Get Started"),
                action: getStarted
            ),
            tint: DS.Colors.brandPrimary,
            size: CommandReopenOnboardingFlow.windowSize,
            stepIndex: 3,
            stepCount: CommandReopenOnboardingFlow.stepCount,
            background: .plain,
            contentAlignment: .centered
        ) {
            VStack(spacing: DS.Spacing.lg) {
                Label(appLanguage.string("Find Command Reopen in the menu bar at the top of your screen. Click the ⌘ icon to open Settings."), systemImage: "menubar.rectangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                launchAtLoginCard
#if !APPSTORE
                communityBuildNote
#endif
            }
            .padding(.top, DS.Spacing.lg)
        }
    }

    /// Setup only. The trial and the price have their own step after this one.
    private var bodyText: String? {
        appLanguage.string(localized: "Command Reopen is running. Turn on Launch at Login to keep it ready after every restart.",
            comment: "Subtitle of the setup step at the end of onboarding.")
    }

    private var launchAtLoginCard: some View {
        Toggle(isOn: launchAtLoginManager.binding) {
            VStack(alignment: .leading, spacing: 2) {
                Text(appLanguage.string("Launch at Login"))
                    .font(.callout.weight(.medium))
                Text(appLanguage.string(localized: "Command Reopen only restores windows while it is running.",
                    comment: "Explains, under the Launch at Login switch on the final onboarding step, why the user may want to turn it on."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .tint(DS.Colors.brandPrimary)
        // Opt-in only: the toggle reflects the system state and is never
        // turned on for the user. Reported like the same switch in Settings.
        .onChange(of: launchAtLoginManager.isEnabled) { isEnabled in
            CommandReopenAnalytics.track(CommandReopenEvent.settingChanged(.launchAtLogin, enabled: isEnabled))
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(
            .thinMaterial,
            in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(DS.Colors.cardBorder, lineWidth: 1)
        )
    }

#if !APPSTORE
    /// What the user installed, said once, at the only moment they are certain
    /// to read it: the same single ask as About (D-005), and the one-line
    /// analytics notice this build owes them because it sends usage stats.
    private var communityBuildNote: some View {
        VStack(spacing: DS.Spacing.xs) {
            Text(appLanguage.string(localized: "Support Command Reopen",
                comment: "Title of the support card in the free GitHub build's About pane, and heading of its note on the final onboarding step."))
                .font(.callout.weight(.medium))

            Text(appLanguage.string(localized: "This free build has every feature and always will. Buying the App Store version pays for the work and adds automatic updates. Advanced Window Restore is only in this build.",
                comment: "Body of the free GitHub build's support card and onboarding note. The paid App Store version unlocks nothing extra and lacks the opt-in Advanced Window Restore."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(appLanguage.string("Get on Mac App Store")) {
                if let url = URL(string: AppStoreLinks.productURL) {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(DS.Colors.brandPrimary)
            .padding(.top, DS.Spacing.xxs)

            Text(appLanguage.string(localized: "Command Reopen sends anonymous usage stats, never app names or window titles.",
                comment: "Analytics notice in the free GitHub build (About footer and final onboarding step). It never sends the names of other apps or window titles."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DS.Spacing.xs)
        }
        .frame(maxWidth: .infinity)
    }
#endif
}

#if APPSTORE
/// The last step: the price, stated before the app has been used, and the
/// trial that starts here. Starting the trial is the way forward; buying is
/// one tap away. Every way out — trial, purchase, close — finishes onboarding,
/// and leaving without a choice starts the trial anyway (D-013).
private struct PaywallStepView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    @ObservedObject private var accessModel = CommandAccessModel.shared
    let navigation: KikiOnboardingNavigation

    var body: some View {
        VStack(spacing: DS.Spacing.lg) {
            PaywallSheetView(
                accessModel: accessModel,
                context: .onboarding,
                source: .onboarding,
                onFinish: navigation.finish
            )
            .environment(\.locale, appLanguage.locale)
            // A sheet window rounds the card; embedded in the step, nothing does.
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.modal, style: .continuous))

            KikiOnboardingProgressDots(
                count: CommandReopenOnboardingFlow.stepCount,
                currentIndex: CommandReopenOnboardingFlow.stepCount - 1,
                tint: DS.Colors.brandPrimary
            )
        }
        .frame(
            width: CommandReopenOnboardingFlow.windowSize.width,
            height: CommandReopenOnboardingFlow.windowSize.height
        )
    }
}
#endif

// MARK: - Product Content

private struct OnboardingFlowDiagram: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    @State private var showRestored = false

    var body: some View {
        HStack(spacing: 0) {
            flowStep(
                icon: "minus.circle",
                label: appLanguage.string("Minimized"),
                sublabel: appLanguage.string("stays in Dock"),
                tint: .orange
            )

            flowArrow

            flowStep(
                icon: "command",
                label: appLanguage.string("Cmd+Tab"),
                sublabel: appLanguage.string("switch back"),
                tint: DS.Colors.brandPrimary
            )

            flowArrow

            flowStep(
                icon: "macwindow",
                label: appLanguage.string("Restored"),
                sublabel: appLanguage.string("automatically"),
                tint: .green
            )
            .opacity(showRestored ? 1 : 0.4)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.5), value: showRestored)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                showRestored = true
            }
        }
    }

    private func flowStep(icon: String, label: String, sublabel: String, tint: Color) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(tint.opacity(0.1))
                )

            VStack(spacing: 2) {
                Text(label)
                    .font(.callout.weight(.medium))
                Text(sublabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var flowArrow: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.quaternary)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Window Session

#if DEBUG
/// One-shot hand-off used only by the Debug Settings replay. It makes the
/// replay start under the same fresh-process condition as real onboarding.
enum OnboardingLaunchRequest {
    static func markPending(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: AppDefaults.RawKey.pendingOnboardingRelaunch)
        defaults.synchronize()
    }

    static func consume(in defaults: UserDefaults = .standard) -> Bool {
        guard defaults.bool(forKey: AppDefaults.RawKey.pendingOnboardingRelaunch) else {
            return false
        }

        defaults.removeObject(forKey: AppDefaults.RawKey.pendingOnboardingRelaunch)
        defaults.synchronize()
        return true
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: AppDefaults.RawKey.pendingOnboardingRelaunch)
        defaults.synchronize()
    }
}

/// The process the Debug replay launches runs as a new install without
/// touching the real one. Its access state lives in a scratch defaults suite,
/// emptied at launch, so no trial has started and the trial length is the
/// new-install one. Pro access begins forced to Not Pro, because a new user
/// owns nothing even when the sandbox account does; it moves to Trial once the
/// trial starts. Real defaults
/// keep the developer's own trial, purchase, and override; the next normal
/// launch is back on them.
enum DebugNewInstallSession {
    static let launchArgument = "-CmdReopenDebugNewInstall"
    private static let suiteName = "CmdReopen.DebugNewInstall"

    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    static func makeDefaults() -> UserDefaults {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        return UserDefaults(suiteName: suiteName) ?? .standard
    }
}
#endif

/// Tracks the product-owned half of the minimize tutorial. AppKit can restore a
/// miniaturized window before `NSApplication.didBecomeActiveNotification`, so
/// the activation handler must not infer this state from `NSWindow` alone.
struct OnboardingMinimizeReturnSession {
    private(set) var isAwaitingApplicationReturn = false

    mutating func recordWindowDidMiniaturize() {
        isAwaitingApplicationReturn = true
    }

    mutating func consumeApplicationReturn() -> Bool {
        guard isAwaitingApplicationReturn else {
            return false
        }
        isAwaitingApplicationReturn = false
        return true
    }

    /// The return timeout fired. Returns `true` when the user has not yet come
    /// back (so the caller should recover the window and offer a retry) and
    /// clears the awaiting flag — the recovery re-activates our own app, and a
    /// self-activation must not be mistaken for a completed tutorial.
    mutating func recordReturnTimeout() -> Bool {
        guard isAwaitingApplicationReturn else {
            return false
        }
        isAwaitingApplicationReturn = false
        return true
    }

    mutating func reset() {
        isAwaitingApplicationReturn = false
    }
}

/// View-facing state for the minimize tutorial. The window controller owns the
/// timeout logic and surfaces the retry hint here when the user does not return
/// with a single Cmd+Tab press.
@MainActor
final class OnboardingTryMinimizeModel: ObservableObject {
    @Published private(set) var showsRetryHint = false
    /// Set by the first timeout and kept for the rest of the session: once
    /// someone has not come back, the way out stays visible on every retry.
    @Published private(set) var showsStuckOptions = false
    /// Prevents queuing overlapping minimize attempts while one is in flight.
    @Published private(set) var isAttemptingMinimize = false
    /// The user left the tutorial with Skip; the success step then neither
    /// claims it worked nor celebrates.
    @Published private(set) var demoWasSkipped = false

    func showRetryHint() {
        showsRetryHint = true
    }

    func clearRetryHint() {
        showsRetryHint = false
    }

    func showStuckOptions() {
        showsStuckOptions = true
    }

    func setAttemptingMinimize(_ attempting: Bool) {
        isAttemptingMinimize = attempting
    }

    func markDemoSkipped() {
        showsRetryHint = false
        showsStuckOptions = false
        isAttemptingMinimize = false
        demoWasSkipped = true
    }

    func reset() {
        showsRetryHint = false
        showsStuckOptions = false
        isAttemptingMinimize = false
        demoWasSkipped = false
    }
}

/// Owns the product side of onboarding: activation-policy switching for the
/// ⌘⇥ tutorial, the minimize-and-return session, and post-finish routing.
/// Window creation, step navigation, progress, and completion storage belong
/// to `KikiOnboardingCoordinator`.
@MainActor
final class OnboardingWindowController {
    static let shared = OnboardingWindowController()

    private var coordinator: KikiOnboardingCoordinator?
    private var appToReturnToAfterMinimize: NSRunningApplication?
    private var observers: [NSObjectProtocol] = []
    private var minimizeReturnSession = OnboardingMinimizeReturnSession()
    private let tryMinimizeModel = OnboardingTryMinimizeModel()
    private var activationConfirmationTask: Task<Void, Never>?
    private var minimizeWatchdogWorkItem: DispatchWorkItem?
    private var returnTimeoutWorkItem: DispatchWorkItem?
    private var currentAttemptID: UUID?
    private var isRecoveringFromTimeout = false
    private let minimizeWatchdogTimeout: TimeInterval = 2.0
    private let returnTimeout: TimeInterval = 10
    private var shouldRestoreActivationPolicyOnClose = false
    private var analyticsSession: KikiAnalyticsSessionID?
    private var analyticsStartedAt = Date()
    private var analyticsStepCancellable: AnyCancellable?
    private var analyticsLastStep: CommandReopenEvent.OnboardingStep = .welcome
    /// The coordinator publishes the first step twice (subscription, then
    /// `start()`); each step counts once per session.
    private var analyticsSentSteps: Set<CommandReopenEvent.OnboardingStep> = []
    private var analyticsDemoSucceeded = false
    private var hasReportedCompletion = false
    /// Tutorial timeouts in this session, and how the latest foreground
    /// hand-off went; both explain a timeout in `onboarding demo timed out`.
    private var demoTimeouts = 0
    private var demoHandoff: CommandReopenEvent.DemoHandoff = .pending
    private var demoLastPhase: CommandReopenEvent.DemoPhase = .idle

#if DEBUG
    private var isRelaunchingForOnboarding = false
#endif

    var isVisible: Bool {
        coordinator?.isVisible == true
    }

    func showIfNeeded(accessController: AppAccessController) {
        guard accessController.shouldShowOnboarding else { return }
        present()
    }

#if DEBUG
    /// Replays onboarding from the Debug-only Settings row under the same
    /// fresh-process launch condition as the real first-launch flow.
    func replayFromDebugSettings() {
        relaunchForOnboarding()
    }

    func showAfterDebugRelaunch() {
        present()
    }
#endif

    private func present() {
        if let existingCoordinator = coordinator, existingCoordinator.isVisible {
            NSApplication.shared.activate(ignoringOtherApps: true)
            existingCoordinator.window?.makeKeyAndOrderFront(nil)
            return
        }
        coordinator = nil

        ActivationMonitor.shared.setOnboardingSessionActive(true)
        prepareRegularOnboardingSession()

        let coordinator = CommandReopenOnboardingFlow.makeCoordinator(
            tryMinimizeModel: tryMinimizeModel,
            onMinimize: { [weak self] in
                self?.miniaturizeTutorialWindow()
            },
            onSkipDemo: { [weak self] in
                self?.skipDemo()
            },
            onFinished: { [weak self] in
                self?.handleFinished()
            }
        )
        self.coordinator = coordinator
        beginAnalytics(for: coordinator)
        coordinator.start()
        installObservers()
    }

    private static let analyticsSteps: [CommandReopenEvent.OnboardingStep] = [.welcome, .tryMinimize, .success, .finish, .paywall]

    private func beginAnalytics(for coordinator: KikiOnboardingCoordinator) {
        let analytics = CommandReopenAnalytics.shared
        let session = analytics.newSession()
        analyticsSession = session
        analyticsStartedAt = Date()
        hasReportedCompletion = false
        analyticsSentSteps = []
        analyticsDemoSucceeded = false
        demoTimeouts = 0
        demoHandoff = .pending
        demoLastPhase = .idle
        currentAttemptID = nil
        isRecoveringFromTimeout = false
        tryMinimizeModel.reset()
        analytics.track(KikiStandardEvent.onboardingStarted(session: session))
        analyticsStepCancellable = coordinator.$currentStepIndex.sink { [weak self] index in
            guard let self, Self.analyticsSteps.indices.contains(index) else { return }
            let step = Self.analyticsSteps[index]
            self.analyticsLastStep = step
            guard self.analyticsSentSteps.insert(step).inserted else { return }
            CommandReopenAnalytics.track(CommandReopenEvent.onboardingStepViewed(session: session, step: step))
        }
    }

    private func reportCompletion(_ outcome: CommandReopenEvent.OnboardingOutcome) {
        guard !hasReportedCompletion, let analyticsSession else { return }
        hasReportedCompletion = true
        analyticsStepCancellable = nil
        CommandReopenAnalytics.track(CommandReopenEvent.onboardingCompleted(
            session: analyticsSession,
            outcome: outcome,
            lastStep: analyticsLastStep,
            launchAtLogin: LaunchAtLoginManager.currentlyEnabled,
            durationMs: Int(max(0, Date().timeIntervalSince(analyticsStartedAt)) * 1000),
            demoSucceeded: analyticsDemoSucceeded
        ))
    }

    func close() {
        coordinator?.close()
    }

    /// Onboarding's paywall step starts the trial. Leaving onboarding any other
    /// way — closing the window early, or closing the paywall — starts it too,
    /// so Cmd+Tab never silently does nothing after the user has seen it work.
    private func startTrialIfLeftWithoutChoice(trigger: TrialStartRelay.Trigger) {
#if APPSTORE
        let accessModel = CommandAccessModel.shared
        if accessModel.status.canStartTrial {
            TrialStartRelay.setIfUnset(trigger)
        }
        Task { @MainActor in
            await accessModel.startTrialIfNeeded()
        }
#endif
    }

    private var isWaitingForCommandTabReturn: Bool {
        coordinator?.currentStep?.id == CommandReopenOnboardingFlow.tryMinimizeStepID
    }

    /// Kiki's transparent onboarding window is intentionally borderless. This
    /// tutorial is the product-specific exception: it must be miniaturizable
    /// so users can exercise Command Reopen's Cmd+Tab behavior.
    ///
    /// The activation hand-off happens after AppKit has started the native
    /// minimize animation. That leaves the return target frontmost when the
    /// user presses Cmd+Tab, without hiding the animation.
    private func miniaturizeTutorialWindow() {
        // The button or a fast click can race with leaving the step or an
        // in-flight attempt; arm exactly one attempt at a time.
        guard isWaitingForCommandTabReturn,
              !tryMinimizeModel.isAttemptingMinimize,
              let window = coordinator?.window else { return }

        cancelMinimizeWatchdog()
        cancelReturnTimeout()
        cancelActivationConfirmation()

        let attemptID = UUID()
        currentAttemptID = attemptID
        isRecoveringFromTimeout = false
        demoHandoff = .pending
        demoLastPhase = .miniaturizing
        minimizeReturnSession.reset()
        tryMinimizeModel.clearRetryHint()
        tryMinimizeModel.setAttemptingMinimize(true)

        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }

        scheduleMinimizeWatchdog(for: attemptID)
        window.styleMask = Self.styleMaskEnablingMiniaturization(window.styleMask)
        window.miniaturize(nil)
    }

    static func styleMaskEnablingMiniaturization(
        _ styleMask: NSWindow.StyleMask
    ) -> NSWindow.StyleMask {
        styleMask.union(.miniaturizable)
    }

    private func prepareRegularOnboardingSession() {
        appToReturnToAfterMinimize = Self.bestReturnTargetBeforeActivatingSelf()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.windows.forEach { $0.orderOut(nil) }
        shouldRestoreActivationPolicyOnClose = true
    }

#if DEBUG
    /// LaunchServices owns Cmd+Tab's process ordering. The Debug Settings replay
    /// launches a fresh foreground instance instead of promoting the existing
    /// accessory process, matching the real first-launch condition.
    private func relaunchForOnboarding() {
        guard !isRelaunchingForOnboarding else {
            return
        }

        isRelaunchingForOnboarding = true
        OnboardingLaunchRequest.markPending()

        let currentProcessIdentifier = ProcessInfo.processInfo.processIdentifier
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = true
        configuration.arguments = [DebugNewInstallSession.launchArgument]

        NSWorkspace.shared.openApplication(
            at: Bundle.main.bundleURL,
            configuration: configuration
        ) { [weak self] application, error in
            Task { @MainActor [weak self] in
                guard let self else { return }

                guard error == nil,
                      let application,
                      application.processIdentifier != currentProcessIdentifier else {
                    OnboardingLaunchRequest.clear()
                    self.isRelaunchingForOnboarding = false
                    AppLogger.lifecycle.error(
                        "Unable to launch a fresh foreground instance for onboarding: \(error?.localizedDescription ?? "no new process")."
                    )
                    return
                }

                AppLogger.lifecycle.notice(
                    "Fresh onboarding instance launched. Terminating previous menu-bar process."
                )
                NSApp.terminate(nil)
            }
        }
    }
#endif

    private func installObservers() {
        removeObservers()

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleApplicationDidBecomeActive()
            }
        })

        if let window = coordinator?.window {
            observers.append(NotificationCenter.default.addObserver(
                forName: NSWindow.didMiniaturizeNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleWindowDidMiniaturize()
                }
            })

            observers.append(NotificationCenter.default.addObserver(
                forName: NSWindow.didDeminiaturizeNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleWindowDidDeminiaturize()
                }
            })

            observers.append(NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleWindowWillClose()
                }
            })
        }
    }

    private func removeObservers() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
    }

    private func handleApplicationDidBecomeActive() {
        completeTutorialReturnIfAwaiting(source: "app activation")
    }

    private func handleWindowDidDeminiaturize() {
        guard !isRecoveringFromTimeout else { return }
        completeTutorialReturnIfAwaiting(source: "window deminiaturize")
    }

    private func completeTutorialReturnIfAwaiting(source: String) {
        guard let coordinator,
              let window = coordinator.window,
              isWaitingForCommandTabReturn,
              minimizeReturnSession.consumeApplicationReturn() else {
            return
        }

        currentAttemptID = nil
        cancelMinimizeWatchdog()
        cancelReturnTimeout()
        cancelActivationConfirmation()
        tryMinimizeModel.setAttemptingMinimize(false)
        tryMinimizeModel.clearRetryHint()
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        analyticsDemoSucceeded = true
        CommandReopenAnalytics.track(CommandReopenEvent.onboardingDemoSucceeded(
            durationMs: Int(Date().timeIntervalSince(analyticsStartedAt) * 1000)
        ))
        coordinator.advance()
        AppLogger.lifecycle.notice("Onboarding minimize tutorial completed after \(source).")
    }

    private func handleWindowDidMiniaturize() {
        guard isWaitingForCommandTabReturn,
              let attemptID = currentAttemptID,
              demoLastPhase == .miniaturizing else {
            return
        }

        cancelMinimizeWatchdog()
        tryMinimizeModel.clearRetryHint()
        minimizeReturnSession.recordWindowDidMiniaturize()
        demoHandoff = .pending
        demoLastPhase = .handingOff
        handOffToReturnTargetAfterMiniaturizing(attemptID: attemptID)
        AppLogger.lifecycle.debug("Onboarding minimize tutorial minimized; handing off foreground activation.")
    }

    /// Miniaturize while Command Reopen is still active so AppKit can show the
    /// native Dock animation. Once it finishes, hand focus to the previously
    /// active app; that makes Command Reopen the next Cmd+Tab destination.
    private func handOffToReturnTargetAfterMiniaturizing(attemptID: UUID) {
        guard currentAttemptID == attemptID,
              isWaitingForCommandTabReturn,
              minimizeReturnSession.isAwaitingApplicationReturn else {
            return
        }

        // If the user already switched to another eligible app during the
        // minimize animation, respect their foreground choice instead of
        // overriding it with the earlier target.
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           Self.isEligibleReturnTarget(frontmost) {
            demoHandoff = .confirmed
            demoLastPhase = .awaitingReturn
            scheduleReturnTimeout(for: attemptID)
            return
        }

        guard let target = returnTargetOrFinder() else {
            demoHandoff = .noTarget
            AppLogger.lifecycle.error("Onboarding activation hand-off has no eligible return target.")
            recoverTutorialWindow(for: attemptID, logReason: "no eligible return target")
            return
        }

        confirmActivation(of: target) { [weak self] didActivate in
            guard let self, self.currentAttemptID == attemptID else { return }
            self.demoHandoff = didActivate ? .confirmed : .failed
            guard didActivate else {
                AppLogger.lifecycle.error("Onboarding return-target activation was not confirmed.")
                self.recoverTutorialWindow(for: attemptID, logReason: "return-target activation failed")
                return
            }
            self.demoLastPhase = .awaitingReturn
            self.scheduleReturnTimeout(for: attemptID)
        }
    }

    /// If the user does not return (or minimize/handoff fails), recover the
    /// window so the tutorial is never a dead end: bring it back to the front,
    /// stay on the same step, and surface retry + skip options.
    private func handleReturnTimeout(for attemptID: UUID) {
        guard currentAttemptID == attemptID else { return }
        recoverTutorialWindow(for: attemptID, logReason: "return timed out")
    }

    private func handleMinimizeWatchdogTimeout(for attemptID: UUID) {
        guard currentAttemptID == attemptID,
              demoLastPhase == .miniaturizing,
              isWaitingForCommandTabReturn else { return }
        minimizeWatchdogWorkItem = nil
        currentAttemptID = nil
        minimizeReturnSession.reset()
        tryMinimizeModel.setAttemptingMinimize(false)
        tryMinimizeModel.showRetryHint()
        tryMinimizeModel.showStuckOptions()
        demoTimeouts += 1
        CommandReopenAnalytics.track(CommandReopenEvent.onboardingDemoTimedOut(
            attempt: demoTimeouts,
            handoff: demoHandoff,
            activationPolicy: Self.currentActivationPolicyLabel,
            phase: demoLastPhase
        ))
        AppLogger.lifecycle.notice("Onboarding minimize request did not produce a miniaturize notification; reset attempt for retry.")
    }

    private func recoverTutorialWindow(for attemptID: UUID, logReason: String) {
        guard currentAttemptID == attemptID,
              isWaitingForCommandTabReturn,
              minimizeReturnSession.recordReturnTimeout() else {
            return
        }
        currentAttemptID = nil
        cancelMinimizeWatchdog()
        cancelReturnTimeout()
        cancelActivationConfirmation()

        guard let window = coordinator?.window else {
            tryMinimizeModel.setAttemptingMinimize(false)
            return
        }
        isRecoveringFromTimeout = true
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        isRecoveringFromTimeout = false
        tryMinimizeModel.setAttemptingMinimize(false)
        tryMinimizeModel.showRetryHint()
        tryMinimizeModel.showStuckOptions()
        demoTimeouts += 1
        CommandReopenAnalytics.track(CommandReopenEvent.onboardingDemoTimedOut(
            attempt: demoTimeouts,
            handoff: demoHandoff,
            activationPolicy: Self.currentActivationPolicyLabel,
            phase: demoLastPhase
        ))
        AppLogger.lifecycle.notice("Onboarding minimize tutorial recovered (\(logReason)).")
    }

    /// Leaves the tutorial for the success step in its skipped form, which
    /// makes no claim that it worked. The real feature is untouched, so the
    /// first Cmd+Tab after onboarding still restores windows.
    private func skipDemo() {
        guard let coordinator, isWaitingForCommandTabReturn else { return }
        currentAttemptID = nil
        cancelMinimizeWatchdog()
        cancelReturnTimeout()
        cancelActivationConfirmation()
        minimizeReturnSession.reset()
        tryMinimizeModel.markDemoSkipped()
        isRecoveringFromTimeout = true
        if let window = coordinator.window, window.isMiniaturized {
            window.deminiaturize(nil)
        }
        isRecoveringFromTimeout = false
        CommandReopenAnalytics.track(CommandReopenEvent.onboardingDemoSkipped(timeouts: demoTimeouts))
        coordinator.advance()
        AppLogger.lifecycle.notice("Onboarding minimize tutorial skipped after \(self.demoTimeouts) timeouts.")
    }

    private func scheduleMinimizeWatchdog(for attemptID: UUID) {
        minimizeWatchdogWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleMinimizeWatchdogTimeout(for: attemptID)
            }
        }
        minimizeWatchdogWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + minimizeWatchdogTimeout, execute: workItem)
    }

    private func cancelMinimizeWatchdog() {
        minimizeWatchdogWorkItem?.cancel()
        minimizeWatchdogWorkItem = nil
    }

    private func scheduleReturnTimeout(for attemptID: UUID) {
        returnTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleReturnTimeout(for: attemptID)
            }
        }
        returnTimeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + returnTimeout, execute: workItem)
    }

    private func cancelReturnTimeout() {
        returnTimeoutWorkItem?.cancel()
        returnTimeoutWorkItem = nil
    }

    private static var currentActivationPolicyLabel: CommandReopenEvent.DemoActivationPolicyLabel {
        switch NSApp.activationPolicy() {
        case .regular: .regular
        case .accessory: .accessory
        case .prohibited: .prohibited
        @unknown default: .unknown
        }
    }

    private func handleWindowWillClose() {
        reportCompletion(.closed)
        // Persist onboarding seen on manual close without firing `onFinished`
        // (which opens Settings). Leaving `hasSeenOnboarding` false re-opens
        // Welcome on every future launch and permanently blocks the expired
        // paywall (`!isFirstLaunch`).
#if DEBUG
        if DebugNewInstallSession.isActive {
#if APPSTORE
            CommandAccessModel.shared.finishOnboardingWithoutTrial()
#endif
        } else {
            UserDefaults.standard.set(true, forKey: AppDefaults.RawKey.hasSeenOnboarding)
        }
#else
        UserDefaults.standard.set(true, forKey: AppDefaults.RawKey.hasSeenOnboarding)
#endif
        startTrialIfLeftWithoutChoice(trigger: .onboardingWindowClosed)
        removeObservers()
        currentAttemptID = nil
        cancelMinimizeWatchdog()
        cancelActivationConfirmation()
        cancelReturnTimeout()
        isRecoveringFromTimeout = false
        tryMinimizeModel.reset()
        appToReturnToAfterMinimize = nil
        minimizeReturnSession.reset()
        ActivationMonitor.shared.setOnboardingSessionActive(false)
        restoreActivationPolicyIfNeeded()
    }

    private func handleFinished() {
        reportCompletion(.finished)
        startTrialIfLeftWithoutChoice(trigger: .onboardingFinished)
#if DEBUG && APPSTORE
        // Kiki records completion in the real defaults; the simulated
        // install's access state needs it too, or it would still be a first launch.
        if DebugNewInstallSession.isActive {
            CommandAccessModel.shared.finishOnboardingWithoutTrial()
        }
#endif
        ActivationMonitor.shared.setOnboardingSessionActive(false)
        restoreActivationPolicyIfNeeded()
        coordinator = nil
        currentAttemptID = nil
        cancelMinimizeWatchdog()
        cancelActivationConfirmation()
        cancelReturnTimeout()
        isRecoveringFromTimeout = false
        tryMinimizeModel.reset()
        minimizeReturnSession.reset()

        NSApp.windows.forEach { window in
            if window.title != "Settings" {
                window.orderOut(nil)
            }
        }

        // General, not About. Someone who has just been shown how the app
        // works lands on the pane that continues that — the settings it just
        // turned on, and the shortcuts sheet that places what they learned
        // inside the rest of the system. About is credits, status and price,
        // which is a strange thing to hand someone thirty seconds in.
        // The paywall, when due, was already shown as a sheet on the last step.
        DispatchQueue.main.async {
            SettingsWindowController.shared.show(
                initialTab: .general
            )
        }
    }

    private func restoreActivationPolicyIfNeeded() {
        guard shouldRestoreActivationPolicyOnClose else {
            return
        }
        // The steady state of this menu bar app is always .accessory — on
        // first launch the app deliberately starts as .regular for the
        // Cmd+Tab tutorial, so "restore" must not return to that.
        NSApp.setActivationPolicy(.accessory)
        shouldRestoreActivationPolicyOnClose = false
    }

    /// Requests activation and waits for `NSWorkspace` to confirm the target is
    /// truly frontmost. Activation is cooperative on current macOS releases, so
    /// a request alone is not a safe ordering boundary for Cmd+Tab.
    private func confirmActivation(
        of target: NSRunningApplication,
        completion: @escaping @MainActor (Bool) -> Void
    ) {
        cancelActivationConfirmation()

        activationConfirmationTask = Task { @MainActor [weak self] in
            guard let self else { return }

            let maximumChecks = 30
            for check in 0..<maximumChecks {
                guard !Task.isCancelled else { return }

                if check.isMultiple(of: 5) {
                    Self.requestActivation(of: target)
                }

                if let frontmost = NSWorkspace.shared.frontmostApplication,
                   frontmost.processIdentifier == target.processIdentifier
                    || Self.isEligibleReturnTarget(frontmost) {
                    self.activationConfirmationTask = nil
                    completion(true)
                    return
                }

                try? await Task.sleep(nanoseconds: 100_000_000)
            }

            guard !Task.isCancelled else { return }
            self.activationConfirmationTask = nil
            completion(false)
        }
    }

    private func cancelActivationConfirmation() {
        activationConfirmationTask?.cancel()
        activationConfirmationTask = nil
    }

    private static func requestActivation(of target: NSRunningApplication) {
        let current = NSRunningApplication.current

        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: target)
            if target.activate(from: current, options: []) {
                return
            }
        }

        _ = target.activate(options: [.activateIgnoringOtherApps])
    }

    private func returnTargetOrFinder() -> NSRunningApplication? {
        if let appToReturnToAfterMinimize,
           Self.isEligibleReturnTarget(appToReturnToAfterMinimize) {
            return appToReturnToAfterMinimize
        }

        return NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.finder"
        ).first
    }

    private static func bestReturnTargetBeforeActivatingSelf() -> NSRunningApplication? {
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           isEligibleReturnTarget(frontmost) {
            return frontmost
        }

        return NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.finder"
        ).first
    }

    private static func isEligibleReturnTarget(_ app: NSRunningApplication) -> Bool {
        guard !app.isTerminated,
              app.activationPolicy == .regular,
              let bundleID = app.bundleIdentifier,
              bundleID != Bundle.main.bundleIdentifier else {
            return false
        }

        return !ActivationMonitor.isIgnoredBundleID(bundleID)
            && !HelperProcessFilter.isHelperLike(
                bundleID: bundleID,
                bundleURL: app.bundleURL,
                localizedName: app.localizedName,
                activationPolicy: app.activationPolicy
            )
    }
}
