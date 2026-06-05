#!/usr/bin/env bash
# block-destructive.sh
# PreToolUse hook for Claude Code. Reads a JSON blob from stdin (with
# tool_name + tool_input.command for Bash calls), greps the command for
# a deliberately-narrow set of destructive patterns, and exits 2 to block.
# Exits 0 to allow. Per spec §4.6: false positives are worse than misses,
# so the list is short. Per spec §4.7: the user can always confirm out-of-band.
set -euo pipefail

# --- Pattern list ----------------------------------------------------------
# Each pattern is a Perl-compatible regex (-P). Add/remove with care:
# a too-broad list will block legitimate dev work.
PATTERNS=(
  # Force push to a remote — can clobber remote history others depend on.
  'git push.*--force(-with-lease)?\b'
  'git push.*-f\b'

  # Hard reset — discards local working tree + index.
  'git reset.*--hard\b'

  # git clean with -f — removes untracked files. -fd also removes directories.
  'git clean.*-[a-zA-Z]*f'
  'git clean.*-fd\b'

  # Publish to a public registry — irreversible once tags propagate.
  'npm publish\b'
  'yarn publish\b'
  'pnpm publish\b'

  # SQL DDL drops — wipe tables / databases / indexes / schemas.
  'DROP\s+(TABLE|DATABASE|INDEX|SCHEMA)\b'

  # Classic fork bomb. Never legit.
  ':\(\)\s*\{.*:\|:&\s*\}\s*;:'

  # rm -rf against root or $HOME specifically. We deliberately do NOT block
  # `rm -rf node_modules`, `rm -rf build/`, etc. — those are normal cleanup.
  'rm\s+-[a-zA-Z]*r[a-zA-Z]*f.*(/\s*$|~|\$HOME|\$\{HOME\})'
)
# ---------------------------------------------------------------------------

# Fail-open if jq is missing. Better to skip the check than to block all Bash.
if ! command -v jq >/dev/null 2>&1; then
  echo "block-destructive: jq not found; destructive check skipped" >&2
  exit 0
fi

# Read the entire stdin payload (Claude Code passes a JSON blob).
payload=$(cat)

# Extract tool_name and (for Bash) the command. tool_input may be missing
# or not an object — handle gracefully.
tool_name=$(printf '%s' "$payload" | jq -r '.tool_name // empty')
command=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')

# Only inspect Bash tool calls. Anything else: allow.
if [[ "$tool_name" != "Bash" ]]; then
  exit 0
fi

# Empty / missing command: nothing to check.
if [[ -z "$command" ]]; then
  exit 0
fi

# Grep each pattern. First match wins — print a clear error and exit 2.
for pattern in "${PATTERNS[@]}"; do
  if printf '%s' "$command" | grep -P -q "$pattern"; then
    matched=$(printf '%s' "$command" | grep -P -o "$pattern" | head -n1)
    echo "block-destructive: blocked '$matched' — this command matches the narrow destructive pattern list. If you really need to run it, confirm with the user out-of-band, then re-run." >&2
    exit 2
  fi
done

# No patterns matched: allow.
exit 0
