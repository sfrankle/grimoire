#!/usr/bin/env bash
# Turns raw pings into a draft of blocks and hours per day, for the user to confirm.
# Usage: draft.sh <from YYYY-MM-DD> <to YYYY-MM-DD>
# Reads HOURS_DIR; dates are the machine's local time.
#
# Each ping counts as work until the next ping in the same bucket when that comes within gap_minutes,
# otherwise for tail_minutes.
# Minutes when several buckets are active are split evenly between them, so parallel sessions count wall-clock time once.
# Hours are rounded to the nearest quarter; under 7.5 minutes shows as <0.25h.
# Exit codes: 0 ok, 2 bad arguments, 3 missing config or jq.
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

valid_date() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]
}

if [ "$#" -ne 2 ] || ! valid_date "$1" || ! valid_date "$2"; then
  echo "usage: draft.sh <from YYYY-MM-DD> <to YYYY-MM-DD>" >&2
  exit 2
fi
need_jq || { echo "hours needs jq" >&2; exit 3; }
[ -f "$(config_file)" ] || { echo "No config at $(config_file)" >&2; exit 3; }

gap="$(config_get .gap_minutes 15)"
tail_min="$(config_get .tail_minutes 5)"
pings="$(hours_dir)/pings.jsonl"

if [ ! -s "$pings" ]; then
  printf 'No pings between %s and %s.\n' "$1" "$2"
  exit 0
fi

# Lines that are not JSON objects are skipped rather than failing the whole draft.
jq -R 'fromjson? | objects' "$pings" | jq -s -r --arg from "$1" --arg to "$2" --argjson gap "$gap" --argjson tail "$tail_min" '
  def day: strflocaltime("%Y-%m-%d");
  def hm: strflocaltime("%H:%M");
  def quarters: (. / 15 | round) / 4;
  # Minutes to a quarter-hour figure; work too short to round up still shows.
  def fmt: if . > 0 and quarters == 0 then "<0.25h" else (quarters | tostring) + "h" end;

  [ .[] | select((.ts | type) == "number" and (.bucket | type) == "string")
        | select((.ts | day) >= $from and (.ts | day) <= $to) ] as $pings

  # Intervals: one per ping, ending at the next ping in its bucket or after the tail.
  | [ $pings | group_by(.bucket)[] | sort_by(.ts) as $p
      | range(0; $p | length) as $i
      | $p[$i] as $x | ($p[$i + 1].ts // null) as $n
      | { bucket: $x.bucket, start: $x.ts,
          end: (if $n != null and ($n - $x.ts) <= $gap * 60 then $n else $x.ts + $tail * 60 end),
          hint: ($x.hint // "") } ] as $iv

  # Blocks: touching intervals in one bucket merged, for display.
  | [ $iv | group_by(.bucket)[] | sort_by(.start)
      | reduce .[] as $x ([];
          if length > 0 and .[-1].end == $x.start
          then .[-1].end = $x.end | .[-1].hints += [$x.hint]
          else . + [{ bucket: $x.bucket, start: $x.start, end: $x.end, hints: [$x.hint] }] end)
      | .[] ] | sort_by(.start) as $blocks

  # Minutes: each active minute shared evenly between the buckets active in it.
  | [ $iv[] | .bucket as $b | range((.start / 60 | floor); ((.end - 1) / 60 | floor) + 1) | { m: ., b: $b } ]
  | group_by(.m)
  | [ .[] | (map(.b) | unique) as $bs | .[0].m as $m | $bs[] | { day: ($m * 60 | day), bucket: ., share: (1 / ($bs | length)) } ]
  | group_by(.day) as $days

  | if ($pings | length) == 0 then "No pings between \($from) and \($to)." else
    "Draft hours \($from) to \($to) (gap \($gap) min, tail \($tail) min)\n" +
    ( [ $days[] | .[0].day as $d
        | "\n\($d) \($d + "T12:00:00Z" | fromdateiso8601 | strftime("%a"))"
          + ( [ $blocks[] | select(.start | day == $d)
                | "\n  \(.start | hm)-\(.end | hm)  \(.bucket)"
                  + ( [ .hints[] | select(length > 0) ] | unique | .[0:3]
                      | if length > 0 then "  (" + (map("\"" + . + "\"") | join(", ")) + ")" else "" end ) ]
              | add // "" )
          + "\n  total: "
          + ( group_by(.bucket) | map("\(.[0].bucket) \(map(.share) | add | fmt)") | join(", ") ) ]
      | join("\n") )
    + "\n\nWeek: "
    + ( [ $days[][] ] | group_by(.bucket) | map("\(.[0].bucket) \(map(.share) | add | fmt)") | join(", ") )
    end'
