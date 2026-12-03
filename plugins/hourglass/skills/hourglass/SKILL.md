---
name: hourglass
description: Use when the user runs /hourglass, asks to review, confirm or log their work hours or timesheet, asks how many hours they have this year, or writes a line starting with "time:" (such as "time: 2h client call").
---

# Hourglass

Turn the hook's raw pings into confirmed rows in the user's hours ledger, and log work done away from the agent.
The ledger is a record the user may have to show someone, so only write what the user has confirmed, and never invent hours.

The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`; the config is `~/.claude/hourglass/config.json`, or `$HOURGLASS_DIR/config.json` when that is set.

## No config yet

Offer to create one from `${CLAUDE_PLUGIN_ROOT}/examples/config.json`.
Ask one question at a time: where pings and the ledger should live, which folders map to which bucket, which buckets do not count, and whether there is a yearly target.
Show the file before writing it.

## A "time:" line

Log it straight away, with no weekly review:

1. Read the hours and the date (today unless the line names one).
2. Pick the bucket from the config, such as `Client: <name>` for a subfolder bucket; ask if none fits or two do.
3. Run `ledger.sh add <date> <hours> <bucket> <description> manual`, using the line's own words as the description.
4. Confirm in one line, with the year's total from `ledger.sh total`.

## Weekly review

1. Range: from the day after the last `ping` row in the ledger up to yesterday; with no rows yet, the last 7 days.
2. Run `draft.sh <from> <to>` and `ledger.sh show <from> <to>`, and leave out any day and bucket already in the ledger.
3. Show one line per day and bucket: date, hours, bucket, and a short description from the hints.
4. Ask the user to confirm, correct or delete lines, and to add work done away from the agent.
   Take their changes as given.
5. Run `ledger.sh add` for each confirmed line: source `ping` for lines from the draft, even if the hours changed, `manual` for lines they added.
6. Finish with `ledger.sh total`, and the weekly pace needed when there is a target.

Exit code 3 means the config, `jq` or the ledger folder is missing; 5 means another session holds the ledger lock, so retry once.
