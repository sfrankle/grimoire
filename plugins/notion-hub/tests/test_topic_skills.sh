#!/usr/bin/env bash
# shellcheck disable=SC2016  # backticks and $i in single quotes are literal text and jq.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=assert.sh
. "$here/assert.sh"

skill_names() { (cd "$SKILLS" 2>/dev/null && ls) | paste -sd, -; }
skill() { cat "$SKILLS/$1/SKILL.md"; }
desc() { sed -n 's/^description: //p' "$SKILLS/$1/SKILL.md" | jq -r .; }
row() { grep -F "| $1 |" "$HUB/index.md"; }
# state: every skill and the index, to compare before and after a failed build.
state() { (cd "$T" && find home/.claude hub -type f ! -name config.json -exec cksum {} + | sort); }

test_one_skill_per_topic() {
  setup_topics; build "$ROWS_TOPICS"
  assert_eq "homelab-backups,homelab-contracts,homelab-disks-power,homelab-network" "$(skill_names)" "one skill per shared topic"
  assert_contains "$(skill homelab-backups)" "name: homelab-backups" "skill: name matches folder"
}

test_off_without_topic_field() {
  setup; unset NOTION_HUB_SKILLS_DIR; build
  assert_eq "no" "$([ -e "$HOME/.claude/skills" ] && echo yes || echo no)" "no topic field: no skills folder"
  assert_not_contains "$(cat "$HUB/index.md")" "Topic skills:" "no topic field: index unchanged"
}

test_description() {
  setup_topics; build "$ROWS_TOPICS"
  local d; d="$(desc homelab-backups)"
  assert_contains "$d" "Use when a task touches Backups in the Notion hub Homelab Notes:" "description: topic and hub"
  assert_contains "$d" "backup, restic" "description: keywords"
  assert_contains "$d" "Quarterly restore steps" "description: summary when a page has no keywords"
  assert_not_contains "$d" "Nightly restic" "description: no summary when a page has keywords"
  assert_contains "$d" "Pages: NAS backup log; Restore drill." "description: titles"
}

test_description_ask() {
  setup_topics; build "$ROWS_TOPICS"
  assert_not_contains "$(desc homelab-disks-power)" "Warranty scans" "ask page: title not in a mixed topic"
  assert_not_contains "$(desc homelab-disks-power)" "receipt" "ask page: keywords not in a mixed topic"
  assert_contains "$(desc homelab-contracts)" "Use only when the user asks by name for" "ask-only topic: only by name"
  assert_contains "$(desc homelab-contracts)" "ISP contract" "ask-only topic: names its pages"
}

test_description_cap() {
  setup_topics
  build "$(patch_rows '[range(60) as $i | {url: "u\($i)", properties: {Name: "Long page title \($i)", Tags: ["keyword\($i)", "other\($i)"], Topic: ["Backups"]}}]')"
  local d; d="$(desc homelab-backups)"
  assert_eq "yes" "$([ "${#d}" -le 300 ] && echo yes || echo no)" "cap: at most 300 characters"
  assert_contains "$d" "keyword0" "cap: keywords survive"
  assert_contains "$d" "Long page title 0" "cap: titles keep some room"
}

test_description_yaml_safe() {
  setup_topics
  build "$(patch_rows '.[0].properties.Name = "Say \"hi\": <b>now</b>\nok"')"
  assert_contains "$(desc homelab-backups)" 'Say "hi": bnow/b ok' "yaml: quotes and newlines survive, angle brackets go"
  assert_eq "1" "$(grep -c '^description: ' "$SKILLS/homelab-backups/SKILL.md")" "yaml: description on one line"
}

test_private_never_leaks() {
  setup_topics; build "$ROWS_TOPICS"
  local all w; all="$(cat "$SKILLS"/*/SKILL.md)"
  for w in "Medical notes" clinic Appointments "Power bills" wattage "Rack power draw" ttt4 ttt5; do
    assert_not_contains "$all" "$w" "private: '$w' in no skill"
  done
  assert_eq "no" "$([ -e "$SKILLS/homelab-personal" ] && echo yes || echo no)" "private: no skill for the private topic"
  assert_contains "$(row 'Power bills')" "- private/" "private: one private value is enough"
}

test_untagged_hidden() {
  setup_topics
  local out; out="$(bash "$BUILD" "$ROWS_TOPICS")"
  assert_not_contains "$(cat "$SKILLS"/*/SKILL.md)" "Loose page" "untagged: in no skill"
  assert_contains "$(row 'Loose page')" "- private/" "untagged: hidden like a private page"
  assert_contains "$(row 'Working style')" "- shared/always/" "untagged: always page still loads"
  assert_contains "$out" "Hidden, no topic: Loose page." "untagged: build names it"
  assert_not_contains "$out" "Working style" "untagged: always page not reported"
}

test_unused_private_value_warns() {
  setup_topics
  assert_not_contains "$(bash "$BUILD" "$ROWS_TOPICS")" "Private values no page uses" "private warning: quiet when every value is used"
  patch_config '.scopes.private_values = ["Secret"]'
  assert_contains "$(bash "$BUILD" "$ROWS_TOPICS")" "Private values no page uses: Secret." "private warning: says when no page has the private value"
  patch_config '.scopes.private_values = ["Personal", "Medical"]'
  assert_contains "$(bash "$BUILD" "$ROWS_TOPICS")" "Private values no page uses: Medical." "private warning: names one unused value while another still matches"
  patch_config '.scopes.private_values = []'
  assert_not_contains "$(bash "$BUILD" "$ROWS_TOPICS")" "Private values no page uses" "private warning: quiet when no private value is set"
}

test_lookup_body() {
  setup_topics; build "$ROWS_TOPICS"
  local s; s="$(skill homelab-disks-power)"
  assert_contains "$s" '`notion-homelab`' "body: connector"
  assert_contains "$s" "collection://00000000-0000-0000-0000-000000000000" "body: data source"
  assert_contains "$s" '`Topic` includes "Disks & Power"' "body: exact topic value"
  assert_contains "$s" '`Topic` does not include "Personal"' "body: filters private pages out"
  assert_contains "$s" '"Only when asked"' "body: on-request rule"
  assert_contains "$s" '"Small edits"' "body: small edits rule"
  assert_contains "$s" '"Agent owned"' "body: agent-owned rule"
  assert_not_contains "$(printf '%s\n' "$s" | sed '1,/^---$/d' | sed '1,/^---$/d')" "Restore drill" "body: no page list"
}

test_separate_visibility_column() {
  setup_topics; patch_config '.fields.visibility = "Area"'
  build "$(patch_rows '.[0].properties.Area = ["Personal", "Homelab"] | .[2].properties.Area = "Homelab"')"
  assert_contains "$(skill homelab-network)" '`Area` does not include "Personal"' "separate column: filter uses it"
  assert_not_contains "$(cat "$SKILLS"/*/SKILL.md)" "NAS backup log" "separate column: private page kept out"
}

test_rename_leaves_only_new() {
  setup_topics; build "$ROWS_TOPICS"
  build "$(patch_rows 'map(if .properties.Topic == "Network" then .properties.Topic = "Wiring" else . end)')"
  assert_eq "homelab-backups,homelab-contracts,homelab-disks-power,homelab-wiring" "$(skill_names)" "rename: old skill gone, new one there"
}

test_topic_unmapped_removes() {
  setup_topics; build "$ROWS_TOPICS"
  patch_config 'del(.fields.topic) | .fields.visibility = "Area"'; build
  assert_eq "" "$(skill_names)" "topic unmapped: generated skills removed"
}

test_other_skills_untouched() {
  setup_topics
  mkdir -p "$SKILLS/my-skill" "$SKILLS/homelab-mine" "$SKILLS/garden-seeds" "$NOTION_HUB_DIR/garden"
  echo mine > "$SKILLS/my-skill/SKILL.md"; echo mine > "$SKILLS/homelab-mine/SKILL.md"
  echo '{}' > "$NOTION_HUB_DIR/garden/config.json"
  echo garden > "$SKILLS/garden-seeds/SKILL.md"; printf '%s\n' "$NOTION_HUB_DIR/garden" > "$SKILLS/garden-seeds/.notion-hub"
  bash "$BUILD" "$ROWS_TOPICS" homelab >/dev/null
  assert_eq "mine" "$(skill my-skill)" "others: user skill kept"
  assert_eq "mine" "$(skill homelab-mine)" "others: user skill with the hub prefix kept"
  assert_eq "garden" "$(skill garden-seeds)" "others: another hub's skill kept"
}

test_removed_hub_cleaned() {
  setup_topics
  mkdir -p "$SKILLS/gone-seeds"; echo x > "$SKILLS/gone-seeds/SKILL.md"
  printf '%s\n' "$NOTION_HUB_DIR/gone" > "$SKILLS/gone-seeds/.notion-hub"
  build "$ROWS_TOPICS"
  assert_eq "no" "$([ -e "$SKILLS/gone-seeds" ] && echo yes || echo no)" "removed hub: its skill goes"
}

test_name_conflict_changes_nothing() {
  setup_topics; build "$ROWS_TOPICS"
  mkdir -p "$SKILLS/homelab-wiring"; echo mine > "$SKILLS/homelab-wiring/SKILL.md"
  local before rows err; before="$(state)"
  rows="$(patch_rows 'map(if .properties.Topic == "Network" then .properties.Topic = "Wiring" else . end)')"
  err="$(bash "$BUILD" "$rows" 2>&1)"
  assert_exit 1 "conflict: exits 1" -- bash "$BUILD" "$rows"
  assert_contains "$err" "homelab-wiring" "conflict: names the folder"
  rm "$rows"
  assert_eq "$before" "$(state)" "conflict: nothing changed"
}

test_moved_hub_root() {
  setup_topics; build "$ROWS_TOPICS"
  local root="$NOTION_HUB_DIR"
  NOTION_HUB_DIR="$root/" assert_exit 0 "root with a trailing slash: still ours" -- bash "$BUILD" "$ROWS_TOPICS"
  mv "$root" "$T/moved"
  NOTION_HUB_DIR="$T/moved" assert_exit 0 "moved root: refresh works" -- bash "$BUILD" "$ROWS_TOPICS"
  assert_eq "homelab-backups,homelab-contracts,homelab-disks-power,homelab-network" "$(skill_names)" "moved root: same skills"
  assert_contains "$(cat "$SKILLS/homelab-network/.notion-hub")" "/moved/homelab" "moved root: skill records the new place"
}

test_live_hub_keeps_its_name() {
  setup_topics
  mkdir -p "$SKILLS/homelab-network" "$NOTION_HUB_DIR/garden"
  echo '{}' > "$NOTION_HUB_DIR/garden/config.json"
  echo garden > "$SKILLS/homelab-network/SKILL.md"; printf '%s\n' "$NOTION_HUB_DIR/garden" > "$SKILLS/homelab-network/.notion-hub"
  assert_exit 1 "another live hub's skill in the way: exits 1" -- bash "$BUILD" "$ROWS_TOPICS" homelab
  assert_eq "garden" "$(skill homelab-network)" "another live hub's skill in the way: kept"
}

# fake_mv <pattern> <shell code>: put an mv first in PATH that runs the code when its source matches the pattern.
fake_mv() {
  mkdir -p "$T/bin"
  printf '#!/bin/sh\ncase "$1" in %s) %s ;; esac\nexec /bin/mv "$@"\n' "$1" "$2" > "$T/bin/mv"
  chmod +x "$T/bin/mv"
}

test_failed_swap_restores() {
  local before rows case_ name match action
  for case_ in "skill move fails|*/.notion-hub.*/homelab-network|exit 1" \
    "index move fails|*/.index.md.*|exit 1" \
    "killed half way|*/.notion-hub.*/homelab-network|kill -TERM \$PPID; exit 1"; do
    IFS='|' read -r name match action <<<"$case_"
    setup_topics; build "$ROWS_TOPICS"
    rows="$(patch_rows 'map(if .properties.Topic == ["Contracts"] then .properties.Topic = ["Agreements"] else . end) | .[0].properties.Name = "New name"')"
    before="$(state)"
    fake_mv "$match" "$action"
    assert_eq "failed" "$(PATH="$T/bin:$PATH" bash "$BUILD" "$rows" >/dev/null 2>&1 && echo ok || echo failed)" "swap, $name: build fails"
    rm "$rows"
    assert_eq "$before" "$(state)" "swap, $name: old skills and index restored"
    assert_eq "0" "$(find "$SKILLS" -maxdepth 1 -name '.notion-hub*' | wc -l | tr -d ' ')" "swap, $name: nothing left over"
  done
}

test_missing_columns_change_nothing() {
  setup_topics; build "$ROWS_TOPICS"
  local before rows; before="$(state)"
  rows="$(patch_rows 'map(del(.properties.Topic))')"
  assert_exit 1 "topic column gone: exits 1" -- bash "$BUILD" "$rows"
  assert_contains "$(bash "$BUILD" "$rows" 2>&1)" '"Topic"' "topic column gone: names it"
  assert_eq "$before" "$(state)" "topic column gone: nothing changed"
  patch_config '.fields.visibility = "Area"'
  assert_exit 1 "visibility column gone: exits 1" -- bash "$BUILD" "$ROWS_TOPICS"
  assert_eq "$before" "$(state)" "visibility column gone: nothing changed"
}

test_same_slug() {
  setup_topics
  build "$(patch_rows '.[0].properties.Topic = ["Disks / Power"] | .[2].properties.Topic = ["日本"]')"
  assert_eq "homelab-contracts,homelab-disks-power,homelab-disks-power-2,homelab-topic" \
    "$(skill_names | tr , '\n' | grep -v backups | paste -sd, -)" "slugs: clashes and non-Latin names still get a folder"
}

test_index_header() {
  setup_topics; build "$ROWS_TOPICS"
  assert_contains "$(cat "$HUB/index.md")" "Topic skills: homelab-backups, homelab-contracts, homelab-disks-power, homelab-network." "header: lists topic skills"
  assert_contains "$(row 'Restore drill')" "topic: Backups, Disks & Power" "rows: carry the topic"
}

test_skills_dir_override() {
  setup_topics; export NOTION_HUB_SKILLS_DIR="$T/elsewhere"; build "$ROWS_TOPICS"
  assert_eq "yes" "$([ -f "$T/elsewhere/homelab-network/SKILL.md" ] && echo yes || echo no)" "override: skills folder"
  unset NOTION_HUB_SKILLS_DIR
}

test_no_leftovers() {
  setup_topics; build "$ROWS_TOPICS"
  assert_eq "0" "$(find "$SKILLS" -maxdepth 1 -name '.notion-hub*' | wc -l | tr -d ' ')" "no staging folder left"
}

test_one_skill_per_topic; test_off_without_topic_field
test_description; test_description_ask; test_description_cap; test_description_yaml_safe
test_private_never_leaks; test_untagged_hidden; test_unused_private_value_warns; test_lookup_body; test_separate_visibility_column
test_rename_leaves_only_new; test_topic_unmapped_removes; test_other_skills_untouched; test_removed_hub_cleaned
test_name_conflict_changes_nothing; test_moved_hub_root; test_live_hub_keeps_its_name; test_failed_swap_restores
test_missing_columns_change_nothing; test_same_slug
test_index_header; test_skills_dir_override; test_no_leftovers
finish
