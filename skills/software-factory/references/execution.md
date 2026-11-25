# Stage 4 — Execution loop

The coordinator picks ready items, briefs workers, verifies their claims, and
keeps the board honest. Workers are fresh subagents — everything they know
comes from their profile persona, their brief file, and the repo itself.

## Brief format — .factory/briefs/WI-N-<name>.md

```markdown
# Brief: WI-N <item name>
Profile: <profile>
Repo: <target path>  |  Satisfies: <FR ids>  |  Files you own: <list>
Report to: .factory/reports/WI-N.md

## Task          — exactly what to build, citing design.md sections
## Context       — pointers only: "read .factory/design.md §Interfaces",
                   "conventions in src/api/" — never paste the whole design
## Done means    — the item's acceptance criteria + "your unit tests pass"
## Boundaries    — files/systems you must not touch; what's explicitly out
## Stop when     — report back instead of patching: the design's interface
                   can't satisfy a criterion; you need a file outside your
                   list; an ambiguity changes the item's scope. A stop is
                   information for the coordinator, not failure.
```

Briefs are small by design: a worker that needs the whole design to do one item
means the item was cut too big — go back to `references/design.md`.

## Report contract — .factory/reports/WI-N.md

A worker's return is a structured artifact, not chat prose — the same rule
the factory applies to its inputs applies to outputs. Every report file:

```markdown
# Report: WI-N <item name>
Status: done | stopped | failed
## Files      — created/changed, one per line
## Tests      — exact command + result output
## Deviations — brief ambiguities hit, decisions made, nothing if clean
## Stop reason — only if stopped: which stop condition triggered and why
```

The coordinator verifies the report against the brief's `Done means` before
marking the item — and the file persists into failure history when the retry
ladder appends it to the next brief.

## Spawning

If `HERDR_ENV=1`, spawn workers as herdr panes per the global rules (`subagents`
tab, 2x2, `herdr agent start --kind devin -- --model swe-2-max --permission-mode
smart`). Otherwise use the harness's subagent tool: `scout` → read-only profile,
all others → general profile. Pass the worker only: the persona block, the
brief path, the repo path, and what to report back.

Run items with disjoint file sets and satisfied dependencies in parallel —
that's the factory's throughput. Two items touching the same file run
sequentially even if both are ready.

## Board bookkeeping is scripted

Dependency readiness, file disjointness, and status transitions are
deterministic checks — a misread table corrupts build order or collides
workers, so `scripts/factory_board.py` owns them:

- `factory_board.py next-ready` — pending items whose deps are all `done`
- `factory_board.py conflicts` — ready items sharing files (must serialize)
- `factory_board.py mark WI-N <status>` — validates the transition: an item
  can't go `in-progress`/`done` with unfinished deps
- `factory_board.py list` — the board at a glance

Judgment stays with the coordinator — what the design means, which ready item
to run first. The script owns the bookkeeping.

## Verify before integrating

A worker's report file is a claim. Before marking `done`:

1. Run the test command it reported — confirm it passes now, in the real tree.
2. Inspect the diff — files stayed inside the item's file list, conventions
   match, nothing unrelated was changed.
3. Spot-check the acceptance criteria the item satisfies.

For risky or previously-failed items, dispatch a `reviewer` worker for an
independent verdict before marking `done`.

## Retry and escalation — bounded

A failing item climbs this ladder; each rung adds context, not just effort:

1. **Retry in the same worker** (max 2 attempts) — send the failure output back
   into the same run so it keeps its context.
2. **Fresh worker, once** — new subagent with the report file + failure history
   appended to its brief. Fresh eyes break fixation loops.
3. **Escalate to the user** — report the item, both failure histories, and your
   read on the cause. Never silently drop or re-pend a failed item.

Items that `stopped` on a stop condition don't count as failed — they're
coordinator input: file-conflict stops may mean a design/file-plan fix;
interface stops are design regressions (below).

## Design regression

Evidence that the design — not the worker — is wrong (an interface that can't
work, a dependency the file plan missed, criteria that contradict): stop the
loop. Fix `design.md` and any affected `tasks.md` rows, tell the user Gate 2
reopened and why, then resume. Items already `done` stay done unless the design
change invalidates them — say so explicitly in the board.
