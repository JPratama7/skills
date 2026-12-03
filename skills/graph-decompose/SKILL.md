---
name: graph-decompose
version: 3.0.0
description: Decompose a task into a strict DAG of atomic, parallel-executable graph nodes, each one a self-contained subagent prompt. Emit the plan as JSON + Mermaid. Plan only — never executes the graph itself. Trigger ONLY on explicit invoke — the user says "graph-decompose", "/graph-decompose", "decompose this into parallel tasks", "break this into a task graph", "split this into atomic nodes", or "split this into a DAG". Do not auto-trigger on ordinary multi-step work; the user must ask for graph decomposition specifically. To run a produced plan, use the `graph-execute` skill.
---

# Graph Decompose

## Prime directive

Turn one task into a strict DAG of atomic nodes. Each node is a single self-contained prompt that one subagent can execute end-to-end with no further decomposition. Output the plan as JSON (machine-readable) plus Mermaid (visual). Do not execute the plan — that is the `graph-execute` skill's job. After emitting, point the user at `graph-execute` if they want it run.

The value is parallelism: independent nodes run at the same time. A good decomposition maximizes ready-at-time-zero nodes and keeps the critical path short. A bad decomposition is a linear chain that pretended to be a graph.

## When to use

Explicit invoke only — the user must ask for graph decomposition specifically (trigger phrases in the frontmatter description).

If the user just describes a multi-step task without asking for decomposition, do not run this skill — handle the task normally. Overtriggering here produces graphs for work that didn't need them.

## Inputs

Collect before decomposing:

1. **The task** — one sentence of what should be true when done. If the user's framing is fuzzy, sharpen it first: "In one sentence, what's done when this is done?"
2. **Context** — files, repo, prior decisions, constraints. Ask for what you need; don't invent context.
3. **Granularity target** (optional) — default is "one subagent call per node". The user may want coarser (one logical step) or finer (one file edit). Honor it if stated; otherwise use the default.
4. **Model config** (optional) — if the user wants specific nodes run on specific models, capture it in their words: "use a fast model for the extraction nodes, the strong one for codegen". Emit their request verbatim as `model` fields. If the user never mentions models, leave `model` out of the plan entirely — the executor uses its harness default.
5. **Skill config** (optional) — if the user wants nodes to run with specific skills preloaded, capture it: "use the tdd skill for the test node, ponytail for the refactor node". Emit their requests verbatim as `skills` arrays. If the user never mentions skills, leave `skills` out of the plan entirely — the executor runs nodes without skill instructions.

If any input is missing and material, ask for it. One round of questions max before decomposing — better to decompose on partial info and let the user correct than to interview exhaustively.

## Decomposition method

Work through these stages in order. Do not skip ahead to emitting JSON.

### 1. Enumerate subtasks

List every distinct piece of work the task implies. Brainstorm wide first; correctness comes from not missing pieces, not from premature tidiness.

### 2. Make each node atomic

Apply the **atomicity test** to every candidate node:

> A single subagent, given only this node's prompt and the declared inputs from its dependencies, can complete it end-to-end without further decomposition and without reading your conversation history.

If the answer is no, the node is too coarse — split it. Common split signals:

- The prompt contains "and then" or "next" — that's two nodes.
- The prompt needs context you'd have to inline from the parent task — fold that context into the node prompt as a self-contained block, or add a dep that produces it.
- The node touches two unrelated files/concepts with no shared reason to be coupled — split by concern.
- The node has a verify step that's substantial — split into a do-node and a verify-node with a dep edge.

Conversely, collapse nodes that are too fine:

- A node whose entire output is one line that another node immediately consumes — fold it into the consumer unless it's reused by ≥2 nodes (then it's a shared dep, keep it).
- Two nodes that always run sequentially with no branching and no shared consumer — merge into one.

### 3. Build the strict DAG

For each node, list the ids of nodes whose outputs it consumes. Rules:

- **Strict DAG only.** No cycles. If you find a cycle, the decomposition is wrong — rework it, don't paper over it.
- **Edges mean data dependency, not ordering preference.** Add an edge only when node B literally cannot start without node A's output. "It would be nice to do A first" is not a dependency.
- **Empty `deps` = ready at time zero.** Maximize these. If every node depends on the previous one, you've written a list, not a graph — reconsider whether the deps are real or just sequencing bias.
- **No hidden deps.** If a node reads a file another node writes, that's a dep. If a node assumes a decision another node makes, that's a dep. Hidden deps cause parallel races; surface them all.
- **Fan-out warning.** If a single node has >8 direct dependents, flag it as a bottleneck in the plan summary. Don't refuse, but make the bottleneck visible.

### 4. Verify the graph

Before emitting, self-check:

- Walk every node: does its prompt + declared inputs pass the atomicity test? If not, fix.
- Topologically sort mentally: what runs at wave 0, wave 1, ...? Is the critical path shorter than a naive linear plan? If not, the decomposition added no parallelism — say so honestly in the plan summary rather than pretending.
- Are there nodes with no downstream consumers and no terminal output? They're dead — cut them.
- Any cycle? Rework.

## Output format

Do not hand-write JSON. Use the bundled script `scripts/graph.py` — it backs the plan with a SQLite DB, validates each node as you add it, computes the `summary` (wave count, critical path, bottlenecks) deterministically, and emits both JSON and Mermaid in one call. This avoids JSON quoting/escaping errors on multi-line prompts and catches duplicate ids, dangling deps, and cycles at insert time rather than after a giant emit.

### Workflow

```bash
# 1. set plan metadata (task required; model/skills only if the user named them)
python scripts/graph.py init --task "<one-sentence done-when-true>" \
  [--granularity single-subagent-call] [--model fast] [--skills ponytail,tdd]

# 2. add nodes one at a time, in dependency order (deps must already exist)
python scripts/graph.py add-node --id read-spec --name "Extract schema" \
  --prompt "<terse self-contained prompt>" \
  --verify "<objective check: command, test, or diff>" \
  --outputs extracted.md \
  [--deps read-spec] [--inputs read-spec:extracted.md] \
  [--model strong] [--skills tdd]

# 3. validate the whole plan (cycle, dangling refs, input/dep alignment, dead outputs, prompt style, verify objectivity)
python scripts/graph.py validate

# 4. export — refuses to write if validation fails; computes summary from the graph
python scripts/graph.py export --json .graph-decompose/plan.json [--mermaid .graph-decompose/plan.mmd]
```

The DB defaults to `./plan.db` (override with `--db`) — put it in `/tmp/` (e.g. `/tmp/graph-decompose-<slug>.db`); it is scratch state, deleted after export. The exported `plan.json` + `plan.mmd` are the deliverables — default them to `.graph-decompose/` at the repo root (a hidden dir keeps the tree clean) unless the user names a path.

### Field rules (enforced by the script)

| Field | Constraint |
|---|---|
| `id` | Short, stable, kebab/snake-safe (`n1`, `read-spec`); unique. |
| `model` | Optional, free-form (id or tier); echo verbatim; node > top-level > harness default. Omit if user never mentioned models. |
| `skills` | Optional, comma-separated skill names; echo verbatim; node > top-level > none. Omit if never mentioned. |
| `prompt` | Self-contained and terse: no "see above"/"as discussed"/"you are a"/"please"/"your task is"/"per the task"/"previously", no restating the task; imperative, one instruction per line, inline only the context slice needed. 3 lines beats 10. |
| `deps` | Ids only; empty = ready at wave 0; must already exist (add deps before dependents). |
| `inputs` | `dep_id:artifact` per dep; must line up with `deps`. |
| `outputs` | Concrete artifact names downstream nodes reference; not vague. |
| `verify` | Objective check: command, test, diff, or structural assertion; no `review`, `looks good`, `ensure quality`, `looks reasonable`. |

Full schema with field-level constraints and all validation rules: `references/schema.md`.

### Mermaid

`export` writes the Mermaid alongside the JSON automatically. It uses `graph LR`, labels each node with `id` and short name, draws every dep edge, and styles wave-0 (ready-now) nodes with a `ready` class so parallelism is visible at a glance. You do not write Mermaid by hand.

## After exporting

Tell the user the path of the exported `plan.json` (and `plan.mmd`). Then point at the next step:

> Plan written to `.graph-decompose/plan.json` (+ `plan.mmd`). To execute it, invoke `graph-execute` and pass it the JSON path. To revise, edit nodes in the DB and re-export, or hand-edit the JSON.

Do not execute the plan. Do not spawn subagents. Do not run nodes. This skill's output is the plan files and nothing more.

## Hard rules

- Never hand-write the plan JSON. Always use `scripts/graph.py` (`init` → `add-node` per node → `validate` → `export`). The script enforces the schema and computes the summary.
- Always run `validate` before `export` (violation list to fix).
- Never execute the plan, never spawn subagents, never run nodes. Plan only.
- Never invent deps to force sequencing, never omit real deps to fake parallelism — the graph must reflect actual data flow (a list that pretends to be a graph is worse than no skill).
- Every node prompt is self-contained — no implicit context from the parent conversation; no preamble, restated task, or pleasantries. Inline the context slice; split "and then" prompts.
- If decomposition produced no real parallelism (linear chain), the script's `honest_parallelism` will say so — don't override it. Flag >8-direct-dependent bottlenecks honestly rather than calling it parallelism.
- Cycles are impossible by construction, but `validate` checks as a safety net. If you somehow create one, rework the decomposition.
- One round of input questions max before decomposing. Iteration happens via the user editing the DB and re-exporting.
- Never invent `model` or `skills` assignments the user didn't request. No mention → no field.

Anti-patterns (the above in one line each): list-as-graph (every node depends on the previous) — reconsider deps or admit linear; hidden dep (node reads a file another node wrote but doesn't declare it) — surface it; coarse node ("and then" / needs parent context) — split; fine node (one-line output consumed by exactly one other) — fold unless reused by ≥2 nodes; vague verify ("looks reasonable") — replace with a command, test, or structural check.

## Memory

`.memory/memory.json` → `graph-decompose`: default granularity and plan dir
(override for `.graph-decompose/`). Plans stay in `.graph-decompose/`; the DB
stays in `/tmp/`.

## Reference files (load on demand)

- Need the full JSON schema with field constraints and validation rules → `references/schema.md`
- Want worked examples of good vs bad decompositions (shown as `graph.py` calls + the resulting exported JSON) → `references/examples.md`

The plan JSON exported by `scripts/graph.py` is the input contract for `graph-execute`. Its schema is `references/schema.md` here; the executor consumes it as-is.
