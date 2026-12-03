# hourglass

Track the hours you spend on your own business without having to remember to.
Hooks log a "ping" each time you work with Claude Code in a folder you mapped to a bucket.
Once a week `/hourglass` turns the pings into a draft, you confirm or correct it and add work done away from the agent, and the confirmed rows go into a yearly CSV.

It was built to keep a record toward an annual hours target, such as a self-employment hours criterion, so the ledger holds only what you confirmed.
The target is optional; without one you just get the totals.
Pings measure time spent in the agent, so treat them as a lower bound and add the rest yourself.

## How it works

- **Ping.** On `SessionStart`, `UserPromptSubmit` and `Stop`, `scripts/ping.sh` checks the session folder against your buckets.
  When one matches, it appends a line to `<pings_dir>/pings.jsonl`: time, session id, folder, bucket, and the first 80 characters of the prompt as a hint.
  Folders that match no bucket are not logged at all.
  The hook prints nothing, so it never adds text to your conversation.
- **Draft.** `scripts/draft.sh` groups pings into blocks.
  A ping counts until the next ping in the same bucket when that comes within `gap_minutes` (default 15), otherwise for `tail_minutes` (default 5).
  When sessions in different buckets overlap, each minute is split evenly between them, so wall-clock time is counted once.
- **Ledger.** `/hourglass` shows the draft, you confirm it, and `scripts/ledger.sh` appends rows to `<ledger_dir>/<year>.csv` with the columns `date,hours,bucket,description,source`.
  `source` is `ping` for rows that came from the draft and `manual` for rows you added.
- **Quick entries.** Write `time: 2h client call` in any session and the skill logs it as a manual row straight away.

Raw pings stay in `pings_dir`; only confirmed rows reach `ledger_dir`, which can be a synced drive.

## Install

```
/plugin marketplace add sfrankle/grimoire
/plugin install hourglass@grimoire
```

You need `jq`, for example `brew install jq`.
Without it, or without a config, the hook does nothing.

## Config

Create `~/.claude/hourglass/config.json` (or `$HOURGLASS_DIR/config.json`); run `/hourglass` and it offers to do this for you.
See `examples/config.json`:

- `pings_dir`: where raw pings go. Defaults to the config's own folder.
- `ledger_dir`: where the confirmed yearly CSVs go. Its parent folder must exist.
- `target_hours`: optional yearly target that `ledger.sh total` measures against.
- `gap_minutes`, `tail_minutes`: how pings become blocks.
- `buckets`: each has a `name` and optional `paths`.
  A bucket with no paths, such as `Acquisition`, is for manual entries only.
  `"subfolders": "Client: {}"` names a bucket after the first folder below the path, so `~/Clients/bakery` logs as `Client: bakery`.
  `"counts": false` keeps a bucket in the ledger but out of the counted total.
  The longest matching path wins.

## Tests

`bash tests/run.sh`
