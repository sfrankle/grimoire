---
name: hours
description: Use when the user runs /hours, asks to review, confirm or log their work hours or timesheet, asks how many hours they have this year, or writes a line starting with "time:" (such as "time: 2h site visit").
---

# Hours

Turn the hook's raw pings into confirmed rows in the user's hours ledger, and log work done away from the agent.
The ledger is a record the user may have to show someone, so only write what the user has confirmed, and never invent hours.

The scripts live in `${CLAUDE_PLUGIN_ROOT}/scripts/`, which Claude Code sets to this plugin's folder; in other harnesses it is `../..` from this skill's folder.
The config is `~/.claude/hours/config.json`, or `$HOURS_DIR/config.json` when that is set.
The pings only come from Claude Code hooks; in other harnesses only manual entries work.

## No config yet

If the config is missing, offer to create one from `${CLAUDE_PLUGIN_ROOT}/examples/config.json`.
Ask one question at a time, as plain prose: where the ledger folder should live, which folders map to which bucket, and which buckets do not count toward the target.
Show the file before writing it.

## A "time:" line

For `time: 2h site visit` and the like, run straight away, with no weekly review:

1. Read the hours (`2h`, `1.5h`, `90m`, `45 min`) and the date (today unless the line names one, such as "yesterday" or "Tue").
2. Pick the bucket from the config's names, matching words in the line (a client's name maps to its subfolder bucket, such as `Client: <name>`).
   If no bucket fits, or two do, ask which one.
3. Run `ledger.sh add <date> <hours> <bucket> <description> manual`, with the line's own words as the description.
4. Confirm in one line, with the year's total from `ledger.sh total`.

## Weekly review

1. Pick the range.
   Default: from the day after the last `ping` row in the ledger (check with `ledger.sh show` over the last few weeks) up to yesterday, capped at 14 days.
   With no ledger rows yet, use the last 7 days.
2. Run `draft.sh <from> <to>` and `ledger.sh show <from> <to>`.
   Leave out any day and bucket already in the ledger, so nothing is entered twice.
3. Show the draft as one line per day and bucket: date, hours, bucket, and a short description written from the block hints.
   Say that parallel sessions are already split, and that times are a lower bound for work done in the agent.
4. Ask the user to confirm, correct or delete lines, and to add anything done away from the agent (site visits, calls, sketching, sourcing).
   Take their changes as given; do not argue for the draft's numbers.
5. Once they confirm, run `ledger.sh add` for each line: `ping` for lines from the draft, even when the user changed the hours, and `manual` for lines they added.
6. Finish with `ledger.sh total` for the year: counted hours against the target, and the weekly pace needed for the rest of the year.

## Scripts

- `draft.sh <from> <to>`: blocks and totals per day from the pings.
- `ledger.sh add <date> <hours> <bucket> <description> <ping|manual>`: append one row.
- `ledger.sh show <from> <to>`: rows already in the ledger.
- `ledger.sh total [year]`: hours per bucket and the counted total.

Exit code 3 means the config, `jq` or the ledger folder is missing; 5 means another session holds the ledger lock, so wait a moment and retry once.
