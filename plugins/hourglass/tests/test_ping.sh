#!/usr/bin/env bash
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=assert.sh
. "$here/assert.sh"
setup
P="$HOURGLASS_DIR/pings.jsonl"

hook() { printf '%s' "$2" | HOURGLASS_NOW="$1" bash "$PING"; }

out="$(hook 1000 "{\"hook_event_name\":\"UserPromptSubmit\",\"session_id\":\"s1\",\"cwd\":\"$HOME/admin/sub\",\"prompt\":\"pay the  \\n invoice\"}")"
assert_eq "" "$out" "hook prints nothing"
assert_eq "Admin" "$(jq -r .bucket "$P")" "subfolder of a bucket path maps to it"
assert_eq "pay the invoice" "$(jq -r .hint "$P")" "prompt becomes a one-line hint"
assert_eq "s1 UserPromptSubmit 1000" "$(jq -r '"\(.session) \(.event) \(.ts)"' "$P")" "session, event and time recorded"

hook 1060 "{\"cwd\":\"$HOME/clients/bakery/drawings\"}"
assert_eq "Client: bakery" "$(tail -1 "$P" | jq -r .bucket)" "subfolders template names the client"
hook 1120 "{\"cwd\":\"$HOME/clients\"}"
assert_eq "Client work" "$(tail -1 "$P" | jq -r .bucket)" "bucket root uses the bucket name"

ln -s "$HOME/course" "$HOME/course-link"
hook 1180 "{\"cwd\":\"$HOME/course-link\"}"
assert_eq "Course" "$(tail -1 "$P" | jq -r .bucket)" "symlinked folder matches"

before="$(wc -l < "$P")"
hook 1200 "{\"cwd\":\"$HOME/other\"}"
hook 1200 "{\"cwd\":\"$HOME/admin-old\"}"
hook 1200 'not json'
assert_eq "$before" "$(wc -l < "$P")" "unmapped folders, lookalike prefixes and bad input log nothing"

jq '.pings_dir = "~/elsewhere"' "$HOURGLASS_DIR/config.json" > "$T/c" && mv "$T/c" "$HOURGLASS_DIR/config.json"
mkdir -p "$HOME/elsewhere"
hook 1250 "{\"cwd\":\"$HOME/admin\"}"
assert_eq "Admin" "$(jq -r .bucket "$HOME/elsewhere/pings.jsonl")" "pings_dir moves the pings file"

rm "$HOURGLASS_DIR/config.json"
assert_exit 0 "no config exits 0" -- hook 1300 "{\"cwd\":\"$HOME/admin\"}"
assert_eq "$before" "$(wc -l < "$P")" "no config logs nothing"
finish
