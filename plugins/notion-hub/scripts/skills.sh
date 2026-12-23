# shellcheck shell=bash
# Writes one skill per Notion topic, for build-index.sh. Source after lib.sh.
#
# A generated skill folder holds a .notion-hub file with the path of the hub it came from.
# Only folders with that file are ever replaced or deleted.

# The folder generated skills go in.
skills_dir() {
  printf '%s\n' "${NOTION_HUB_SKILLS_DIR:-$HOME/.claude/skills}"
}

# Write every topic skill into <stage> and print their names, one per line.
# Usage: stage_skills <pages.json> <hub dir> <stage>
stage_skills() {
  local list name skill here_jq
  here_jq="$(dirname "${BASH_SOURCE[0]}")/skills.jq"
  list="$(jq -c --slurpfile cfg "$2/config.json" --arg hub "$(hub_id "$2")" -f "$here_jq" "$1")" || return 1
  [ -n "$list" ] || return 0
  while IFS= read -r skill; do
    name="$(jq -r .name <<<"$skill")"
    mkdir "$3/$name" || return 1
    jq -r .text <<<"$skill" > "$3/$name/SKILL.md" || return 1
    printf '%s\n' "$2" > "$3/$name/.notion-hub" || return 1
    printf '%s\n' "$name"
  done <<<"$list"
}

# Print the hub folder a skill was generated from, or nothing when it is not a generated skill.
# Usage: skill_owner <skill dir>
skill_owner() {
  [ ! -L "$1" ] && [ -f "$1/.notion-hub" ] && head -1 "$1/.notion-hub"
  return 0
}

# Print the first folder in the way: one that has a wanted name but was not generated from this hub.
# Usage: taken_skill <hub dir> <names, one per line>
taken_skill() {
  local name path
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    path="$(skills_dir)/$name"
    if { [ -e "$path" ] || [ -L "$path" ]; } && [ "$(skill_owner "$path")" != "$1" ]; then
      printf '%s\n' "$path"
      return 0
    fi
  done <<<"$2"
}

# Delete this hub's generated skills, and those of hubs that no longer exist, then move the staged ones in.
# An empty <stage> only deletes.
# Usage: swap_skills <hub dir> <stage>
swap_skills() {
  local path owner
  for path in "$(skills_dir)"/*; do
    [ -d "$path" ] || continue
    owner="$(skill_owner "$path")"
    [ -n "$owner" ] || continue
    if [ "$owner" = "$1" ] || [ ! -f "$owner/config.json" ]; then
      rm -rf "$path" || return 1
    fi
  done
  [ -n "$2" ] || return 0
  for path in "$2"/*; do
    [ -d "$path" ] || continue
    mv "$path" "$(skills_dir)/" || return 1
  done
}
