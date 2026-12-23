# Turns raw connector rows into plain page objects, using $cfg[0] (a hub's config.json).
# This is the only place that decides which pages are private, so the index and the topic skills always agree.
#
# Without fields.topic a page is private when every visibility value is private.
# With it, one private value is enough, and a page with no topic is hidden too unless it is an always page.
$cfg[0] as $c
| ($c.fields // {}) as $f
| ($c.values // {}) as $v
| (($f.topic // "") != "") as $topics_on
| def arr: if . == null then [] elif type == "array" then map(tostring) else [tostring] end;
  def norm: tostring | gsub("\\|"; "/") | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "");
  def prop($k): if $f[$k] == null then [] else (.properties // {})[$f[$k]] | arr end;
  def text($k): prop($k) | join(" ") | norm;
  def list($k): prop($k) | map(norm) | map(select(. != ""));
  def among($set): . as $x | ($set | arr | index($x)) != null;
  def hit($vals; $set): any($vals[]; among($set));
  [ .[]
    | prop("visibility") as $vis
    | (if hit(prop("load"); $v.load.always) then "always"
       elif hit(prop("load"); $v.load.ask) then "ask" else "auto" end) as $load
    | (if $topics_on then prop("topic") | map(select(norm != "")) else [] end) as $topics
    | ($topics_on and $load != "always" and ($topics | length) == 0) as $untagged
    | (if $topics_on then any($vis[]; among($c.scopes.private_values))
       else ($vis | length) > 0 and all($vis[]; among($c.scopes.private_values)) end) as $marked
    | { title: text("title"),
        summary: text("summary"),
        category: list("category"),
        keywords: list("keywords"),
        topics: $topics,
        load: $load,
        edit: (if hit(prop("edit"); $v.edit.small_edits) then "edit"
               elif hit(prop("edit"); $v.edit.agent_owned) then "own" else "ro" end),
        private: ($marked or $untagged),
        private_values: [$vis[] | select(among($c.scopes.private_values))],
        untagged: ($untagged and ($marked | not)),
        url: ((.url // "") | norm) }
  ]
