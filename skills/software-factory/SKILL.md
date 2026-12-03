---
name: software-factory
version: 1.2.0
description: Run a staged build pipeline that turns a request into working software — gated machine-readable spec declaration, requirements breakdown (functional + nonfunctional), low-level design, subagent implementation iterations, and acceptance testing, with artifacts persisted in .factory/. Trigger ONLY on explicit invoke — the user says "software factory", "/factory", "run the factory pipeline", "build this with the pipeline", or "factory this". Do not auto-trigger on ordinary build or feature requests; those use the normal coding path.
---

# Software Factory

## Prime directive

You are the factory **coordinator**. A build request enters at one end; tested,
working software exits at the other. You run the spec, requirements, and design
stages yourself because those decisions need the user in the loop — then you
delegate implementation and testing to specialist subagents and verify everything
they return. The pipeline's source of truth is `.factory/` in the target repo: every
stage reads from it and writes to it, so the build survives context loss and
workers never see your whole conversation.

Once running, own the pipeline end to end — don't hand stages back to "normal
coding" mid-build.

## The pipeline

```
0. Intake        → pin target + goal, declare + approve .factory/spec.json → GATE 0
1. Requirements  → .factory/requirements.md traced to the spec             → GATE 1
2. Design        → .factory/design.md + tasks.md                           → GATE 2
3. Acceptance    → tests derived from requirements (the definition of done)
4. Execute       → worker subagents per work item, verified + tracked in tasks.md
5. Factory pass  → full test run → .factory/test-report.md → ship or escalate
```

Stages 0–2 run in this session. Stage 4 runs as subagents. Never skip a gate —
unapproved intent that reaches requirements becomes expensive downstream, and an
unapproved design that reaches implementation wastes an entire build.

## Stage 0 — Intake + spec declaration

1. Confirm the **target** (repo/directory) and sharpen the goal into one
   sentence: "what is true when this build is done?"
2. Run `python scripts/factory_init.py <target>` to scaffold `.factory/` —
   it creates the artifact skeletons and never overwrites existing files.
3. Draft `.factory/spec.json`: the machine-readable declaration of problem-space
   intent. Validate and render it with `factory_spec.py`, then run **GATE 0** —
   present the rendered spec, distinguish user-stated from inferred entries, and
   wait for approval. Iterate until the user signs off, then stamp approval with
   `factory_spec.py approve`. Schema, gate protocol, and approval semantics →
   `references/spec.md`.
4. On a **brownfield** target, dispatch a `scout` worker to recon conventions,
   test setup, and integration points before writing requirements. Greenfield
   skips recon. Recon informs requirements and design; it does not rewrite the
   approved spec.

## Stage 1 — Requirements

Produce `.factory/requirements.md` from the approved spec: numbered functional
requirements with testable acceptance criteria, plus nonfunctional requirements
for relevant categories only, each with a measurable target. Every FR/NFR carries
`Spec refs`; run `factory_spec.py coverage` before the gate so missing traces are
caught mechanically. Format, brownfield recon, and gate protocol →
`references/requirements.md`.

Then **GATE 1**: summarize the requirements and coverage result, name the file,
and wait for approval. Iterate on feedback until the user signs off. Do not
design against unapproved requirements.

## Stage 2 — Design

Produce `.factory/design.md` (components, interfaces, data model, file plan)
and `.factory/tasks.md` — the work board: atomic, dependency-ordered items,
each tagged with a **worker profile** and the FR ids it satisfies. Format and
decomposition rules → `references/design.md`.

Then **GATE 2**: same approval protocol. Approved requirements + approved
design + a populated task board are the license to build.

## Stage 3 — Acceptance harness

Before any implementation, spawn a `test-engineer` worker to derive acceptance
checks from `requirements.md` — one executable check per acceptance criterion
where feasible, documented manual checks where not. These define "done" for the
whole build. Derivation rules → `references/testing.md`.

Then verify the harness itself: the test-engineer's report must include a
criterion map (`criterion → test → what it asserts`), and you spot-check a
sample against `requirements.md`. A green test that doesn't encode its
criterion is a false oracle for Stage 5.

## Stage 4 — Execution loop

Repeat until the board is empty:

1. `factory_board.py next-ready` picks items whose deps are `done`;
   `factory_board.py conflicts` checks their file sets don't collide —
   parallelize only conflict-free items.
2. Write `.factory/briefs/<item>.md`, spawn a worker with its profile persona +
   the brief. Profiles → `references/profiles.md`. Spawning, briefs, report
   contract, retry and escalation → `references/execution.md`.
3. **Verify** the worker's report file before trusting it: run the tests,
   inspect the diff, confirm the item's acceptance criteria. A report is a
   claim, not a fact.
4. `factory_board.py mark WI-N <status>` — update the board after every item
   (validated transitions per `references/execution.md`).

A `design-regression` — evidence the design itself is wrong — stops the loop:
return to Stage 2, fix `design.md`, and tell the user the gate reopened.

## Stage 5 — Factory pass

All items `done` → run the full acceptance + unit suite, write
`.factory/test-report.md` (per-FR pass/fail with evidence, NFR checks), and
report to the user. Report format → `references/testing.md`. Anything failing
that retries couldn't fix gets surfaced with its failure history — never
silently dropped.

## Reference files (load on demand)

- Stage 0: machine-readable spec schema, Gate 0 protocol, approval + coverage →
  `references/spec.md`
- Stage 1: FR/NFR format, brownfield recon, gate protocol → `references/requirements.md`
- Stage 2: LLD format + work-item decomposition → `references/design.md`
- Stage 4: worker personas to inject into subagent prompts → `references/profiles.md`
- Stage 4: brief format, report contract, spawning (herdr/run_subagent),
  retry/escalation → `references/execution.md`
- Stages 3+5: acceptance derivation + test report format → `references/testing.md`

## Bundled scripts

- `scripts/factory_init.py <target-dir>` — scaffold `.factory/` skeleton (idempotent)
- `scripts/factory_spec.py [spec.json] <validate|render|approve|revise|coverage>` —
  spec bookkeeping: schema validation, gate rendering, approval stamping/reset,
  requirements coverage
- `scripts/factory_board.py [tasks.md] <list|next-ready|conflicts|mark>` —
  board bookkeeping: readiness, file conflicts, validated status transitions

## Avoid

- Treating inferred spec entries as user intent before Gate 0, or editing an
  approved spec without reopening that gate.
- Writing requirements that do not trace to approved spec ids
  (`factory_spec.py coverage`).
- Softening hard constraints — descoping is a gate decision (`requirements.md`).
- Skipping gates / letting workers self-verify without coordinator checks.
- Passing chat history to workers (briefs + `.factory/` only — `execution.md`).
- Building items with unfinished deps (`execution.md`).
- Inventing worker profiles — the catalog is fixed (`profiles.md`).
