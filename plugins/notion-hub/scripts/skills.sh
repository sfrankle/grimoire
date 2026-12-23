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
    real_dir "$2" > "$3/$name/.notion-hub" || return 1
    printf '%s\n' "$name"
  done <<<"$list"
}

# Print the hub folder a skill was generated from, or nothing when it is not a generated skill.
# Usage: skill_owner <skill dir>
skill_owner() {
  [ ! -L "$1" ] && [ -f "$1/.notion-hub" ] && head -1 "$1/.notion-hub"
  return 0
}

# Print a folder's real path, or the path as given when it does not exist.
real_dir() {
  (cd "$1" 2>/dev/null && pwd -P) || printf '%s\n' "$1"
}

# Return 0 when a skill was generated from this hub, or from a hub that no longer exists.
# Usage: replaceable <skill dir> <hub dir>
replaceable() {
  local owner
  owner="$(skill_owner "$1")"
  [ -n "$owner" ] || return 1
  [ ! -f "$owner/config.json" ] || [ "$(real_dir "$owner")" = "$(real_dir "$2")" ]
}

# Print the first folder in the way: one that has a wanted name but is not ours to replace.
# Usage: taken_skill <hub dir> <names, one per line>
taken_skill() {
  local name path
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    path="$(skills_dir)/$name"
    if { [ -e "$path" ] || [ -L "$path" ]; } && ! replaceable "$path" "$1"; then
      printf '%s\n' "$path"
      return 0
    fi
  done <<<"$2"
}

# Where swap_skills sets the old skills aside; empty when there is nothing to put back.
SWAP_OLD=""

# Swap in the staged skills and the new index together.
# This hub's old skills, and those of hubs that no longer exist, are set aside first and deleted last.
# When it returns 1 or is interrupted, call undo_swap to put them back.
# An empty <stage> only removes skills.
# Usage: swap_skills <hub dir> <stage> <new index>
swap_skills() {
  local path
  for path in "$(skills_dir)"/*; do
    [ -d "$path" ] || continue
    replaceable "$path" "$1" || continue
    if [ -z "$SWAP_OLD" ]; then
      SWAP_OLD="$(mktemp -d "$(skills_dir)/.notion-hub-old.XXXXXX")" || return 1
    fi
    mv "$path" "$SWAP_OLD/" || return 1
  done
  if [ -n "$2" ]; then
    for path in "$2"/*; do
      [ -d "$path" ] || continue
      mv "$path" "$(skills_dir)/" || return 1
    done
  fi
  mv "$3" "$1/index.md" || return 1
  drop_old_skills
}

# Delete the skills swap_skills set aside.
drop_old_skills() {
  [ -z "$SWAP_OLD" ] || rm -rf "$SWAP_OLD"
  SWAP_OLD=""
}

# Take out the new skills that were already moved in, then put the old ones back.
# Does nothing when no swap was started. If a skill can't be put back, says where it is.
# Usage: undo_swap <stage> <names, one per line>
undo_swap() {
  local name path
  # A name that is no longer in the stage was moved in.
  if [ -n "$1" ]; then
    while IFS= read -r name; do
      [ -z "$name" ] || [ -d "$1/$name" ] || rm -rf "$(skills_dir)/${name:?}"
    done <<<"$2"
  fi
  [ -n "$SWAP_OLD" ] || return 0
  for path in "$SWAP_OLD"/*; do
    [ -d "$path" ] || continue
    if ! mv "$path" "$(skills_dir)/"; then
      printf 'build-index: could not restore the old topic skills; they are in %s.\n' "$SWAP_OLD" >&2
      return 1
    fi
  done
  drop_old_skills
}
