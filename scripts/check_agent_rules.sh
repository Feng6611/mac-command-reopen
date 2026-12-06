#!/bin/sh
# Mechanically enforceable guardrails for Command Reopen.
# Replaces prose rules in AGENTS.md, DEVELOPMENT.md, and docs/DESIGN.md.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail=0
pass() { printf '  [ ok ] %s\n' "$1"; }
bad()  { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }

echo "Command Reopen mechanical rules check"

# 1. PostHog import boundary: only CmdReopen/Analytics/CommandReopenAnalytics.swift may import PostHog / KikiPostHog.
posthog_hits="$(grep -rnE '^\s*import\s+(Kiki)?PostHog\b' CmdReopen \
  | grep -v '^CmdReopen/Analytics/CommandReopenAnalytics\.swift:' || true)"
if [ -n "$posthog_hits" ]; then
  bad "PostHog imported outside CommandReopenAnalytics.swift:"
  printf '%s\n' "$posthog_hits"
else
  pass "PostHog imports restricted to CommandReopenAnalytics.swift"
fi

# 2. DesignSystem token budget caps (verified against CmdReopen/shared/DesignSystem.swift).
count_tokens() {
  enum_name="$1"
  awk -v target="enum $enum_name {" '
    $0 ~ target { inside=1; depth=1; next }
    inside {
      if ($0 ~ /\{/) depth++
      if ($0 ~ /\}/) depth--
      if ($0 ~ /static let /) count++
      if (depth == 0) { print count+0; exit }
    }
  ' CmdReopen/shared/DesignSystem.swift
}

check_cap() {
  name="$1"
  cap="$2"
  actual="$(count_tokens "$name")"
  if [ "$actual" -le "$cap" ]; then
    pass "DS.$name tokens: $actual <= $cap"
  else
    bad "DS.$name tokens: $actual exceeds cap $cap (zero-sum rule: remove one before adding)"
  fi
}

check_cap Spacing 8
check_cap Window 3
check_cap Radius 3
check_cap Colors 4
check_cap Typography 5

# 3. No .buttonStyle(.link) with systemImage in CmdReopen/Features/.
link_icon_hits="$(python3 - <<'PY'
import pathlib, re
hits = []
for p in sorted(pathlib.Path("CmdReopen/Features").rglob("*.swift")):
    lines = p.read_text(encoding="utf-8").splitlines()
    for i, line in enumerate(lines):
        if ".buttonStyle(.link)" in line:
            window = "\n".join(lines[max(0, i-4):i+1])
            if "systemImage:" in window:
                hits.append(f"{p}:{i+1}: {line.strip()}")
print("\n".join(hits))
PY
)"
if [ -n "$link_icon_hits" ]; then
  bad ".buttonStyle(.link) combined with systemImage:"
  printf '%s\n' "$link_icon_hits"
else
  pass "no .buttonStyle(.link) buttons with systemImage"
fi

# 4. Raw Font.system(size:) outside DesignSystem.swift (ratchet: no new sites beyond legacy baseline).
raw_font_hits="$(grep -rnE '(Font\.system\(|\.font\(\.system\()size:' CmdReopen/Features \
  | grep -v 'ds-font-exempt:' || true)"
raw_font_count="$(printf '%s\n' "$raw_font_hits" | sed '/^$/d' | wc -l | tr -d ' ')"
RAW_FONT_BASELINE=11
if [ "$raw_font_count" -le "$RAW_FONT_BASELINE" ]; then
  pass "raw Font.system(size:) in Features/: $raw_font_count <= baseline $RAW_FONT_BASELINE"
else
  bad "raw Font.system(size:) in Features/ grew to $raw_font_count (baseline $RAW_FONT_BASELINE); use system text styles or DS.Typography"
  printf '%s\n' "$raw_font_hits"
fi

# 5. Recurring failure mode from ablation eval (7/9 replicates): nonisolated closure default calling @MainActor CommandReopenAnalytics.track.
nonisolated_track_hits="$(grep -rnE -e '->\s*Void\s*=\s*\{[^}]*CommandReopenAnalytics\.track' CmdReopen \
  | grep -v '@MainActor' || true)"
if [ -n "$nonisolated_track_hits" ]; then
  bad "nonisolated default closure calls @MainActor CommandReopenAnalytics.track (annotate closure @MainActor or default to nil):"
  printf '%s\n' "$nonisolated_track_hits"
else
  pass "no nonisolated default closures calling CommandReopenAnalytics.track"
fi

# 6. Localizable.xcstrings valid JSON check (prevents malformed manual edits).
if python3 -c 'import json, pathlib; json.loads(pathlib.Path("CmdReopen/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))' 2>/dev/null; then
  pass "Localizable.xcstrings is valid JSON"
else
  bad "Localizable.xcstrings is not valid JSON"
fi

if [ "$fail" -gt 0 ]; then
  echo "FAILED: $fail rule violation(s)."
  exit 1
fi
echo "OK: all mechanical rules passed."
