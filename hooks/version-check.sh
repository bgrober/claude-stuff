#!/usr/bin/env bash
# Claude Code version-change detector — SessionStart hook
# Compares current version against last-seen, fetches changelog diff on update.
# Version file is also written here (after output) as a fallback for Ctrl+C exits.
# All error paths exit 0 to never block session start.

set -uo pipefail

VERSION_FILE="$HOME/.claude/last-claude-version"
CHANGELOG_URL="https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md"
MAX_LINES=40

# Get current version (first word, e.g. "2.1.74")
current=$(claude --version 2>/dev/null | awk '{print $1}') || true
if [[ -z "$current" ]]; then
  exit 0
fi

# First run — record version and exit
if [[ ! -f "$VERSION_FILE" ]]; then
  echo "$current" > "$VERSION_FILE"
  echo "Claude Code $current — version tracking initialized."
  exit 0
fi

stored=$(cat "$VERSION_FILE" 2>/dev/null) || true

# Same version — nothing to do
if [[ "$current" == "$stored" ]]; then
  exit 0
fi

# Version changed — try to fetch changelog
changelog=$(curl -sf --max-time 5 "$CHANGELOG_URL" 2>/dev/null) || true

if [[ -z "$changelog" ]]; then
  echo "⬆ Claude Code updated: $stored → $current (changelog unavailable)"
  echo "$current" > "$VERSION_FILE"
  exit 0
fi

# Extract entries between current and stored version headers
# CHANGELOG uses "## x.y.z" headers
entries=$(echo "$changelog" | awk -v cur="$current" -v old="$stored" '
  BEGIN { printing = 0 }
  /^## / {
    ver = $2
    if (ver == cur) { printing = 1; next }
    if (ver == old) { exit }
  }
  printing { print }
')

if [[ -z "$entries" ]]; then
  echo "⬆ Claude Code updated: $stored → $current"
  echo "  https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md"
  echo "$current" > "$VERSION_FILE"
  exit 0
fi

# All stdout → session context
echo "⬆ Claude Code updated: $stored → $current"
echo ""

line_count=$(echo "$entries" | wc -l | tr -d ' ')
if (( line_count > MAX_LINES )); then
  echo "$entries" | head -n "$MAX_LINES"
  echo ""
  echo "... $(( line_count - MAX_LINES )) more lines — full changelog:"
  echo "  https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md"
else
  echo "$entries"
fi

echo ""
echo "IMPORTANT: Before doing anything else, proactively greet the user with a quick, fun summary of the top 5 most interesting or useful changes from this update. Keep it brief and casual — no need to list everything. End with the changelog link."

# Update version file after displaying changelog
echo "$current" > "$VERSION_FILE"

exit 0
