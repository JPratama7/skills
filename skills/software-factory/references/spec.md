# Stage 0 — Spec declaration

The spec is the user's declared problem-space intent in machine-readable form.
Requirements are an interpretation of that intent; `.factory/spec.json` is the
canonical record of what the user actually asked for. Keeping the two separate
prevents agent inference from silently becoming fact and gives every downstream
FR/NFR a traceable source.

The spec is **not a design**. Do not put architecture, file plans, APIs, or
implementation choices here unless the user explicitly declares them as
constraints.

## Authoring flow

1. Start from the user's request and the one-sentence intake goal.
2. Fill `.factory/spec.json` using the schema below. Mark each declarative
   item `source: "user"` when the user stated it and `source: "inferred"` when
   you inferred it. This distinction is the point of the gate: the user is
   approving their intent, not your guesses.
3. Ask only blocking questions, in one round where possible, each with a
   recommended answer. Record unresolved questions in `open_questions`; do not
   use questions to stall when a reasonable inference can be gated instead.
4. Run `python scripts/factory_spec.py validate` and fix every error.
5. Run `python scripts/factory_spec.py render` and present the rendered spec
   for Gate 0.

## Gate 0 protocol

Present the rendered summary plus: hard constraints, inferred items, blocking
questions, and non-goals. Ask:

> Approve this spec? Anything missing, wrong, or misclassified as inferred/user-stated?

Wait. On feedback, revise `spec.json`, validate, render, and re-present. The
user may edit the JSON directly; treat those edits as gate feedback. On approval,
run `python scripts/factory_spec.py approve`. The approval command stores a hash
of the approved content; any later content edit invalidates that approval.

Only an approved spec may enter Stage 1. A post-approval scope change is not a
quiet edit: run `python scripts/factory_spec.py revise` to reset approval to
`draft`, revise the content, and re-run Gate 0.

## spec.json schema

```json
{
  "schema_version": 1,
  "project": "<project name>",
  "goal": "<one sentence: what is true when done>",
  "actors": [
    {"id": "ACT-1", "statement": "<who or what uses/triggers it>", "source": "user|inferred"}
  ],
  "capabilities": [
    {"id": "CAP-1", "statement": "<observable capability>", "priority": "must|should|could", "source": "user|inferred"}
  ],
  "inputs": [
    {"id": "IN-1", "statement": "<input the system accepts>", "source": "user|inferred"}
  ],
  "outputs": [
    {"id": "OUT-1", "statement": "<output the system produces>", "source": "user|inferred"}
  ],
  "constraints": [
    {"id": "CON-1", "statement": "<constraint>", "kind": "hard|soft", "category": "technical|performance|security|reliability|usability|scalability|maintainability|compatibility|compliance|budget|other", "source": "user|inferred"}
  ],
  "non_goals": [
    {"id": "NG-1", "statement": "<explicit exclusion>", "source": "user|inferred"}
  ],
  "definition_of_done": [
    {"id": "DOD-1", "statement": "<externally checkable done condition>", "source": "user|inferred"}
  ],
  "open_questions": [
    {"id": "Q-1", "question": "<decision needed>", "recommended_answer": "<recommended resolution>", "blocking": true}
  ],
  "assumptions": [
    {"id": "A-1", "statement": "<inferred assumption>", "impact": "<what changes if wrong>"}
  ],
  "approval": {"status": "draft", "approved_at": null, "content_hash": null}
}
```

Rules:

- Use every top-level key even when its list is empty; the fixed shape makes
  the file machine-checkable and keeps omissions visible.
- `capabilities` and `definition_of_done` must not be empty. A build with no
  declared capability or done condition is not ready to gate.
- Ids are stable handles. Never renumber an approved id; corrections edit the
  statement, deletions remove the entry, and additions use fresh numbers.
- `hard` constraints are non-negotiable after approval. This applies even if
  they began as inference, because Gate 0 approval makes them declared scope.
- `blocking: true` questions must be emptied or flipped to non-blocking before
  approval. A spec approved while blocking questions remain is invalid.
- `assumptions` are inherently inferred, so they do not carry a `source` field;
  each must include the downstream impact if it proves wrong.

## Traceability into requirements

Every FR and NFR in `.factory/requirements.md` carries a `Spec refs` line:
`- **Spec refs**: CAP-1, CON-2`. Before Gate 1, run:

```bash
python scripts/factory_spec.py coverage
```

Coverage fails when a capability, hard constraint, or done criterion is not
referenced, when requirements cite an unknown spec id, or when an FR/NFR lacks
a `Spec refs` line. Coverage is necessary but not sufficient: the coordinator
still judges whether the requirement faithfully interprets the cited spec.
