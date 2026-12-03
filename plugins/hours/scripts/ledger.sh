#!/usr/bin/env bash
# The confirmed hours ledger: one CSV per year in ledger_dir, columns date,hours,bucket,description,source.
# Usage:
#   ledger.sh add <YYYY-MM-DD> <hours> <bucket> <description> <ping|manual>
#   ledger.sh show <from YYYY-MM-DD> <to YYYY-MM-DD>   rows in the range, as written
#   ledger.sh total [year]                             hours per bucket and the counted total against target_hours
# Reads HOURS_DIR and HOURS_LOCK_TRIES (tries a tenth of a second apart, default 50).
# Exit codes: 0 ok, 2 bad arguments, 3 missing config, jq or ledger_dir, 5 ledger locked by another writer.
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

HEADER="date,hours,bucket,description,source"

usage() {
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# //' >&2
  exit 2
}

valid_date() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]
}

# Quote a CSV field: double the quotes, wrap in quotes, newlines become spaces.
csv_field() {
  local v="${1//$'\n'/ }"
  v="${v//$'\r'/ }"
  printf '"%s"' "${v//\"/\"\"}"
}

# Print the ledger rows of the given files as tab-separated date, hours, bucket, description, source.
# Handles quoted fields with doubled quotes and commas; the header line is skipped.
rows() {
  awk '
    FNR == 1 { next }
    {
      line = $0; n = 0; f = ""; q = 0
      for (i = 1; i <= length(line); i++) {
        c = substr(line, i, 1)
        if (q) {
          if (c == "\"") { if (substr(line, i + 1, 1) == "\"") { f = f "\""; i++ } else q = 0 }
          else f = f c
        } else if (c == "\"") q = 1
        else if (c == ",") { out[++n] = f; f = "" }
        else f = f c
      }
      out[++n] = f
      gsub(/\t/, " ", out[3]); gsub(/\t/, " ", out[4])
      printf "%s\t%s\t%s\t%s\t%s\n", out[1], out[2], out[3], out[4], out[5]
    }' "$@"
}

ledger_root() {
  expand_tilde "$(config_get .ledger_dir "")"
}

cmd_add() {
  [ "$#" -eq 5 ] || usage
  local date="$1" hours="$2" bucket="$3" desc="$4" source="$5" dir file tries i
  valid_date "$date" || { echo "bad date: $date" >&2; exit 2; }
  if ! [[ "$hours" =~ ^[0-9]+(\.[0-9]+)?$ ]] || ! awk -v h="$hours" 'BEGIN { exit !(h > 0 && h <= 24) }'; then
    echo "hours must be a number above 0 and at most 24: $hours" >&2
    exit 2
  fi
  [ -n "${bucket// /}" ] || { echo "bucket is empty" >&2; exit 2; }
  [ -n "${desc// /}" ] || { echo "description is empty" >&2; exit 2; }
  case "$source" in ping | manual) ;; *) echo "source must be ping or manual" >&2; exit 2 ;; esac

  dir="$(ledger_root)"
  [ -n "$dir" ] || { echo "ledger_dir is not set in $(config_file)" >&2; exit 3; }
  # The parent must exist, so a typo in ledger_dir never creates a stray folder tree.
  [ -d "$(dirname "$dir")" ] || { echo "parent of ledger_dir does not exist: $dir" >&2; exit 3; }
  mkdir -p "$dir" || exit 3
  file="$dir/${date%%-*}.csv"

  # Global, so the EXIT trap can still read it after this function returns.
  LOCK="$dir/.ledger.lock"
  tries="${HOURS_LOCK_TRIES:-50}"
  i=0
  until mkdir "$LOCK" 2>/dev/null; do
    i=$((i + 1))
    [ "$i" -lt "$tries" ] || { echo "ledger is locked: $LOCK" >&2; exit 5; }
    sleep 0.1
  done
  trap 'rmdir "$LOCK" 2>/dev/null' EXIT

  [ -s "$file" ] || printf '%s\n' "$HEADER" > "$file"
  printf '%s,%s,%s,%s,%s\n' "$date" "$hours" "$(csv_field "$bucket")" "$(csv_field "$desc")" "$source" >> "$file"
  printf 'Added %s %sh %s\n' "$date" "$hours" "$bucket"
}

cmd_show() {
  if [ "$#" -ne 2 ] || ! valid_date "$1" || ! valid_date "$2"; then usage; fi
  local dir y files=()
  dir="$(ledger_root)"
  for ((y = 10#${1%%-*}; y <= 10#${2%%-*}; y++)); do
    [ -f "$dir/$y.csv" ] && files+=("$dir/$y.csv")
  done
  [ "${#files[@]}" -gt 0 ] || return 0
  rows "${files[@]}" | awk -F '\t' -v from="$1" -v to="$2" '$1 >= from && $1 <= to'
}

cmd_total() {
  [ "$#" -le 1 ] || usage
  local year="${1:-$(date +%Y)}" dir file target names prefixes
  [[ "$year" =~ ^[0-9]{4}$ ]] || usage
  dir="$(ledger_root)"
  file="$dir/$year.csv"
  target="$(config_get .target_hours 1225)"
  # Names of buckets marked "counts": false, and the prefix their subfolder names start with.
  names="$(jq -r '[.buckets[]? | select(.counts == false) | .name] | join("\t")' "$(config_file)")"
  prefixes="$(jq -r '[.buckets[]? | select(.counts == false) | .subfolders // empty | split("{}")[0] | select(length > 0)] | join("\t")' "$(config_file)")"
  if [ ! -f "$file" ]; then
    printf '%s: 0h of %s\n' "$year" "$target"
    return 0
  fi
  rows "$file" | awk -F '\t' -v year="$year" -v target="$target" -v names="$names" -v prefixes="$prefixes" '
    BEGIN {
      n = split(names, a, "\t"); for (i = 1; i <= n; i++) if (a[i] != "") skip[a[i]] = 1
      np = split(prefixes, pre, "\t")
    }
    function counts(b,    i) {
      if (b in skip) return 0
      for (i = 1; i <= np; i++) if (pre[i] != "" && index(b, pre[i]) == 1) return 0
      return 1
    }
    { h[$3] += $2; if (counts($3)) total += $2; else other += $2 }
    END {
      printf "%s: %sh of %s counted (%.0f%%)\n", year, total + 0, target, (target > 0 ? 100 * total / target : 0)
      if (other > 0) printf "Not counted: %sh\n", other
      for (b in h) printf "  %s %sh%s\n", b, h[b], (counts(b) ? "" : " (not counted)")
    }'
}

need_jq || { echo "hours needs jq" >&2; exit 3; }
[ -f "$(config_file)" ] || { echo "No config at $(config_file)" >&2; exit 3; }
[ "$#" -ge 1 ] || usage
cmd="$1"
shift
case "$cmd" in
  add) cmd_add "$@" ;;
  show) cmd_show "$@" ;;
  total) cmd_total "$@" ;;
  *) usage ;;
esac
