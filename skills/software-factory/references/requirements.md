# Stage 1 — Requirements

Break the approved spec into requirements the factory can build and test against.
Vague requirements produce vague acceptance tests, which produce an
unverifiable build — every requirement must be checkable, and every requirement
must trace back to `.factory/spec.json`.

## Spec input

Do not start until `factory_spec.py validate` passes and `approval.status` is
`approved`. The spec is the canonical declaration of intent; requirements are
the testable decomposition of that intent. Do not re-interview facts the spec
already declares, and do not quietly change them here. If requirements expose a
spec gap, return to Gate 0.

## Brownfield recon (existing repo only)

Before writing requirements, dispatch a `scout` worker (profile:
`references/profiles.md`) to answer:

- **Conventions** — code style, frameworks, patterns in neighboring code
- **Test setup** — test framework, how tests run, where they live
- **Integration points** — what the new work must plug into or coexist with
- **Impact surface** — existing code the build will touch or risk breaking

Record findings in `requirements.md` under `## Context`. Workers later inherit
this through briefs — it's how fresh subagents write code that looks like it
belongs.

## Interview

Most intent questions belong to Gate 0 and should already be answered in the
spec. Ask only what requirements decomposition still depends on — especially
recon findings, ambiguous priority/order, or acceptance thresholds not already
declared. One round, recommended answers included — don't interrogate. Infer
the rest and let the gate catch mistakes.

## requirements.md format

```markdown
# Requirements — <project name>
Goal: <one sentence: what is true when done>

## Context            (brownfield: recon findings; greenfield: stack/constraints)
## Functional requirements
### FR-1: <capability name>
- **Spec refs**: CAP-1, DOD-1
- **User**: <who/what triggers it>
- **Behavior**: <what happens>
- **Acceptance criteria**:
  - [ ] <testable condition — a check can return pass/fail on this>
  - [ ] <testable condition>
### FR-2: ...

## Nonfunctional requirements
### NFR-1: <category — performance / security / reliability / usability / scalability / maintainability / compatibility>
- **Spec refs**: CON-1
- **Target**: <measurable bar: "p95 response < 200ms", "all external input schema-validated", "zero hardcoded secrets">
- **Check**: <how it will be verified — benchmark, audit, test, review>

## Out of scope        (explicit non-goals — kills scope creep later)
## Assumptions         (things inferred, not confirmed — the gate validates these;
                         never a carve-out of a stated hard requirement)
```

Rules:

- Number every FR (`FR-N`) — design items and acceptance tests reference these
  ids. An FR with no number can't be tracked.
- Every FR/NFR gets a `- **Spec refs**:` line with at least one existing spec id.
  Requirements may combine or split spec capabilities, but they may not invent
  untraced scope or drop declared scope.
- Before Gate 1, run `python scripts/factory_spec.py coverage`. Every spec
  capability, hard constraint, and definition-of-done entry must be referenced;
  fix the requirements or return to Gate 0 if the spec itself is wrong.
- Acceptance criteria are conditions a check can falsify, not aspirations.
  "Handles errors gracefully" fails this bar; "returns 422 with field-level
  messages on invalid input" passes.
- Include only NFR categories that actually bind this project. A CLI tool
  rarely needs a scalability NFR; a public API always needs a security one.
  Each included NFR gets a numeric or binary target plus its check method.
- `Out of scope` and `Assumptions` are mandatory sections — they surface
  ambiguity while it's still cheap. Carry forward the spec's non-goals and
  assumptions, adding only requirements-level ones.
- **Hard constraints in the approved spec are non-negotiable.** If the spec says
  "must process 1M rows in under 5s", that requirement enters verbatim — no
  carve-outs. An assumption may document genuine ambiguity ("is stdin input
  required?"), but an assumption can never narrow an explicit requirement.
  If a constraint looks infeasible or overly broad, that finding goes to the
  user — never into a quiet exception. Softening a stated requirement without
  sign-off is the worst outcome this stage can produce: every downstream test
  inherits the gap.

## Gate 1 protocol

1. Tell the user the summary: FR count, NFR categories chosen, key assumptions,
   out-of-scope list, and the `factory_spec.py coverage` result. Point at
   `.factory/requirements.md` and `.factory/spec.json`.
2. Ask: "Approve these requirements? Anything missing, wrong, or out of place?"
3. Wait. On feedback, revise the file and re-present. If feedback changes declared
   intent rather than decomposition, return to Gate 0 and re-approve the spec.
   On approval, proceed to Stage 2 — the requirements are now frozen; later
   changes reopen this gate.
