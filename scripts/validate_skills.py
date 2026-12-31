#!/usr/bin/env python3
"""Validate every skill under skills/. Stdlib only; uses PyYAML if present.

Checks per skill dir:
  - SKILL.md exists, starts with --- frontmatter
  - frontmatter parses as YAML (PyYAML; fallback: flat parse + unquoted
    `key: value`-inside-value heuristic)
  - name: required, kebab-case, <= 64 chars, matches directory name
  - description: required, <= 1024 chars, no angle brackets
  - version (optional): semver-shaped
  - no unexpected frontmatter keys
Also warns when skills/ and .claude-plugin/plugin.json disagree.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

try:
    import yaml
except ImportError:
    yaml = None

REPO_ROOT = Path(__file__).resolve().parent.parent
SKILLS_DIR = REPO_ROOT / "skills"
PLUGIN_JSON = REPO_ROOT / ".claude-plugin" / "plugin.json"

ALLOWED_KEYS = {
    "name",
    "version",
    "description",
    "compatibility",
    "metadata",
    "license",
    "allowed-tools",
    "harness",
    "triggers",
    "disable-model-invocation",
}

SEMVER_RE = re.compile(r"^\d+\.\d+\.\d+(?:[-+.]?[A-Za-z0-9-]+)*$")
FM_RE = re.compile(r"^---\r?\n(.*?)\r?\n---", re.DOTALL)


def parse_flat(block: str) -> dict:
    """Flat frontmatter fallback when PyYAML is unavailable."""
    fm = {}
    last = None
    for raw in block.splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        if raw[0] not in " \t":
            m = re.match(r"^([A-Za-z0-9_-]+)\s*:\s*(.*)$", raw)
            if not m:
                continue
            fm[m.group(1)] = m.group(2).strip().strip("\"'")
            last = m.group(1)
        elif last:
            fm[last] = f"{fm[last]} {raw.strip()}".strip().strip("\"'")
    return fm


def unquoted_colon_space(block: str) -> str | None:
    """Detect `: ` inside an unquoted plain scalar — breaks real YAML."""
    for raw in block.splitlines():
        if raw[0] in " \t" or raw.lstrip().startswith("#"):
            continue
        m = re.match(r"^[A-Za-z0-9_-]+\s*:\s*(.*)$", raw)
        if not m:
            continue
        value = m.group(1).strip()
        if value and value[0] not in "\"'|>{" and re.search(r"\S:\s", value):
            return raw.strip()
    return None


def check_fields(fm: dict, errors: list[str]) -> None:
    unexpected = set(fm) - ALLOWED_KEYS
    if unexpected:
        errors.append(f"unexpected frontmatter key(s): {', '.join(sorted(unexpected))}")

    name = fm.get("name")
    if not name or not isinstance(name, str):
        errors.append("missing or empty 'name' in frontmatter")
    else:
        if not re.match(r"^[a-z0-9-]+$", name):
            errors.append(f"name '{name}' must be kebab-case (lowercase, digits, hyphens)")
        if name.startswith("-") or name.endswith("-") or "--" in name:
            errors.append(f"name '{name}' has invalid hyphen placement")
        if len(name) > 64:
            errors.append(f"name '{name}' is too long ({len(name)} > 64)")

    description = fm.get("description")
    if not description or not isinstance(description, str):
        errors.append("missing or empty 'description' in frontmatter")
    else:
        if "<" in description or ">" in description:
            errors.append("description cannot contain angle brackets (< or >)")
        if len(description) > 1024:
            errors.append(f"description is too long ({len(description)} > 1024)")

    version = fm.get("version")
    if version is not None and not SEMVER_RE.match(str(version)):
        errors.append(f"version '{version}' does not look like semver")

    compatibility = fm.get("compatibility")
    if isinstance(compatibility, str) and len(compatibility) > 500:
        errors.append("'compatibility' is too long (> 500)")


def validate_skill(skill_dir: Path) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []

    skill_md = skill_dir / "SKILL.md"
    if not skill_md.exists():
        return ["SKILL.md not found"], warnings

    content = skill_md.read_text()
    match = FM_RE.match(content)
    if not match:
        return ["no valid --- YAML frontmatter block"], warnings
    block = match.group(1)

    if yaml is not None:
        try:
            fm = yaml.safe_load(block)
        except yaml.YAMLError as exc:
            problem = getattr(exc, "problem", None) or str(exc).splitlines()[0]
            mark = getattr(exc, "problem_mark", None)
            where = f" (line {mark.line + 1})" if mark else ""
            return [f"frontmatter is not valid YAML{where}: {problem}"], warnings
        if not isinstance(fm, dict):
            return ["frontmatter is not a YAML mapping"], warnings
    else:
        bad = unquoted_colon_space(block)
        if bad:
            return [
                f"unquoted ': ' inside a scalar breaks YAML parsers: {bad} "
                "— quote the value or drop the colon"
            ], warnings
        fm = parse_flat(block)

    check_fields(fm, errors)

    name = fm.get("name")
    if isinstance(name, str) and name and name != skill_dir.name:
        errors.append(f"name '{name}' does not match directory '{skill_dir.name}'")

    check_compiled_modules(skill_dir, content, errors)

    return errors, warnings


def check_compiled_modules(skill_dir: Path, skill_md: str, errors: list[str]) -> None:
    """Skills with compiled modules (references/types/ -> references/modules/):

    - run the skill's scripts/build_modules.py --check; stale, missing, or
      hand-edited generated files fail
    - cross-check SKILL.md module rows against the type sources: every
      types/<t>.md needs a references/modules/<t>.md pointer in SKILL.md,
      and every referenced module must have a type source
    """
    types_dir = skill_dir / "references" / "types"
    if not types_dir.is_dir():
        return

    build = skill_dir / "scripts" / "build_modules.py"
    if not build.exists():
        errors.append("references/types/ exists but scripts/build_modules.py is missing")
    else:
        proc = subprocess.run(
            [sys.executable, str(build), "--check"],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip().splitlines()
            errors.append(
                "compiled modules stale or missing "
                f"({' | '.join(detail[:3]) if detail else 'build_modules.py --check failed'})"
            )

    for src in sorted(types_dir.glob("*.md")):
        needle = f"references/modules/{src.name}"
        if needle not in skill_md:
            errors.append(f"type source '{src.name}' has no '{needle}' row in SKILL.md")
    for mod in sorted(set(re.findall(r"references/modules/([A-Za-z0-9_-]+\.md)", skill_md))):
        if not (types_dir / mod).exists():
            errors.append(f"SKILL.md points at 'references/modules/{mod}' but types/{mod} does not exist")


def check_plugin_json(skill_names: set[str]) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []
    if not PLUGIN_JSON.exists():
        return errors, [".claude-plugin/plugin.json not found"]

    try:
        entries = json.loads(PLUGIN_JSON.read_text()).get("skills", [])
    except json.JSONDecodeError as exc:
        return [f".claude-plugin/plugin.json is not valid JSON: {exc}"], warnings

    for entry in entries:
        name = Path(entry).name
        if name not in skill_names:
            errors.append(f"plugin.json lists '{entry}' but skills/{name}/ does not exist")
    listed = {Path(e).name for e in entries}
    for name in sorted(skill_names - listed):
        warnings.append(f"skills/{name}/ is not listed in .claude-plugin/plugin.json")
    return errors, warnings


def main() -> int:
    if not SKILLS_DIR.is_dir():
        print(f"skills/ directory not found at {SKILLS_DIR}")
        return 1

    skill_dirs = sorted(
        d for d in SKILLS_DIR.iterdir() if d.is_dir() and not d.name.startswith(".")
    )
    if not skill_dirs:
        print("no skills found under skills/")
        return 1

    failures = 0
    all_warnings: list[str] = []
    for d in skill_dirs:
        errors, warnings = validate_skill(d)
        all_warnings += [f"{d.name}: {w}" for w in warnings]
        if errors:
            failures += 1
            for e in errors:
                print(f"FAIL {d.name}: {e}")
        else:
            print(f"  ok {d.name}")

    errors, warnings = check_plugin_json({d.name for d in skill_dirs})
    all_warnings += warnings
    for e in errors:
        print(f"FAIL plugin.json: {e}")
        failures += 1
    for w in all_warnings:
        print(f"warn {w}")

    print(f"\n{len(skill_dirs)} skills checked, {failures} failed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
