# Analytics

Event names, properties, frequencies, and observation timings are defined in
`CmdReopen/Analytics/CommandReopenAnalytics.swift` and `CmdReopen/Platform/WindowReopenExecutor.swift`
(tested in `CommandReopenAnalyticsTests` and `WindowReopenExecutorTests`).

## Analytical definitions & caveats

- **Activation**: first `reopen result` with `result == success`.
- **Cohort denominators**: only include installs whose full observation window has elapsed.
- **Opportunity vs. success**: `reopen opportunity` is an eligibility signal, not an active success day.
- **`no_window_observed` is not always a failure**: macOS `CGWindowListCopyWindowInfo` cannot see
  windows on other Spaces, so `no_window_observed` includes cross-Space switches.
- **Revenue source of truth**: RevenueCat server events, not client-side `purchase result`.

## Privacy redlines (never collect)

Never add properties containing app names, bundle IDs, window titles, URLs, file paths, exclusion list
contents, or raw error messages. Use coarse buckets or closed enums (`KikiAnalyticsValue`).
(`CommandReopenAnalyticsTests.allEventKeysAvoidPersonalData` enforces key hygiene;
`scripts/check_agent_rules.sh` enforces that PostHog is imported only in `CommandReopenAnalytics.swift`.)

## External configuration & ASC Privacy Labels

- PostHog project: `mac-app` (`528691`), `anonymize_ips = true`.
- RevenueCat project: `4a77b4bf`.
- Published App Store Connect Privacy Labels: Data Not Linked to You — Usage Data (Product Interaction)
  and Diagnostics (Other Diagnostic Data), used solely for Analytics.
