#!/usr/bin/env bash
# Pre-commit hook: validate all skills under skills/.
# Primary path is the pre-commit framework (.pre-commit-config.yaml);
# this script is a manual fallback: ./scripts/pre-commit.sh, or
# ln -sf ../../scripts/pre-commit.sh .git/hooks/pre-commit
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
exec python3 scripts/validate_skills.py
