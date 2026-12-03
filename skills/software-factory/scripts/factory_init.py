#!/usr/bin/env python3
"""Scaffold a .factory/ directory for the software-factory skill.

Creates the artifact skeletons every stage fills in. Idempotent: existing
files are never overwritten, so it's safe to re-run or to adopt partway
through a build.

Usage: python factory_init.py [target-dir]   (default: current directory)
"""

import sys
from pathlib import Path

SKELETONS = {
    "spec.json": """{
  "schema_version": 1,
  "project": "<project name>",
  "goal": "<one sentence: what is true when this build is done>",
  "actors": [],
  "capabilities": [],
  "inputs": [],
  "outputs": [],
  "constraints": [],
  "non_goals": [],
  "definition_of_done": [],
  "open_questions": [],
  "assumptions": [],
  "approval": {
    "status": "draft",
    "approved_at": null,
    "content_hash": null
  }
}
""",
    "requirements.md": """# Requirements — <project name>
Goal: <one sentence: what is true when this build is done>

## Context

## Functional requirements

## Nonfunctional requirements

## Out of scope

## Assumptions
""",
    "design.md": """# Design — <project name>
Implements: .factory/requirements.md

## Architecture

## Interfaces

## Data model

## Error handling

## File plan

## Decisions
""",
    "tasks.md": """# Task board — <project name>

| ID | Item | Profile | Satisfies | Depends on | Files | Status |
|----|------|---------|-----------|------------|-------|--------|
""",
    "test-report.md": """# Test report — <project name>
Verdict: PENDING

## Acceptance results

## NFR results

## Unit suite

## Manual checks

## Known issues
""",
}

DIRS = ["briefs", "reports", "acceptance"]


def main() -> int:
    target = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    if not target.is_dir():
        print(f"error: {target} is not a directory", file=sys.stderr)
        return 1

    factory = target / ".factory"
    factory.mkdir(exist_ok=True)

    created, skipped = [], []
    for name, content in SKELETONS.items():
        path = factory / name
        if path.exists():
            skipped.append(str(path))
        else:
            path.write_text(content)
            created.append(str(path))

    for d in DIRS:
        (factory / d).mkdir(exist_ok=True)

    for p in created:
        print(f"created  {p}")
    for p in skipped:
        print(f"exists   {p}")
    print(f"dirs     {factory}/briefs  {factory}/reports  {factory}/acceptance")
    return 0


if __name__ == "__main__":
    sys.exit(main())
