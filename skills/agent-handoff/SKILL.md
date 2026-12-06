---
name: agent-handoff
description: Produce a compressed brief for passing work between agents (subagent → parent, parent → subagent, peer, chained, session → future) without losing context. Use whenever an agent finishes a subtask and reports back, when delegating to a subagent, or when writing notes another agent or future-self will consume — "agent handoff", "handoff brief", "delegation note", "session handoff", or to preserve state across agent boundaries, even if the user never names the concept.
---

# Agent Handoff

Compress what one agent knows into a brief another can consume cold — dense enough for context, readable enough to skim. Not for user-facing updates (write prose), commit messages (use git), or deliverables (ship the artifact).

## Format

**Prose summary first, structured tail second** — judgment up top, facts below, never repeated. Omit empty sections. Trivial handoffs (one bullet, no questions) skip headers entirely.

```
[One-paragraph prose: what was done, current state, what's next]

## State
- Done: <completed, with evidence>
- Pending: <not yet done>
- Files: <path> — <one-line purpose>  (only files the reader must touch)
- Decisions: <choice> — <why, so the reader can reverse it correctly>

## Open
- Blocker: <what's stuck and why>
- Question: <what needs an answer>  Default: <fallback action>
- Risk: <what goes wrong if the reader proceeds unaware>
- Missing: <expected file/info that does not exist>

## Context
- Goal: <the actual objective>
- Constraints: <hard limits the reader must respect>
- Assumptions: <believed but NOT verified>
```

One line per tail entry — longer belongs in prose. Reference, don't quote: `auth.py:42-58` beats pasted code. Use the exact tail labels (`Blocker`, `Question`, `Risk`, `Missing`) — paraphrases like "Bug" or "Issue" break scanning.

## Lead by direction

First sentence = the only line guaranteed read — it answers "what do I do now?" and surfaces blockers. Anything unsolved, assumed, or explosive also goes in Open, never buried mid-list:

- **Subagent → parent:** verdict + evidence pointer; parent has context. *"Pick: pino. Bench data in `perf/results.json`. One open question."*
- **Parent → subagent:** task + file to open first (~15 words); zero-context reader. Extra rules below.
- **Peer → peer:** what changed and what didn't — confirm what's stable, then the deltas.
- **Session → future:** status (done / blocked / in-progress) + next concrete step. Future-you is past-you with amnesia.

## Ground it — verify, don't recall

The reader acts on guesses and certainties alike — a marked unknown costs less than a wrong fact.

- **`ls` every path at write time** — don't recall. Paths referenced inside inputs are claims, not facts: absent → `Missing:` in Open, never Files.
- **Cite only identifiers you've seen** — hashes, error strings, ticket IDs; else `Unverified:` or cut. **Numbers need a source** in session artifacts; else prefix `~` or drop.
- **Done means confirmed.** "Should be done" goes under Assumptions. Don't report the plan as the outcome.
- **Label secondhand verification** — if you did not rerun the check yourself, mark the claim `agent-reported, not verified`; never let someone else's report read as your own evidence.

## Delegation rules

Delegations are the most failure-prone handoff — zero context, no clarifying questions until minutes deep. On top of the general format:

- **One page max** — ≤400 words / ≤30 lines; longer means dumping.
- **Constraints before Context** — tail order: State → Decisions → Constraints → Open → Context.
- **Prioritize, don't enumerate** — Constraints nests `Critical:` (must not violate, 1-3 max) above `Required:` (must do, your choice how), each with indented bullets.
- **Default on every Question** — no safe default → becomes a Blocker, so it stops instead of guessing.
- **No implementation code** — the brief is *what and why*, not *how* (pasted code gets copied, not thought through).
- **Name external contracts exactly** — when the task produces or consumes another system's input, include the exact contract file path (schema, type, fixture, OpenAPI definition, or receiver test). If you don't know it, find it before delegating; if it does not exist, make that a Blocker. Never guess the location. Once found, add a one-line pointer in the architecture/contract doc so the next handoff skips the search.
- **Shapes not in the repo are questions** — when a concrete type or payload shape is required but no contract file or repo example defines it, ask before the first handoff rather than delegating a guess.
- **Hard bans need enforcement** — a banned command in Constraints is advisory only. Point to or create the harness's PreToolUse/permission deny rule; if none exists, say the ban is unenforced.

## Budgets

| Direction | Cap | Skip by default |
|---|---|---|
| Report-back | ~150 words | Context — the parent has it |
| Delegation | 400 words / 30 lines | — |
| Peer | ~250 words | Context — deltas only |
| Session | ~300 words | — |

Over cap means dumping, not briefing — push detail into files and point at it. Drop completed subtasks visible in git. Inline single-item state into prose; bullets start at 3 items.

## Placement

Inline when the receiver is a spawn away. File when it must outlive the session — default `.agent-handoff/<topic>.md` at project root; never `/tmp/` (handoffs exist to survive restarts). Directory override: `.memory/memory.json` → `agent-handoff` → `handoff_dir`.

## Reference files (load on demand)

- Worked examples or unusually complex handoffs → `references/handoff-examples.md` (all four directions + the trivial case).
