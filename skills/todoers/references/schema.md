# todoers schema and CLI reference

This file is the compact reference for `skills/todoers`.

## Canonical YAML schema

```yaml
tasks:
  - id: 1
    title: "Define API contract"
    status: pending
    priority: medium
    depends_on: [2, 3]
    blocked_reason: ""
    notes: ""
    created: 2026-12-25
    updated: 2026-12-25
  - id: 2
    title: "Confirm auth provider"
    status: blocked
    priority: high
    depends_on: []
    blocked_reason: "Waiting for vendor credentials"
    notes: "Owner: platform"
    created: 2026-12-25
    updated: 2026-12-26
  - id: 3
    title: "Ship endpoint"
    status: pending
    priority: high
    depends_on: [1, 2]
    blocked_reason: ""
    notes: ""
    created: 2026-12-25
    updated: 2026-12-25
```

Top-level is `tasks:` with task blocks, or empty (`tasks: []` / no items).

## Field definitions

| Field | Type | Allowed / default | Notes |
|---|---|---|---|
| `id` | int | positive integer, unique | Stable. `add` uses max existing + 1; IDs are never reused. |
| `title` | string | required, double-quoted single line | Escape `\`, `"`, newlines as `\n`. |
| `status` | enum | `pending` \| `in_progress` \| `done` \| `blocked` | Default on add: `pending` (unless explicitly set). |
| `priority` | enum | `low` \| `medium` \| `high` | Default: `medium`. |
| `depends_on` | list[int] | inline list, e.g. `[]`, `[1, 2]` | Task IDs this task waits for. No nested lists. |
| `blocked_reason` | string | double-quoted single line, default `""` | Used for manual/external block (`status: blocked`). |
| `notes` | string | double-quoted single line, default `""` | Freeform short note. |
| `created` | date | `YYYY-MM-DD` | Set on add. |
| `updated` | date | `YYYY-MM-DD` | Set/updated on mutations. |

## Dependency semantics

- `depends_on` lists task IDs that must be `done` before this task is ready.
- **Ready** = `status` is `pending` AND every `depends_on` task is `done`.
- **Dependency-blocked is computed, not stored.** Display as waiting on unmet IDs, e.g. `waiting on #1, #3`.
- **`status: blocked` is manual/external.** It uses `blocked_reason`; it is distinct from computed dependency waiting.
- **`next` selection:** highest-priority ready task. Priority order: `high` > `medium` > `low`. Tie: smallest `id`.
- **`start`:** sets `in_progress`. Refuse if task is not ready because of unmet deps (clear message). `--force` may override only when explicitly supported by the CLI; prefer refusal.
- **`done`:** explicit status change is allowed even if deps are unmet (not typical). `next` still ignores tasks with unmet deps.
- **`remove`:** warn/error if other tasks depend on the ID unless `--force`.
- **Validation errors (non-zero):** missing dependency IDs, self-dependency, dependency cycles, duplicate IDs, malformed fields, invalid status/priority, `depends_on` containing non-ints/non-inline-list, missing required fields.

## Canonical formatting rules (shell-parseable)

The script owns canonical format. Mutations should emit normalized YAML:

- Top-level: `tasks:` followed by task blocks, or `tasks: []`.
- Each task starts with `- id: <int>`.
- Fixed field order: `id`, `title`, `status`, `priority`, `depends_on`, `blocked_reason`, `notes`, `created`, `updated`.
- 2-space indentation for fields inside a task block (`  - id:` / `    title:`).
- `depends_on` is an inline YAML list only: `depends_on: []` or `depends_on: [1, 2]`.
- `title`, `blocked_reason`, `notes` are double-quoted single-line scalars. Escape backslash as `\\`, quote as `\"`, newline as `\n`.
- Dates are `YYYY-MM-DD`.
- No multiline YAML, anchors/aliases, nested objects, or subtasks.
- Unknown scalar fields: preserve when feasible as `key: value` lines after known fields; otherwise document/normalize to canonical fields. Never silently drop known fields.

## CLI reference

```text
todo.sh [--file PATH] <command> [args]
```

| Command | Usage | Behavior |
|---|---|---|
| `init` | `todo.sh init` | Create file with `tasks: []` if missing. Fail if it exists (unless `--force` is supported). |
| `add` | `add --title TEXT [--priority low\|medium\|high] [--depends-on 1,2] [--notes TEXT] [--blocked-reason TEXT] [--status pending\|in_progress\|done\|blocked]` | Adds task with next ID. Prints created task id/title. |
| `list` | `list [--status STATUS] [--ready] [--blocked-deps]` | Human-readable list. Shows deps and computed dependency blockers. |
| `next` | `next` | Prints next ready task (high > medium > low, then smallest id). |
| `show` | `show ID` | Prints task details. |
| `start` | `start ID [--force]` | Sets `in_progress`. Refuses on unmet deps unless forced. |
| `done` | `done ID` | Sets `done`; clears `blocked_reason` unless explicitly kept. |
| `block` | `block ID --reason TEXT` | Sets `blocked` with manual reason. |
| `unblock` | `unblock ID` | Sets `pending`; clears `blocked_reason`. |
| `edit` | `edit ID [--title TEXT] [--priority P] [--depends-on 1,2\|none] [--notes TEXT] [--blocked-reason TEXT] [--status S]` | Updates only named fields; bumps `updated`. |
| `remove` | `remove ID [--force]` | Removes task. Errors/warns if dependents exist unless forced. |
| `validate` | `validate` | Checks schema/refs/cycles; prints `OK` on success. |

## Exit behavior / errors

- Exit `0` on success. Mutations print a concise change summary.
- `validate` prints `OK` on success.
- `next` exits `0` and prints `No ready tasks.` when nothing is ready.
- Invalid input, missing file (when required), malformed YAML/schema, bad IDs/refs/cycles, or refused unsafe operations: print error to stderr and exit non-zero.
- Read before write. Mutations update `updated`. Never silently drop known fields.

## Manual edit note

Humans may edit the YAML directly, but keep the canonical format above so shell parsing stays reliable. After any manual edit, run:

```sh
todo.sh [--file PATH] validate
```

Fix reported errors before relying on `next`, `list --ready`, or scripted mutations.