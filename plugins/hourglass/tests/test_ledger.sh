#!/usr/bin/env bash
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=assert.sh
. "$here/assert.sh"
setup
L="$HOME/drive/Hours/2026.csv"

assert_contains "$(bash "$LEDGER" total 2026)" "2026: 0h of 100" "empty ledger totals zero"

bash "$LEDGER" add 2026-03-02 1.5 Admin "invoices, receipts" ping >/dev/null
bash "$LEDGER" add 2026-03-03 2 "Client: bakery" 'site visit "kitchen"' manual >/dev/null
bash "$LEDGER" add 2026-03-04 3 Course "unit 4" manual >/dev/null
assert_eq 'date,hours,bucket,description,source
2026-03-02,1.5,"Admin","invoices, receipts",ping
2026-03-03,2,"Client: bakery","site visit ""kitchen""",manual
2026-03-04,3,"Course","unit 4",manual' "$(cat "$L")" "rows quoted, header written once"

assert_eq '2026-03-03	2	Client: bakery	site visit "kitchen"	manual' "$(bash "$LEDGER" show 2026-03-03 2026-03-03)" "show parses quoted fields"

out="$(bash "$LEDGER" total 2026)"
assert_contains "$out" "2026: 3.5h of 100 counted (4%)" "counted total excludes uncounted buckets"
assert_contains "$out" "Not counted: 3h" "uncounted hours shown"
assert_contains "$out" "Course 3h (not counted)" "uncounted bucket marked"

bash "$LEDGER" add 2027-01-04 1 Admin "new year" manual >/dev/null
assert_eq "yes" "$([ -f "$HOME/drive/Hours/2027.csv" ] && echo yes)" "one file per year"

before="$(cat "$L")"
assert_exit 2 "zero hours exits 2" -- bash "$LEDGER" add 2026-03-05 0 Admin x manual
assert_exit 2 "too many hours exits 2" -- bash "$LEDGER" add 2026-03-05 25 Admin x manual
assert_exit 2 "bad source exits 2" -- bash "$LEDGER" add 2026-03-05 1 Admin x guess
assert_exit 2 "empty description exits 2" -- bash "$LEDGER" add 2026-03-05 1 Admin " " manual
assert_exit 2 "bad date exits 2" -- bash "$LEDGER" add 5-3-2026 1 Admin x manual
mkdir "$HOME/drive/Hours/.ledger.lock"
assert_exit 5 "held lock exits 5" -- env HOURGLASS_LOCK_TRIES=1 bash "$LEDGER" add 2026-03-05 1 Admin x manual
rmdir "$HOME/drive/Hours/.ledger.lock"
assert_eq "$before" "$(cat "$L")" "failed adds write nothing"

jq 'del(.target_hours)' "$HOURGLASS_DIR/config.json" > "$T/c" && mv "$T/c" "$HOURGLASS_DIR/config.json"
assert_contains "$(bash "$LEDGER" total 2026)" "2026: 3.5h counted" "no target shows the plain total"

jq '.ledger_dir = "~/missing/Hours"' "$HOURGLASS_DIR/config.json" > "$T/c" && mv "$T/c" "$HOURGLASS_DIR/config.json"
assert_exit 3 "missing ledger parent exits 3" -- bash "$LEDGER" add 2026-03-05 1 Admin x manual
assert_eq "no" "$([ -e "$HOME/missing" ] && echo yes || echo no)" "no stray folders created"
finish
