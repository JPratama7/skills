# `/learn-companion notes`

Learner-facing study notes — the durable, readable artifact of what has
been learned. State files track the learner *for the tutor*; notes serve
the learner between sessions and after the companion is gone.

## Layout

Notes live under `.learn-companion/notes/` (persistent, beside the state
files):

| File | Holds |
|---|---|
| `index.md` | One row per topic note: file, maintained-by (companion / learner / mixed), last updated, next review due |
| `<topic-slug>.md` | One study note per topic |
| `mine/` | Learner-authored notes — theirs to edit, never auto-rewritten |

`notes/` is a **derived artifact**: profile, roadmap, and progress remain
the source of truth about what was learned. Sessions never read notes as
context, and when a note and state disagree, state wins — fix the note.
Create `notes/` lazily on the first note, not at init.

## Note anatomy

```markdown
# <Topic>
Maintained by: companion | Last updated: <date> | Last reviewed: <date> | Next due: <date>

## Concepts
[The ideas as the learner now understands them — concise, in plain
language, a re-entry point rather than a transcript.]

## Gaps and open questions
[What Needs reinforcement says, phrased for the learner: "still shaky
on why X causes Y", "untouched: Z".]

## Sources
[Per reliability.md when the note cites material or external facts.]
```

Scheduling fields (`Last reviewed`, `Next due`) mirror the topic's values
in `progress.md` — copy them, don't compute a second schedule. Distinguish
what the learner reasoned out from what the tutor explained, same as
`progress.md` does; their demonstrated explanations may be distilled into
the note as theirs. Keep notes compact — if a section would help nobody
re-entering the topic cold, cut it.

## Auto-update contract

`study`, `review`, and `self-learn` call into this at milestones —
mastery confirmation, session report, a topic's review event. On each:

1. Update `notes/<topic>.md` for the topics touched: refresh Concepts,
   Gaps, and the scheduling fields from `progress.md`; touch `Last
   updated`.
2. Update `index.md` rows to match.
3. Companion-maintained sections only. `mine/` is never auto-edited; a
   learner's file gets changed only when they ask for it.

The write is quiet bookkeeping like `progress.md`, not a checkpoint —
don't ask permission each time, but do mention it in the session report.

## Reviewing the learner's own notes

When the learner asks you to look at *their* notes — a file in `mine/`,
a pasted block, a path — the deliverable is a **gap review, not a
rewrite**. Rewriting their note does the remembering for them and hides
the gap it was there to expose.

1. Read their note plus the relevant state/material coverage.
2. Report numbered findings in three buckets: accurate, missing, wrong —
   cite the line or claim for each. Wrong means contradicted by their
   materials or by what they've demonstrated, not merely phrased
   differently.
3. Each confirmed misconception goes to `progress.md` under Needs
   reinforcement with its error-type tag from pedagogy.md —
   `[concept-gap]`, `[application-failure]`, `[expression-unclear]`,
   `[knowledge-confusion]` — and routes back to `study`.
4. Hand the findings back; the learner revises. Offer `study` on the
   worst gap rather than fixing the note for them.

Rewrite only when they explicitly ask — and mark the rewritten file
`Maintained by: mixed`.

## Ingesting external notes

Notes arrive with two intents — keep them separate:

- **"Use these to learn from"** → source material. Register in
  `materials/manifest.md` per materials.md; that stays the single
  registry of supplied items.
- **"These are my notes — check / keep them"** → place under
  `notes/mine/` (copy, keep the original path noted in `index.md`) and
  run the gap review above.

When the intent is ambiguous, ask once — the difference decides whether
the notes get learned *from* or learned *about*.

## Export

Consolidate per-topic notes into a single `study-guide.md` in
`.learn-companion/notes/` (or a path the learner names): index page,
then topics in roadmap order, each keeping its provenance and sources
footer. Per-topic files stay canonical — the guide is a rebuild product,
regenerated on request, not maintained in parallel.
