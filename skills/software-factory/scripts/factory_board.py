#!/usr/bin/env python3
"""Task-board operations for the software-factory skill.

Dependency readiness, file conflicts, and status transitions are bookkeeping,
not judgment: a wrong read corrupts build order or collides two workers on
the same file. A script owns them; the coordinator keeps the judgment.

Usage:
  factory_board.py [tasks.md] list
  factory_board.py [tasks.md] next-ready
  factory_board.py [tasks.md] conflicts
  factory_board.py [tasks.md] mark <WI-id> <status>
"""

import sys
from pathlib import Path

STATUSES = {"pending", "in-progress", "blocked", "done", "failed"}
NO_DEPS = {"", "-", "—", "none", "None"}


def parse(path):
    items = {}
    lines = path.read_text().splitlines(keepends=True)
    for i, line in enumerate(lines):
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) >= 7 and cells[0].startswith("WI-"):
            deps = [] if cells[4] in NO_DEPS else [d.strip() for d in cells[4].split(",")]
            files = [] if cells[5] in NO_DEPS else [f.strip() for f in cells[5].split(",")]
            items[cells[0]] = {
                "item": cells[1], "profile": cells[2], "satisfies": cells[3],
                "deps": deps, "files": files, "status": cells[6], "line": i,
            }
    return items, lines


def ready(items):
    done = {k for k, v in items.items() if v["status"] == "done"}
    return {k: v for k, v in items.items()
            if v["status"] == "pending" and all(d in done for d in v["deps"])}


def main():
    args = sys.argv[1:]
    path = Path(".factory/tasks.md")
    if args and not args[0].startswith("mark") and args[0] not in (
            "list", "next-ready", "conflicts", "mark"):
        path = Path(args.pop(0))
    if not args:
        print(__doc__)
        return 1
    if not path.is_file():
        print(f"error: {path} not found — run factory_init.py first", file=sys.stderr)
        return 1

    items, lines = parse(path)
    if not items:
        print(f"error: no WI-* rows parsed in {path}", file=sys.stderr)
        return 1
    missing = {d for v in items.values() for d in v["deps"] if d not in items}
    if missing:
        print(f"warning: deps with no matching item: {sorted(missing)}", file=sys.stderr)

    cmd = args[0]

    if cmd == "list":
        for k, v in items.items():
            deps = ",".join(v["deps"]) or "-"
            print(f"{k}  [{v['status']:<11}] {v['item']}  (profile={v['profile']}, deps={deps})")
        return 0

    if cmd == "next-ready":
        r = ready(items)
        if not r:
            print("no ready items")
            return 0
        for k, v in r.items():
            print(f"{k}  {v['item']}  (profile={v['profile']}, files={', '.join(v['files'])})")
        return 0

    if cmd == "conflicts":
        r = ready(items)
        seen, found = {}, False
        for k, v in r.items():
            for f in v["files"]:
                if f in seen:
                    print(f"{seen[f]} and {k} both touch {f} — run sequentially")
                    found = True
                else:
                    seen[f] = k
        if not found:
            print("no file conflicts among ready items — safe to parallelize")
        return 1 if found else 0

    if cmd == "mark":
        if len(args) != 3:
            print("usage: factory_board.py [tasks.md] mark <WI-id> <status>", file=sys.stderr)
            return 1
        wid, status = args[1], args[2]
        if wid not in items:
            print(f"error: {wid} not in board (have: {', '.join(items)})", file=sys.stderr)
            return 1
        if status not in STATUSES:
            print(f"error: status must be one of {sorted(STATUSES)}", file=sys.stderr)
            return 1
        if status in ("in-progress", "done") and wid not in ready(items) \
                and items[wid]["status"] not in ("in-progress",):
            undone = [d for d in items[wid]["deps"] if items.get(d, {}).get("status") != "done"]
            if undone:
                print(f"error: {wid} can't be {status} — deps not done: {undone}", file=sys.stderr)
                return 1
        # rewrite only the status cell; strip outer pipes first so indexes
        # line up with parse()'s cell numbering
        cells = [c.strip() for c in
                 lines[items[wid]["line"]].strip().strip("|").split("|")]
        cells[6] = status
        lines[items[wid]["line"]] = "| " + " | ".join(cells) + " |\n"
        path.write_text("".join(lines))
        print(f"{wid} -> {status}")
        return 0

    print(f"error: unknown command {cmd!r}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
