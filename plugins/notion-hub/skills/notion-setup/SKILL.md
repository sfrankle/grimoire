---
name: notion-setup
description: Add or edit a Notion hub's config and rules, then build its index.
disable-model-invocation: true
argument-hint: "add | edit <hub>"
---

# Notion setup

Create or edit a hub's `config.json`, `rules.md` and optional `rules.private.md`, and the routing `rules.md` across hubs.
The hub root is `$NOTION_HUB_DIR`, or `~/.claude/notion-hub` when that is unset.
Create it if missing.
A hub is a subfolder of the root with a `config.json`; its folder name is its id.
A `config.json` at the top of the root is the old single-hub layout: offer to move it and its files into `<root>/<id>/`.
Each hub uses the connector named in its `hub.connector`, or the Notion connector when that is unset.
The shapes to fill are `../../examples/hubs/homelab/config.json`, `../../examples/hubs/homelab/rules.md` and, for routing, `../../examples/rules.md`.
Ask the user one question at a time, as plain prose.

## Steps

1. Check `jq` and, once known, the hub's connector are available; if either is missing, say which and stop.
2. Ask whether to add a hub or edit one, unless the argument says.
   Edit loads the named hub's files and keeps every unchanged value, showing a diff before writing.
3. Add: ask for the hub id (lowercase letters, digits and dashes), the connector, the database link (or search it and let them pick), the `show_in` folders, and a one-line pointer.
   Record them as `hub.connector`, `hub.show_in` and `hub.pointer`, and write into `<root>/<id>/`.
4. Fetch the data source and read its schema: property names and options.
   Propose `fields` from the property names, with `title` and `summary` required.
   Propose `values` from the options:
   - Map each `edit` option to `read_only`, `small_edits` or `agent_owned`.
     If the hub splits this across two columns, such as an owner and an access column, propose merging them into one.
   - Map `load` options to `always` and `ask`.
     Anything else counts as auto.
   Offer topic skills when the hub has a select or multi-select column naming each page's subject: map it as `fields.topic`.
   Refresh then writes one skill per topic, and session start stops listing every page.
   Say what changes for privacy: one private value hides a page whatever its other topics, and a page with no topic is hidden.
   The same column may be both `topic` and `visibility`.
   Confirm the mapping with the user.
   Record `version` as 1, plus `hub.name`, `hub.database_url` and `hub.data_source` (the `collection://` ID).
5. Ask which `visibility` values are private, and which folders may see private rows.
   These become `scopes.private_values` and `scopes.private_paths`.
   Ask before turning on `always_shows_everywhere`, and explain that one wrong load value would then expose a private page everywhere.
6. Set `saves`: ask whether Claude may update its own pages unasked (`update_owned`) and create new agent-owned pages unasked (`create`), each `auto` or `ask`.
   Suggest `auto` for updates, and `ask` for creates when the user wants the hub kept small.
   Set `new_pages`.
   `defaults` may not set the visibility or load field.
   Ask for an optional `template_url` and `marker`.
7. If the hub's `rules.md` exists, show it and keep or edit it, interviewing only on request.
   Otherwise seed it with three short questions: what goes in the hub, what goes elsewhere, and when to save.
   Offer `rules.private.md` for rules that would reveal private material, such as where personal documents live.
8. With two or more hubs, seed or edit the top-level `rules.md` as routing: which facts go to which hub id, and to ask the user when unclear.
9. Show every file to write, and write only after the user confirms.
10. Load the `notion-refresh` skill for that hub's id to build its index.
