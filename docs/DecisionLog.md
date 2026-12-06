# Product & Architecture Decisions (Active "Why" Index)

Only irreducible rationale that cannot be inferred from code or tests lives here. Superseded ADRs and
historical test-run logs are in git history.

- **D-001 (Onboarding from Settings launches fresh process)**: AppKit has no API to reorder Cmd+Tab MRU
  when promoting `.accessory -> .regular`; launching a fresh foreground process via LaunchServices makes
  the Cmd+Tab tutorial work reliably. Keep this app-specific rather than moving it into `KikiActivation`.
- **D-003 / D-010 (Win-back & expiry paywall)**: macOS has no in-app promo-code redemption sheet, so
  win-back uses an unlisted discounted lifetime SKU (`visiblePaywallPlanIDs` excludes it). The 48-hour
  clock starts **only** when the user declines/closes the paywall after expiry—never on expiry itself or
  paywall view. Never promote win-back in the menu bar. Trial expiry actively opens the paywall once per
  session (do not silently downgrade to passive banners).
- **D-005 (Single support ask)**: One primary support/purchase ask per app; no cross-promotion of other
  apps in the menu bar.
- **D-006 (Direct-only Advanced Window Restore)**: AX / Dock-cycling features are strictly `#if DIRECT`
  (never compiled into MAS). Snapshot window intent on mouse-down (never re-plan after Dock mutation),
  use Quartz top-left `cgEvent.location` coordinates, and never call `NSRunningApplication.activate` on
  the minimize branch.
- **D-007 (System-only review prompt, superseded 1.5.7)**: Custom automatic review prompt removed (5.6.1
  risk with negative empirical ROI). Use StoreKit's native prompt only (`KikiReviewRequestPolicy` +
  `KikiSystemReviewRequest`), gated on ≥10 reopens, ≥2 active days, progressive 2d → 7d cooldown,
  max 3/year, never on launch or expired access (D-011); purchase completion bypasses cooldown while
  respecting the annual cap. Persistent manual "Rate on App Store" remains in the menu bar.
- **D-009 (Silent login-item launch)**: Read `keyAELaunchedAsLogInItem` (`lgit`) before the first
  run-loop turn so login-item launches stay silent when the menu bar icon is hidden.
- **D-011 (Pro owners view)**: Owners see `ProAccessStatusView`, never `KikiAccessPaywallSheet` or
  purchasable plan cards.
- **D-013 (Explicit 7-day trial & grandfathering)**: Trial uses `startsOn: .explicit` (7 days for new
  installs; 2 days for 1.5.2 installs; 14 days for pre-1.5.2 installs). Closing onboarding early still
  starts the trial; no strike-through or launch-discount framing.
- **D-014 (Direct telemetry & bundle ID)**: Direct build sends anonymous PostHog telemetry (disclosed in
  `PRIVACY.md`, no consent toggle) and keeps `com.dev.kkuk.CommandReopen.direct` for 1.2.1 upgrade
  continuity.
