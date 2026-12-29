#!/usr/bin/env bash
# CORE: agnostic
# workflow-config.sh — read the team and touchpoint settings of CLAUDE.md.
#
#   workflow-config.sh get <key>   Print the value in force for one key.
#   workflow-config.sh show        Print every key with its value in force.
#   workflow-config.sh check       Exit 1 when a line is invalid or repeated,
#                                  or team mode has no tech lead.
#
# Keys (one `key: value` line each in CLAUDE.md → *Team and touchpoints*):
#   delivery-mode              solo | team
#   author, tech-lead          a GitHub login, or none
#   touchpoint-plan            all | e2-e3
#   touchpoint-diff            off | on
#   touchpoint-lead-request    ask | auto
#   touchpoint-lead-feedback   ask | auto
#   agent-attribution          block | warn
#
# A missing line takes the first value above (a repo installed before these
# settings existed behaves as it always did). An invalid or repeated line
# takes the most careful value, with a warning: team, all, on, ask, block.
#
# Exit: 0 ok, 1 check failed, 2 usage. WORKFLOW_CONFIG_FILE overrides the file.
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
FILE="${WORKFLOW_CONFIG_FILE:-$ROOT/CLAUDE.md}"
KEYS="delivery-mode author tech-lead touchpoint-plan touchpoint-diff touchpoint-lead-request touchpoint-lead-feedback agent-attribution"
BAD=0

usage() { sed -n '3,25p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
warn() { printf 'workflow-config: %s\n' "$*" >&2; BAD=1; }

spec() { # key → "<valid regex> <default> <careful value>"
  case "$1" in
    delivery-mode)            echo 'solo|team solo team' ;;
    author|tech-lead)         echo 'none|[A-Za-z0-9][A-Za-z0-9-]{0,38} none none' ;;
    touchpoint-plan)          echo 'all|e2-e3 all all' ;;
    touchpoint-diff)          echo 'off|on off on' ;;
    touchpoint-lead-request|touchpoint-lead-feedback) echo 'ask|auto ask ask' ;;
    agent-attribution)        echo 'block|warn block block' ;;
    *) return 1 ;;
  esac
}

get() {
  local key="$1" valid default careful found count
  read -r valid default careful <<< "$(spec "$key")"
  # A line of its own: `key: value`, optionally a bullet or in backticks. The
  # `=` keeps an empty value visible. auto-pr.yml and no-agent-attribution.yml
  # read the same way: change the three together.
  found=$(tr -d '\r' < "$FILE" 2>/dev/null \
    | sed -nE "s/^[[:space:]]*([-*][[:space:]]+)?\`?$key:[[:space:]]*@?([^\`]*)\`?[[:space:]]*\$/=\2/p" \
    | sed -E 's/[[:space:]]+$//')
  count=$(printf '%s' "$found" | grep -c '')
  if [ "$count" -eq 0 ]; then VALUE="$default"; return; fi
  if [ "$count" -gt 1 ]; then
    warn "'$key' appears $count times in CLAUDE.md; using '$careful'"; VALUE="$careful"; return
  fi
  found="${found#=}"
  case "$key" in author|tech-lead) ;; *) found=$(printf '%s' "$found" | tr '[:upper:]' '[:lower:]') ;; esac
  if printf '%s' "$found" | grep -qxE "$valid"; then VALUE="$found"
  else warn "'$key: $found' is not valid; using '$careful'"; VALUE="$careful"; fi
}

case "${1:-}" in
  get)
    spec "${2:-}" >/dev/null || usage
    get "$2"; printf '%s\n' "$VALUE" ;;
  show)
    for k in $KEYS; do get "$k"; printf '%s: %s\n' "$k" "$VALUE"; done ;;
  check)
    for k in $KEYS; do get "$k"; [ "$k" = delivery-mode ] && MODE="$VALUE"; [ "$k" = tech-lead ] && LEAD="$VALUE"; done
    if [ "$MODE" = team ] && [ "$LEAD" = none ]; then warn "delivery-mode is team but tech-lead is none"; fi
    exit "$BAD" ;;
  *) usage ;;
esac
