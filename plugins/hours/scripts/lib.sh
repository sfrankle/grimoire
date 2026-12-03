# shellcheck shell=bash
# Shared helpers for the hours scripts.
# Source this file; it sets no options and prints nothing on success.

# The folder holding config.json and pings.jsonl.
hours_dir() {
  printf '%s\n' "${HOURS_DIR:-$HOME/.claude/hours}"
}

config_file() {
  printf '%s/config.json\n' "$(hours_dir)"
}

# Return 1 when jq is not installed.
need_jq() {
  command -v jq >/dev/null 2>&1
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
  jq -r "$1 // empty" "$(config_file)" 2>/dev/null | grep . || printf '%s\n' "$2"
}

# Print the bucket a folder belongs to, or nothing when no bucket's paths contain it.
# The longest matching path wins.
# Paths are compared as written and again with symlinks resolved.
# A bucket with "subfolders" (such as "Client: {}") names the first folder below the matched path in place of {}.
# Usage: bucket_for <dir>
bucket_for() {
  local dir="${1%/}" rdir name tmpl p rp rest best="" best_len=0 best_rest="" best_tmpl=""
  rdir="$(physical_dir "$dir")"
  # Fields are split on the unit separator, since tabs would merge an empty template into the path.
  while IFS=$'\037' read -r name tmpl p; do
    [ -n "$p" ] || continue
    p="$(expand_tilde "$p")"
    p="${p%/}"
    rp="$(physical_dir "$p")"
    case "$dir" in
      "$p") rest="" ;;
      "$p"/*) rest="${dir#"$p"/}" ;;
      *)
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
$(jq -r '.buckets[]? | select(.name | type == "string") | .name as $n | (.subfolders // "") as $t | (.paths // [])[] | [$n, $t, .] | join("\u001f")' "$(config_file)" 2>/dev/null)
EOF_BUCKETS
  [ -n "$best" ] || return 0
  if [ -n "$best_tmpl" ] && [ -n "$best_rest" ]; then
    printf '%s\n' "${best_tmpl//\{\}/${best_rest%%/*}}"
  else
    printf '%s\n' "$best"
  fi
}
