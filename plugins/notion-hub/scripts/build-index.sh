#!/usr/bin/env bash
# Usage: build-index.sh <rows.json> [hub]
# Turns raw connector rows into index.md in that hub's folder.
# When config.json maps fields.topic it also writes one skill per topic; see skills.sh.
# With one hub the id may be left out; with several, name one.
# On any error it prints one reason to stderr, exits 1 and leaves index.md and the skills as they were.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"
# shellcheck source=skills.sh
. "$here/skills.sh"

fail() {
  printf 'build-index: %s\n' "$1" >&2
  exit 1
}

rows="$1"

need_jq || fail "jq is required but not installed."
[ -n "$rows" ] || fail "usage: build-index.sh <rows.json> [hub]"
dir="$(hub_resolve "${2:-}" 2>&1)" || fail "$dir"
config="$dir/config.json"
[ -f "$rows" ] || fail "rows file not found: $rows"

# Every page has a title, so a title column in no row means config.json fields is out of date.
jq -e --slurpfile cfg "$config" '$cfg[0].fields.title as $t | any(.[]; (.properties // {}) | has($t))' "$rows" >/dev/null 2>&1 \
  || fail "no row has the mapped title column, or the rows are malformed. Check config.json fields, index left unchanged."

# With topics on, a renamed topic or visibility column would show private pages, so stop instead.
missing="$(jq -r --slurpfile cfg "$config" '
  . as $rows | $cfg[0].fields as $f
  | if ($f.topic // "") == "" then empty else $f.topic, ($f.visibility // empty) end
  | . as $col | select(any($rows[]; (.properties // {}) | has($col)) | not)' "$rows" | head -1)"
[ -z "$missing" ] || fail "no row has the \"$missing\" column. Check config.json fields, nothing changed."

tmp="$(mktemp "$dir/.index.md.XXXXXX")" || fail "cannot write to $dir."
pages="$tmp.pages"
stage=""
names=""

# The new index is moved in last, so while $tmp exists the build is unfinished and any swap is undone.
cleanup() {
  if [ -e "$tmp" ]; then undo_swap "$stage" "$names"; else drop_old_skills; fi
  rm -f "$tmp" "$pages"
  [ -z "$stage" ] || rm -rf "$stage"
}
trap cleanup EXIT

jq --slurpfile cfg "$config" -f "$here/pages.jq" "$rows" > "$pages" 2>/dev/null \
  || fail "could not map rows with the config, index left unchanged."

topics_on=0
if [ -n "$(jq -r '.fields.topic // ""' "$config")" ]; then
  topics_on=1
  mkdir -p "$(skills_dir)" || fail "cannot write to $(skills_dir)."
  stage="$(mktemp -d "$(skills_dir)/.notion-hub.XXXXXX")" || fail "cannot write to $(skills_dir)."
  names="$(stage_skills "$pages" "$dir" "$stage")" || fail "could not write the topic skills, nothing changed."
  taken="$(taken_skill "$dir" "$names")"
  [ -z "$taken" ] || fail "$taken already exists and was not generated from this hub. Rename it or the topic, nothing changed."
fi

name="$(hub_name "$dir")"
url="$(jq -r '.hub.database_url // ""' "$config")"

{
  printf '# Notion hub index: %s\n\n' "$name"
  printf 'Built %s from %s. If that is more than a week ago, suggest /notion-refresh.\n' "$(date +%Y-%m-%d)" "$url"
  if [ "$topics_on" = 1 ]; then
    list="$(printf '%s\n' "$names" | paste -sd, - | sed 's/,/, /g')"
    printf 'Topic skills: %s.\n' "${list:-none}"
    printf 'Before answering anything a topic covers, load its skill: it looks the pages up live.\n'
  fi
  cat <<'HEADER'
Row flags: shared|private / always|auto|ask / ro|edit|own.
always = fetch before your first answer. auto = fetch when the task matches the title, summary or keywords. ask = fetch only when the user names it.
ro = never edit, propose changes in chat. edit = smallest edit to the right section. own = agent-owned, keep current.

HEADER
  jq -r '
    def norm: gsub("\\|"; "/") | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "");
    def opt($k; $v): if $v == "" then empty else "\($k): \($v)" end;
    sort_by(.title | ascii_downcase)
    | .[]
    | "- " + ([
        (if .private then "private" else "shared" end) + "/" + .load + "/" + .edit,
        .title, .summary,
        opt("category"; .category | join(", ")),
        opt("topic"; .topics | map(norm) | join(", ")),
        opt("keywords"; .keywords | join(", ")),
        .url
      ] | join(" | "))
  ' "$pages"
} > "$tmp" 2>/dev/null || fail "could not map rows with the config, index left unchanged."

count="$(grep -c '^- ' "$tmp")"
[ "$count" -gt 0 ] || fail "no rows produced, index left unchanged."

swap_skills "$dir" "$stage" "$tmp" || fail "could not replace the index or the topic skills in $(skills_dir), nothing changed."
printf 'Indexed %s pages.\n' "$count"
if [ "$topics_on" = 1 ]; then
  printf 'Topic skills: %s.\n' "${list:-none}"
  untagged="$(jq -r 'map(select(.untagged) | .title) | join("; ")' "$pages")"
  [ -z "$untagged" ] || printf 'Hidden, no topic: %s.\n' "$untagged"
  # A renamed private option turns its pages into shared ones, so name each private value that no page uses.
  unused="$(jq -r --slurpfile cfg "$config" '
    ($cfg[0].scopes.private_values // [] | if type == "array" then map(tostring) else [tostring] end) as $priv
    | $priv - [.[].private_values[]] | join(", ")' "$pages")"
  [ -z "$unused" ] || printf 'Private values no page uses: %s. If one was renamed in Notion, its pages are now shared: update scopes.private_values and refresh again.\n' "$unused"
fi
