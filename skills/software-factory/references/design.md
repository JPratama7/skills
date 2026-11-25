# Stage 2 — Low-level design + work decomposition

Design serves two masters: it's detailed enough that a fresh subagent can
implement a work item without asking design questions, and it decomposes into
items small enough that one worker finishes each in a single run. Design to the
interfaces; don't write the implementation.

## design.md format

```markdown
# Design — <project name>
Implements: .factory/requirements.md (approved <date>)

## Architecture       — components/modules, one-line responsibility each
## Interfaces         — signatures, endpoints, schemas, contracts between components
## Data model         — entities, fields, storage, invariants
## Error handling     — failure modes and the chosen strategy
## File plan          — every file the build creates/touches, with its owner item
## Decisions          — non-obvious choices + why (workers follow these, don't re-litigate)
```

Design rules:

- Every FR must map to at least one component — an FR with no component is an
  undesignable requirement; send it back to Stage 1.
- Interfaces are exact: real signatures, real route paths, real field names.
  Workers implement against these verbatim; vague interfaces cause integration
  failures at assembly time.
- The file plan prevents two workers claiming the same file — assign every
  file to exactly one work item.

## Work decomposition → tasks.md

Split the build into work items. A good item is **atomic**: one worker, one
brief, one verifiable change. Too big ("implement the backend") stalls workers;
too small ("write function X") wastes briefing overhead. Target: a coherent
unit a specialist finishes in one run — a module, an endpoint group, a schema +
migration, a test suite.

```markdown
# Task board — <project name>

| ID | Item | Profile | Satisfies | Depends on | Files | Status |
|----|------|---------|-----------|------------|-------|--------|
| WI-1 | <name> | implementer | FR-1, FR-3 | — | src/x.py, tests/test_x.py | pending |
```

- `Profile` comes only from `references/profiles.md` — pick by the item's
  nature: building code → `implementer`, writing acceptance/test suites →
  `test-engineer`, read-only investigation → `scout`, verifying a finished
  item → `reviewer`.
- `Depends on` lists WI ids. Order items so dependents come later; items with
  disjoint file sets and no dependency can run in parallel — mark that in the
  item name or a note.
- `Status` ∈ `pending | in-progress | blocked | done | failed`. The board is
  the coordinator's memory across the build — update it after every worker
  returns, never batch.

## Gate 2 protocol

Present: component count, work item count + profiles, the dependency order,
and any decisions the user should contest. Ask for approval, wait, iterate.
Approval freezes `design.md` — a mid-build design change requires reopening
this gate (see `references/execution.md`, design regression).
