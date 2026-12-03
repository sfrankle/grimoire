#!/usr/bin/env bash
# Hook for SessionStart, UserPromptSubmit and Stop.
# Appends one JSON line to pings.jsonl when the session folder maps to a bucket, and does nothing otherwise.
# Reads the hook input JSON on stdin, plus HOURGLASS_DIR and HOURGLASS_NOW (epoch seconds, for tests).
# Prints nothing and always exits 0: UserPromptSubmit output would land in the conversation.

exec 2>/dev/null >/dev/null

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

main() {
  local input cwd bucket now
  need_jq || return 0
  [ -f "$CONFIG" ] || return 0

  input=""
  [ -t 0 ] || input="$(cat)"
  [ -n "$input" ] || input='{}'
  # Prints "-" for input that is not a JSON object, so the final jq gets {} instead.
  cwd="$(printf '%s' "$input" | jq -r 'if type == "object" then .cwd // "" else "-" end')" || cwd="-"
  if [ "$cwd" = "-" ]; then input='{}'; cwd=""; fi
  [ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"
  bucket="$(bucket_for "$cwd")"
  [ -n "$bucket" ] || return 0

  now="${HOURGLASS_NOW:-$(date +%s)}"
  case "$now" in '' | *[!0-9]*) return 0 ;; esac

  # One short line per ping, so concurrent appends from parallel sessions stay whole.
  printf '%s' "$input" | jq -c --argjson ts "$now" --arg b "$bucket" --arg cwd "$cwd" '{
      ts: $ts,
      at: ($ts | strflocaltime("%Y-%m-%dT%H:%M:%S%z")),
      event: (.hook_event_name // ""),
      session: (.session_id // ""),
      bucket: $b,
      cwd: $cwd,
      hint: ((.prompt // "") | tostring | gsub("\\s+"; " ") | .[0:80])
    }' >> "$(pings_file)"
}

main || true
exit 0
