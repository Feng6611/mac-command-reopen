# Known Platform Traps & Manual QA Boundaries

Fixed historical bugs are in git history and unit tests. Only active macOS platform trade-offs and
manual-only release verification boundaries live here.

- **I-001 (Onboarding demo animation vs. Cmd+Tab race)**: `OnboardingView` miniaturizes the demo window
  *before* the 150 ms focus hand-off so macOS plays the native Dock animation. This widens the fast
  Cmd+Tab race window slightly; if demo flakiness regresses, flip the order back.
- **I-003 (Direct Accessibility / Dock cycling — manual QA required)**: Automated tests cover state
  decisions (`AccessibilityWindowRestorerTests`), not live Dock/CGEvent timing. Before shipping a Direct
  build, manually verify Dock click cycling with Quartz top-left `cgEvent.location`, 150 ms settle,
  mouse-down intent snapshot, and no `activate` on minimize.
- **I-004 (Real Login Item `lgit` launch — manual QA required)**: `launchctl` and ad-hoc harnesses do
  not reproduce `keyAELaunchedAsLogInItem` (`lgit`). Before release, manually test sign-out/sign-in with
  Launch at Login enabled and menu bar icon hidden to verify silent launch.
- **I-008 (App Review 2.4.5)**: Launch at Login is opt-in. The first launch of the patched Mac App Store
  build removes any old main-app registration because 1.5.0 could create it during onboarding and
  did not record consent. Users who previously enabled it can turn it on again. Verify a clean
  install through onboarding, an upgrade with an existing login item, and sign-out/sign-in before
  and after turning the switch on in Settings.
