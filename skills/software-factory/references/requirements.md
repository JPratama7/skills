# Stage 1 — Requirements

Break the request into requirements the factory can build and test against.
Vague requirements produce vague acceptance tests, which produce an
unverifiable build — every requirement must be checkable.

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

Ask only what the requirements depend on: who uses it, the must-have
capabilities, hard constraints (stack, budget, latency, compliance), and
explicit exclusions. One round, recommended answers included — don't
interrogate. Infer the rest and let the gate catch mistakes.

## requirements.md format

```markdown
# Requirements — <project name>
Goal: <one sentence: what is true when done>

## Context            (brownfield: recon findings; greenfield: stack/constraints)
## Functional requirements
### FR-1: <capability name>
- **User**: <who/what triggers it>
- **Behavior**: <what happens>
- **Acceptance criteria**:
  - [ ] <testable condition — a check can return pass/fail on this>
  - [ ] <testable condition>
### FR-2: ...

## Nonfunctional requirements
### NFR-1: <category — performance / security / reliability / usability / scalability / maintainability / compatibility>
- **Target**: <measurable bar: "p95 response < 200ms", "all external input schema-validated", "zero hardcoded secrets">
- **Check**: <how it will be verified — benchmark, audit, test, review>

## Out of scope        (explicit non-goals — kills scope creep later)
## Assumptions         (things inferred, not confirmed — the gate validates these;
                         never a carve-out of a stated hard requirement)
```

Rules:

- Number every FR (`FR-N`) — design items and acceptance tests reference these
  ids. An FR with no number can't be tracked.
- Acceptance criteria are conditions a check can falsify, not aspirations.
  "Handles errors gracefully" fails this bar; "returns 422 with field-level
  messages on invalid input" passes.
- Include only NFR categories that actually bind this project. A CLI tool
  rarely needs a scalability NFR; a public API always needs a security one.
  Each included NFR gets a numeric or binary target plus its check method.
- `Out of scope` and `Assumptions` are mandatory sections — they surface
  ambiguity while it's still cheap.
- **Hard constraints the user states are non-negotiable.** If the prompt says
  "must process 1M rows in under 5s", that requirement enters verbatim — no
  carve-outs. An assumption may document genuine ambiguity ("is stdin input
  required?"), but an assumption can never narrow an explicit requirement.
  If a constraint looks infeasible or overly broad, that finding goes to the
  user at Gate 1 — never into a quiet exception. Softening a stated
  requirement without sign-off is the worst outcome this stage can produce:
  every downstream test inherits the gap.

## Gate 1 protocol

1. Tell the user the summary: FR count, NFR categories chosen, key assumptions,
   out-of-scope list. Point at `.factory/requirements.md`.
2. Ask: "Approve these requirements? Anything missing, wrong, or out of place?"
3. Wait. On feedback, revise the file and re-present. On approval, proceed to
   Stage 2 — the requirements are now frozen; later changes reopen this gate.
