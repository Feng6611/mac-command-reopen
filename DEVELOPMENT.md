# Development

Only non-obvious build, signing, and external-service facts live here. Code structure, trial/paywall
policy, and event schemas live in Swift sources and unit tests.

## Local Apple Sandbox build

Command Reopen does not use RevenueCat Test Store. Both MAS Debug and Release use the Apple public
SDK key (`appl_`) from gitignored `Config/LocalSecrets.xcconfig` (template:
`Config/LocalSecrets.example.xcconfig`). A valid Apple Development certificate is required; ad-hoc or
unsigned builds do not route StoreKit transactions to Apple Sandbox.

```sh
./script/build_and_run.sh --verify
```

## Verification & Release

- Automated mechanical checks (DesignSystem caps, PostHog import boundary, UI rules):
  `scripts/check_agent_rules.sh`
- Unit tests: `xcodebuild test -project CmdReopen.xcodeproj -scheme CmdReopen`
- Pre-tag release gate (read-only; tags have no `v` prefix):
  `scripts/pre_tag_check.sh <version>`

## External services

- PostHog project: `mac-app` (`528691`), separate from websites. Token key in
  `Config/LocalSecrets.xcconfig`: `KIKI_POSTHOG_PROJECT_TOKEN`.
- RevenueCat project: `4a77b4bf`.
