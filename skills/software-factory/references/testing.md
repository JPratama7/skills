# Stages 3 + 5 — Testing

Testing gates the factory twice: an acceptance harness built *before*
implementation (the definition of done) and a full factory pass after all items
land (the release decision). Unit tests inside each work item are the
implementer profile's job — this file covers the two factory-level gates.

## Stage 3 — Acceptance harness

Spawn a `test-engineer` worker (profile: `references/profiles.md`) whose brief
is: derive one executable check per acceptance criterion in
`.factory/requirements.md`.

- Tests live under `.factory/acceptance/` unless the repo already has a test
  suite location — then they go there, named `test_acceptance_*` or the repo's
  convention. The choice is recorded in `design.md` or the brief.
- Every test names its FR/NFR id. A failing acceptance test must answer
  "which requirement is broken" without investigation.
- NFR checks: measurable targets become benchmarks or audits where testable
  (latency assertions, secret scanning, schema fuzzing). Where a target can't
  be automated (e.g. usability), it becomes a **manual check entry** —
  listed explicitly in the test report, not silently dropped.
- At this stage every acceptance test should fail or error — nothing exists
  yet. That's correct: they are the target, not a regression suite.

### Verify the harness itself

The acceptance suite is the factory's ground truth — but nothing checks that
a test actually tests its criterion unless the coordinator does. A misread
criterion produces a green check that doesn't encode the requirement, and the
false-green propagates straight into the Stage-5 verdict.

- Require the test-engineer's report to include a **criterion map**: for every
  check, `criterion text → test name → what it asserts`. The map is auditable
  evidence, not prose.
- Spot-check a sample yourself: open the test for a few FRs (prioritize
  load-bearing ones) and confirm it asserts what the criterion says. A
  mismatch is a failed item — rework it through the normal ladder.

## Stage 5 — Factory pass and test-report.md

When all items are `done`, run everything: the acceptance suite plus the unit
tests, using the commands recorded during the build. Write
`.factory/test-report.md`:

```markdown
# Test report — <project name>  (<date>)
Verdict: SHIP | SHIP-WITH-KNOWN-ISSUES | DO-NOT-SHIP

## Acceptance results
| FR | Criterion | Test | Asserts | Result |
|----|-----------|------|---------|--------|
| FR-1 | <criterion text> | test_acceptance_x.py::test_y | <what it checks> | pass |

## NFR results
| NFR | Target | Result | Method |
|-----|--------|--------|--------|

## Unit suite     — totals: N passed, N failed, command used
## Manual checks  — items needing human verification + how to do them
## Known issues   — anything failing/skipped, with failure history
```

Then report to the user: the verdict, headline numbers, and known issues. The
coordinator owns this summary — don't make the user read the report to learn
the build's status.

A `DO-NOT-SHIP` verdict lists what failed and the recommended next move
(rework items, reopen design, or descope an FR back through Gate 1).
