# shellcheck shell=bash disable=SC2034  # PING, DRAFT and LEDGER are read by the files that source this.
# Test helpers.
# Source this file, then call finish at the end of the test file.
FAILS=0

pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1" >&2; FAILS=$((FAILS + 1)); }

assert_eq() {
  if [ "$1" = "$2" ]; then pass "$3"; else
    fail "$3"; printf '  expected: %s\n  actual:   %s\n' "$1" "$2" >&2
  fi
}

assert_contains() {
  case "$1" in *"$2"*) pass "$3" ;; *) fail "$3"; printf '  missing: %s\n  in: %s\n' "$2" "$1" >&2 ;; esac
}

# assert_exit <code> <name> -- <cmd...>
assert_exit() {
  local want="$1" name="$2"
  shift 3
  "$@" >/dev/null 2>&1
  local got=$?
  if [ "$got" = "$want" ]; then pass "$name"; else fail "$name"; printf '  expected exit %s, got %s\n' "$want" "$got" >&2; fi
}

finish() { [ "$FAILS" -eq 0 ]; exit $?; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PING="$ROOT/scripts/ping.sh"
DRAFT="$ROOT/scripts/draft.sh"
LEDGER="$ROOT/scripts/ledger.sh"
TMPS=""
export TZ=UTC

# setup: fresh HOME and hours dir with a config; sets T, HOME and HOURGLASS_DIR.
setup() {
  T="$(mktemp -d)"
  TMPS="$TMPS $T"
  export HOME="$T/home" HOURGLASS_DIR="$T/hours"
  mkdir -p "$HOME/admin/sub" "$HOME/clients/bakery/drawings" "$HOME/course" "$HOME/other" "$HOME/drive" "$HOURGLASS_DIR"
  cat > "$HOURGLASS_DIR/config.json" <<JSON
{
  "version": 1,
  "ledger_dir": "~/drive/Hours",
  "target_hours": 100,
  "gap_minutes": 15,
  "tail_minutes": 5,
  "buckets": [
    { "name": "Admin", "paths": ["~/admin"] },
    { "name": "Client work", "paths": ["~/clients"], "subfolders": "Client: {}" },
    { "name": "Course", "paths": ["~/course"], "counts": false },
    { "name": "Acquisition" }
  ]
}
JSON
}
# Called from the EXIT trap below.
# shellcheck disable=SC2329
cleanup() { for d in $TMPS; do rm -rf "$d"; done; }
trap cleanup EXIT
