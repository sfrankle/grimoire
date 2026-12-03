# shellcheck shell=bash
# Shared helpers for the hourglass scripts.
# Source this file; it sets no options and prints nothing on success.

# The config sits at a fixed place so every script can find it: $HOURGLASS_DIR/config.json, default ~/.claude/hourglass.
CONFIG="${HOURGLASS_DIR:-$HOME/.claude/hourglass}/config.json"

# Return 1 when jq is not installed.
need_jq() {
  command -v jq >/dev/null 2>&1
}

# Exit 3 with a message when jq or the config is missing.
require_config() {
  need_jq || { echo "hourglass needs jq" >&2; exit 3; }
  [ -f "$CONFIG" ] || { echo "No config at $CONFIG" >&2; exit 3; }
}

valid_date() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]
}

# Replace a leading ~ or ~/ with $HOME.
expand_tilde() {
  # The quoted ~ is a literal match on purpose: paths arrive unexpanded.
  # shellcheck disable=SC2088
  case "$1" in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s\n' "$HOME/${1#"~/"}" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# Print the physical path of an existing folder, or the path unchanged when it does not exist.
physical_dir() {
  (cd "$1" 2>/dev/null && pwd -P) || printf '%s\n' "$1"
}

# Print a config value, or the default when it is unset.
# Usage: config_get <jq-path> <default>
config_get() {
  jq -r "$1 // empty" "$CONFIG" 2>/dev/null | grep . || printf '%s\n' "$2"
}

# Where raw pings go: config pings_dir, default the config's own folder.
pings_file() {
  printf '%s/pings.jsonl\n' "$(expand_tilde "$(config_get .pings_dir "${CONFIG%/*}")")"
}

# Where the confirmed yearly CSVs go: config ledger_dir.
ledger_root() {
  expand_tilde "$(config_get .ledger_dir "")"
}

# Print the bucket a folder belongs to, or nothing when no bucket's paths contain it.
# The longest matching path wins.
# Paths are compared as written, then with symlinks resolved.
# A bucket with "subfolders" (such as "Client: {}") names the first folder below the matched path in place of {}.
# Usage: bucket_for <dir>
bucket_for() {
  local dir="${1%/}" rdir="" name tmpl p rp rest best="" best_len=0 best_rest="" best_tmpl=""
  # Fields are split on the unit separator, since tabs would merge an empty template into the path.
  while IFS=$'\037' read -r name tmpl p; do
    [ -n "$p" ] || continue
    p="${p%/}"
    case "$dir" in
      "$p") rest="" ;;
      "$p"/*) rest="${dir#"$p"/}" ;;
      *)
        # Resolve symlinks only when the plain match fails.
        [ -n "$rdir" ] || rdir="$(physical_dir "$dir")"
        rp="$(physical_dir "$p")"
        case "$rdir" in
          "$rp") rest="" ;;
          "$rp"/*) rest="${rdir#"$rp"/}" ;;
          *) continue ;;
        esac
        ;;
    esac
    if [ "${#p}" -gt "$best_len" ]; then
      best="$name"
      best_len="${#p}"
      best_rest="$rest"
      best_tmpl="$tmpl"
    fi
  done <<EOF_BUCKETS
$(jq -r --arg home "$HOME" '.buckets[]? | select(.name | type == "string") | .name as $n | (.subfolders // "") as $t
  | (.paths // [])[] | sub("^~(?=/|$)"; $home) | [$n, $t, .] | join("\u001f")' "$CONFIG" 2>/dev/null)
EOF_BUCKETS
  [ -n "$best" ] || return 0
  if [ -n "$best_tmpl" ] && [ -n "$best_rest" ]; then
    printf '%s\n' "${best_tmpl//\{\}/${best_rest%%/*}}"
  else
    printf '%s\n' "$best"
  fi
}
