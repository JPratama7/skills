---
name: todoers
version: 1.0.0
description: Manage a durable project TODO list in a YAML file (todo.yaml) on disk. Use whenever the user asks to add a todo, track tasks, create a task list, show/list todos, ask "what's next/what's ready/what's pending", mark something done/started/blocked, edit/remove tasks, validate a todo file, or manage task dependencies (depends_on, blocked by, waiting on, unblocked). Also trigger when the user mentions todo.yaml/todos.yaml/.todo.yaml, "todo list", "task tracker", "backlog", or wants agent-maintained TODOs that persist across sessions. Handles dependency-aware next-task selection and safe YAML mutations via a bundled POSIX shell script (not the harness session task list).
---

# YAML Todo List

Maintain a durable project todo list in a YAML file. Use the bundled script for every mutation, validation, and ready-task selection — never hand-edit YAML structure with `sed`/`awk`/ad-hoc line edits. The script owns the canonical format, so mutations stay consistent and dependency checks stay correct.

This skill manages a **YAML file on disk** (e.g. `./todo.yaml`). It is not the harness/session task list.

`TODO` below means `sh <this-skill-dir>/scripts/todo.sh`.

## File resolution

- `--file PATH` uses that file.
- Otherwise use the first existing file in CWD: `todo.yaml`, `todos.yaml`, `.todo.yaml`, `todo.yml`.
- Otherwise default to `./todo.yaml`.
- Confirm the path only when the target is genuinely ambiguous (multiple candidates or unclear intent); otherwise act.

## Commands

Run from the directory that owns the todo file, or pass `--file`.

```sh
# Create an empty list (fails if file already exists)
TODO init
TODO --file ./todo.yaml init

# Add tasks
TODO add --title "Define API contract" --priority high
TODO add --title "Implement endpoint" --priority medium --depends-on 1 --notes "Needs contract first"
TODO add --title "Wait for vendor key" --status blocked --blocked-reason "External credential"

# Inspect
TODO list                         # human-readable; shows deps and computed waits
TODO list --status pending
TODO list --ready                 # only tasks ready to start now
TODO list --blocked-deps          # pending tasks waiting on unfinished deps
TODO next                         # highest-priority ready task (or "No ready tasks.")
TODO show 2

# Mutate
TODO start 2                      # pending -> in_progress (refuses if deps unmet)
TODO start 2 --force              # override unmet-dep guard only when user insists
TODO done 2                       # mark done; clears blocked_reason
TODO block 3 --reason "Waiting on legal review"
TODO unblock 3                    # blocked -> pending; clears blocked_reason
TODO edit 2 --title "Implement v1 endpoint" --priority high --depends-on 1,4
TODO edit 2 --depends-on none     # clear dependencies
TODO edit 2 --notes "Split into smaller PR"
TODO remove 4                     # refuses if other tasks depend on it
TODO remove 4 --force             # remove anyway (only with explicit intent)

# Validate structure and dependency graph
TODO validate
```

## Dependency semantics

Dependencies are the reason to use this skill instead of a flat checklist.

- `depends_on` contains task IDs this task waits for (inline list like `[1, 2]`).
- **Ready** = `status` is `pending` AND every `depends_on` task is `done`.
- **Dependency-blocked is computed, not stored.** Show it as "waiting on #..." / computed blocked-by deps. Do not write `status: blocked` for unmet dependencies.
- `status: blocked` + `blocked_reason` is for **manual/external** blocks only (vendor, decision, access, etc.).
- `next` selects the highest-priority ready task. Priority order: `high` > `medium` > `low`. Tie: smallest ID.
- `start` refuses when the task is not ready because of unmet deps (use `--force` only when the user explicitly asks to override).
- `validate` catches: missing dependency IDs, self-dependencies, cycles, duplicate IDs, malformed fields, invalid status/priority, non-integer `depends_on` entries, and missing required fields.

## Workflow

1. **Resolve the file.** Locate the target todo file before acting.
2. **Read before write.** For context, run `TODO list`, `TODO next`, or `TODO show ID`; read the YAML directly only when inspecting without mutating.
3. **Mutate via script.** Use `TODO add/start/done/block/unblock/edit/remove` so IDs, dates, formatting, and validation stay canonical.
4. **Report the change.** After a mutation, print a concise summary: the changed task (ID, title, status) and the command-reported result. Mention the file path when it was ambiguous.
5. **Advance the queue.** When closing a task (`done`), run `TODO next` (or `list --ready`) and suggest newly unblocked ready tasks. When the user asks "what's next", answer from `TODO next`.
6. **Infer, don't interrogate.** When adding tasks, infer title/priority/dependencies from the user's request. Ask only when a required choice is genuinely ambiguous (which task is meant, which file to use, or conflicting dependency).
7. **Preserve fields.** Never silently drop known fields. Keep edits scoped; pass only the fields being changed. Prefer preserving unknown fields when feasible.

## Behavior rules

- Read before write; mutations update the `updated` date.
- Errors go to stderr / non-zero exit; surface them plainly and fix the input.
- Use the script for mutations, validation, and ready selection. Read YAML directly only for inspection.
- Never use shell-only `sed`/`awk` line edits for structured mutation.
- Keep answers short: changed task + next ready task when useful.

## v1 limits

- No subtasks, tags, due dates, assignees, recurring tasks, sync, or external trackers.
- No multiline YAML, anchors/aliases, or nested objects in task fields.
- Canonical YAML subset is owned by the script; expect normalization to the supported schema.

## Reference files (load on demand)

- Need the canonical YAML schema, field rules, or formatting details → `references/schema.md`
