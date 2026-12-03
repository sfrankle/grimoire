#!/usr/bin/env bash
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=assert.sh
. "$here/assert.sh"
setup
P="$HOURGLASS_DIR/pings.jsonl"
# 2026-03-02 is a Monday; times are UTC.
day=1772409600
ping() { printf '{"ts":%s,"bucket":"%s","hint":"%s"}\n' "$((day + $1 * 60))" "$2" "${3:-}" >> "$P"; }

assert_contains "$(bash "$DRAFT" 2026-03-02 2026-03-08)" "No pings" "empty log says so"

# Admin 09:00-10:00 with pings every 10 minutes, then a lone ping at 11:00.
for m in 540 550 560 570 580 590 600; do ping "$m" Admin "invoices"; done
ping 660 Admin
# Two parallel sessions in different buckets, 14:00-14:30, pings every 10 minutes.
for m in 840 850 860 870; do ping "$m" "Client: bakery" "floor plan"; ping "$m" Admin; done
echo 'garbage' >> "$P"

out="$(bash "$DRAFT" 2026-03-02 2026-03-08)"
assert_contains "$out" "2026-03-02 Mon" "day heading with weekday"
assert_contains "$out" "09:00-10:05  Admin  (\"invoices\")" "pings within the gap merge into one block, last ping adds the tail"
assert_contains "$out" "11:00-11:05  Admin" "lone ping counts the tail"
assert_contains "$out" "14:00-14:35  Client: bakery" "parallel block shown in full"
# Admin: 65 + 5 + 35/2 = 87.5 min -> 1.5h; bakery 17.5 min -> 0.25h.
assert_contains "$out" "total: Admin 1.5h, Client: bakery 0.25h" "parallel minutes split between buckets"
assert_contains "$out" "Week: Admin 1.5h, Client: bakery 0.25h" "week totals"

assert_contains "$(bash "$DRAFT" 2026-03-03 2026-03-08)" "No pings" "range excludes other days"
assert_exit 2 "bad date exits 2" -- bash "$DRAFT" 2026-3-2 2026-03-08
assert_exit 2 "missing argument exits 2" -- bash "$DRAFT" 2026-03-02
finish
