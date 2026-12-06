# Command Reopen — Design System

Token values and reusable components live in `CmdReopen/shared/DesignSystem.swift`.
Token caps, PostHog import boundaries, `.link` icon rules, and raw `Font.system(size:)` ratchets are
enforced by `scripts/check_agent_rules.sh`.

## Rules

1. **Native-first**: default to `Form`, `GroupBox`, `LabeledContent`, system text styles (`.headline`,
   `.body`, `.callout`, `.caption`, `.footnote`), and system controls. Justify any custom chrome.
2. **Rule of 3**: promote a value or pattern to `DesignSystem.swift` only when it appears ≥ 3 times
   with the same semantics.
3. **Zero-sum**: before adding a token or component at cap, remove an equivalent or obsolete one.

## Surface hierarchy

- **Form sections**: native `Form { Section { ... } }` with no custom background or border.
- **Stats / Pro cards**: native `GroupBox` (or `.groupBoxStyle(.dsStats)` for stats cards).
- **Metric tiles**: `MetricTile` (`controlBackgroundColor` + hairline border); empty states use
  `EmptyStateView` (`.thinMaterial`).
