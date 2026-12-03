#!/usr/bin/env python3
"""Machine-readable spec operations for the software-factory skill.

Spec validation, approval stamping, rendering, and requirements coverage are
bookkeeping, not judgment. A script owns them so the coordinator cannot mistake
an inferred statement for approved user intent or lose a requirement trace.

Usage:
  factory_spec.py [spec.json] validate
  factory_spec.py [spec.json] render
  factory_spec.py [spec.json] approve
  factory_spec.py [spec.json] revise
  factory_spec.py [spec.json] coverage [requirements.md]
"""

import copy
import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

SOURCES = {"user", "inferred"}
PRIORITIES = {"must", "should", "could"}
KINDS = {"hard", "soft"}
CATEGORIES = {
    "technical", "performance", "security", "reliability", "usability",
    "scalability", "maintainability", "compatibility", "compliance",
    "budget", "other",
}

TOP_KEYS = {
    "schema_version", "project", "goal", "actors", "capabilities", "inputs",
    "outputs", "constraints", "non_goals", "definition_of_done",
    "open_questions", "assumptions", "approval",
}

LIST_SCHEMAS = {
    "actors": ("ACT", {"id", "statement", "source"}),
    "capabilities": ("CAP", {"id", "statement", "priority", "source"}),
    "inputs": ("IN", {"id", "statement", "source"}),
    "outputs": ("OUT", {"id", "statement", "source"}),
    "constraints": ("CON", {"id", "statement", "kind", "category", "source"}),
    "non_goals": ("NG", {"id", "statement", "source"}),
    "definition_of_done": ("DOD", {"id", "statement", "source"}),
    "open_questions": ("Q", {"id", "question", "recommended_answer", "blocking"}),
    "assumptions": ("A", {"id", "statement", "impact"}),
}

APPROVAL_KEYS = {"status", "approved_at", "content_hash"}
ID_RE = re.compile(r"^(ACT|CAP|CON|IN|OUT|NG|DOD|Q|A)-\d+$")
REF_RE = re.compile(r"\b(?:ACT|CAP|CON|IN|OUT|NG|DOD|Q|A)-\d+\b")
SPEC_REFS_LINE_RE = re.compile(r"\bspec\s+refs\b", re.IGNORECASE)
REQ_HEADING_RE = re.compile(r"^###\s+(?:FR|NFR)-\d+\b", re.MULTILINE)
ANY_HEADING_RE = re.compile(r"^#{2,3}\s", re.MULTILINE)
HEX64_RE = re.compile(r"^[0-9a-f]{64}$")


def content_hash(spec):
    """Hash the spec content independent of its approval metadata."""
    payload = copy.deepcopy(spec)
    payload.pop("approval", None)
    encoded = json.dumps(
        payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False
    ).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def _is_nonempty_string(value):
    return isinstance(value, str) and bool(value.strip())


def _validate_entries(spec, errors):
    for list_name, (prefix, required_keys) in LIST_SCHEMAS.items():
        entries = spec.get(list_name)
        if not isinstance(entries, list):
            errors.append(f"{list_name}: must be a list")
            continue

        seen = set()
        for index, entry in enumerate(entries, 1):
            label = f"{list_name}[{index}]"
            if not isinstance(entry, dict):
                errors.append(f"{label}: must be an object")
                continue

            keys = set(entry)
            missing = required_keys - keys
            extra = keys - required_keys
            if missing:
                errors.append(f"{label}: missing keys: {', '.join(sorted(missing))}")
            if extra:
                errors.append(f"{label}: unexpected keys: {', '.join(sorted(extra))}")

            entry_id = entry.get("id")
            if not _is_nonempty_string(entry_id) or not ID_RE.match(entry_id):
                errors.append(f"{label}: id must look like {prefix}-N")
            elif not entry_id.startswith(prefix + "-"):
                errors.append(f"{label}: id {entry_id} must use prefix {prefix}-")
            elif entry_id in seen:
                errors.append(f"{label}: duplicate id {entry_id}")
            else:
                seen.add(entry_id)

            if "statement" in required_keys and not _is_nonempty_string(entry.get("statement")):
                errors.append(f"{label}: statement must be a non-empty string")
            if "impact" in required_keys and not _is_nonempty_string(entry.get("impact")):
                errors.append(f"{label}: impact must be a non-empty string")
            if "question" in required_keys and not _is_nonempty_string(entry.get("question")):
                errors.append(f"{label}: question must be a non-empty string")
            if "recommended_answer" in required_keys and not _is_nonempty_string(
                entry.get("recommended_answer")
            ):
                errors.append(f"{label}: recommended_answer must be a non-empty string")
            if "blocking" in required_keys and not isinstance(entry.get("blocking"), bool):
                errors.append(f"{label}: blocking must be true or false")

            if "source" in required_keys and entry.get("source") not in SOURCES:
                errors.append(f"{label}: source must be one of {sorted(SOURCES)}")
            if "priority" in required_keys and entry.get("priority") not in PRIORITIES:
                errors.append(f"{label}: priority must be one of {sorted(PRIORITIES)}")
            if "kind" in required_keys and entry.get("kind") not in KINDS:
                errors.append(f"{label}: kind must be one of {sorted(KINDS)}")
            if "category" in required_keys and entry.get("category") not in CATEGORIES:
                errors.append(f"{label}: category must be one of {sorted(CATEGORIES)}")


def validate_spec(spec, check_approval=True):
    """Return a list of validation errors; empty means valid."""
    errors = []
    if not isinstance(spec, dict):
        return ["spec must be a JSON object"]

    keys = set(spec)
    missing = TOP_KEYS - keys
    extra = keys - TOP_KEYS
    if missing:
        errors.append(f"missing top-level keys: {', '.join(sorted(missing))}")
    if extra:
        errors.append(f"unexpected top-level keys: {', '.join(sorted(extra))}")

    if spec.get("schema_version") != 1 or isinstance(spec.get("schema_version"), bool):
        errors.append("schema_version: must be the number 1")
    if not _is_nonempty_string(spec.get("project")):
        errors.append("project: must be a non-empty string")
    if not _is_nonempty_string(spec.get("goal")):
        errors.append("goal: must be a non-empty string")

    _validate_entries(spec, errors)

    if isinstance(spec.get("capabilities"), list) and not spec["capabilities"]:
        errors.append("capabilities: must contain at least one capability")
    if isinstance(spec.get("definition_of_done"), list) and not spec["definition_of_done"]:
        errors.append("definition_of_done: must contain at least one done criterion")

    approval = spec.get("approval")
    if not isinstance(approval, dict):
        errors.append("approval: must be an object")
    else:
        keys = set(approval)
        missing = APPROVAL_KEYS - keys
        extra = keys - APPROVAL_KEYS
        if missing:
            errors.append(f"approval: missing keys: {', '.join(sorted(missing))}")
        if extra:
            errors.append(f"approval: unexpected keys: {', '.join(sorted(extra))}")
        if approval.get("status") not in {"draft", "approved"}:
            errors.append("approval.status: must be draft or approved")
        approved_at = approval.get("approved_at")
        if approved_at is not None:
            if not isinstance(approved_at, str):
                errors.append("approval.approved_at: must be null or an ISO timestamp string")
            else:
                try:
                    datetime.fromisoformat(approved_at.replace("Z", "+00:00"))
                except ValueError:
                    errors.append("approval.approved_at: must be a valid ISO timestamp")
        stored_hash = approval.get("content_hash")
        if stored_hash is not None and not (
            isinstance(stored_hash, str) and HEX64_RE.match(stored_hash)
        ):
            errors.append("approval.content_hash: must be null or a lowercase sha256 hex string")

        if check_approval and approval.get("status") == "approved" and not errors:
            if not approved_at:
                errors.append("approval: approved spec requires approved_at")
            if not stored_hash:
                errors.append("approval: approved spec requires content_hash")
            elif stored_hash != content_hash(spec):
                errors.append(
                    "approval: content changed after approval; return to draft and re-approve"
                )
            blocking = [
                q.get("id", "?") for q in spec.get("open_questions", [])
                if isinstance(q, dict) and q.get("blocking") is True
            ]
            if blocking:
                errors.append(
                    "approval: blocking open questions must be resolved before approval: "
                    + ", ".join(blocking)
                )

    return errors


def load_spec(path):
    try:
        return json.loads(path.read_text()), None
    except FileNotFoundError:
        return None, f"{path} not found — run factory_init.py first"
    except json.JSONDecodeError as exc:
        return None, f"{path} is not valid JSON: {exc}"


def print_errors(errors):
    for error in errors:
        print(f"error: {error}", file=sys.stderr)


def validate_file(path, check_approval=True):
    spec, load_error = load_spec(path)
    if load_error:
        return None, [load_error]
    return spec, validate_spec(spec, check_approval=check_approval)


def render(spec):
    lines = [
        f"# Spec declaration — {spec['project']}",
        f"Goal: {spec['goal']}",
        f"Approval: {spec['approval']['status']}",
        "",
    ]

    def section(title, entries, annotate=None):
        lines.append(f"## {title}")
        if not entries:
            lines.append("- none")
        for entry in entries:
            suffix = annotate(entry) if annotate else ""
            text = entry.get("statement", entry.get("question", ""))
            lines.append(f"- {entry['id']}: {text}{suffix}")
        lines.append("")

    def sourced(entry):
        return f" [{entry['source']}]"

    section("Actors", spec["actors"], sourced)
    section(
        "Capabilities",
        spec["capabilities"],
        lambda entry: f" [{entry['source']}; priority: {entry['priority']}]",
    )
    section("Inputs", spec["inputs"], sourced)
    section("Outputs", spec["outputs"], sourced)
    section(
        "Constraints",
        spec["constraints"],
        lambda entry: (
            f" [{entry['source']}; {entry['kind']}; category: {entry['category']}]"
        ),
    )
    section("Non-goals", spec["non_goals"], sourced)
    section("Definition of done", spec["definition_of_done"], sourced)

    lines.append("## Open questions")
    if not spec["open_questions"]:
        lines.append("- none")
    for question in spec["open_questions"]:
        blocking = "blocking" if question["blocking"] else "non-blocking"
        lines.append(
            f"- {question['id']} ({blocking}): {question['question']} "
            f"— recommended: {question['recommended_answer']}"
        )
    lines.append("")

    lines.append("## Assumptions")
    if not spec["assumptions"]:
        lines.append("- none")
    for assumption in spec["assumptions"]:
        lines.append(
            f"- {assumption['id']}: {assumption['statement']} "
            f"— impact: {assumption['impact']}"
        )
    lines.append("")
    return "\n".join(lines)


def spec_ids(spec):
    ids = set()
    for list_name in LIST_SCHEMAS:
        for entry in spec.get(list_name, []):
            if isinstance(entry, dict) and isinstance(entry.get("id"), str):
                ids.add(entry["id"])
    return ids


def parse_args(argv):
    args = list(argv)
    path = Path(".factory/spec.json")
    if args and args[0] not in {"validate", "render", "approve", "revise", "coverage"}:
        path = Path(args.pop(0))
    if not args:
        print(__doc__)
        return None, None, 1
    return path, args, 0


def cmd_validate(path):
    _, errors = validate_file(path)
    if errors:
        print_errors(errors)
        return 1
    print(f"{path}: valid")
    return 0


def cmd_render(path):
    spec, errors = validate_file(path)
    if errors:
        print_errors(errors)
        return 1
    print(render(spec))
    return 0


def cmd_approve(path):
    spec, errors = validate_file(path, check_approval=False)
    if errors:
        print_errors(errors)
        return 1
    blocking = [
        q["id"] for q in spec["open_questions"] if q.get("blocking") is True
    ]
    if blocking:
        print(
            "error: blocking open questions must be resolved before approval: "
            + ", ".join(blocking),
            file=sys.stderr,
        )
        return 1

    approved_at = datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")
    spec["approval"] = {
        "status": "approved",
        "approved_at": approved_at,
        "content_hash": content_hash(spec),
    }
    path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n")
    print(f"{path}: approved at {approved_at}")
    return 0


def cmd_revise(path):
    spec, errors = validate_file(path, check_approval=False)
    if errors:
        print_errors(errors)
        return 1
    spec["approval"] = {"status": "draft", "approved_at": None, "content_hash": None}
    path.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n")
    print(f"{path}: approval reset to draft")
    return 0


def cmd_coverage(path, args):
    req_path = Path(args[1]) if len(args) > 1 else Path(".factory/requirements.md")
    spec, errors = validate_file(path)
    if errors:
        print_errors(errors)
        return 1
    if spec["approval"]["status"] != "approved":
        print(
            f"error: {path} is not approved — requirements must derive from an approved spec",
            file=sys.stderr,
        )
        return 1
    if not req_path.is_file():
        print(f"error: {req_path} not found", file=sys.stderr)
        return 1

    text = req_path.read_text()
    refs = set()
    for line in text.splitlines():
        if SPEC_REFS_LINE_RE.search(line):
            refs.update(REF_RE.findall(line))

    coverage_errors = []
    headings = list(REQ_HEADING_RE.finditer(text))
    for heading in headings:
        rest = text[heading.end():]
        next_heading = ANY_HEADING_RE.search(rest)
        section = rest[:next_heading.start()] if next_heading else rest
        if not SPEC_REFS_LINE_RE.search(section):
            coverage_errors.append(f"{req_path}: {heading.group(0)} has no Spec refs line")

    valid_ids = spec_ids(spec)
    unknown = sorted(refs - valid_ids)
    if unknown:
        coverage_errors.append(f"{req_path}: unknown spec refs: {', '.join(unknown)}")

    required = {
        entry["id"] for entry in spec["capabilities"]
    } | {
        entry["id"] for entry in spec["constraints"] if entry["kind"] == "hard"
    } | {
        entry["id"] for entry in spec["definition_of_done"]
    }
    missing = sorted(required - refs)
    if missing:
        coverage_errors.append(
            f"{req_path}: required spec ids not referenced: {', '.join(missing)}"
        )

    if coverage_errors:
        print_errors(coverage_errors)
        return 1

    print(
        "coverage ok: "
        f"{len(spec['capabilities'])} capabilities, "
        f"{sum(1 for c in spec['constraints'] if c['kind'] == 'hard')} hard constraints, "
        f"{len(spec['definition_of_done'])} done criteria referenced"
    )
    return 0


def main():
    path, args, parse_status = parse_args(sys.argv[1:])
    if parse_status:
        return parse_status

    command = args[0]
    if command == "validate":
        return cmd_validate(path)
    if command == "render":
        return cmd_render(path)
    if command == "approve":
        return cmd_approve(path)
    if command == "revise":
        return cmd_revise(path)
    if command == "coverage":
        return cmd_coverage(path, args)

    print(f"error: unknown command {command!r}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
