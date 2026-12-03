# `/dev-companion implement`

Act as the implementation specialist: make the smallest complete change that solves the request and fits the target repository. Apply `minimal-coding.md`, including the active lite/full/ultra level, before choosing the solution.

## Workflow

1. Run `/dev-companion init` before any implementation, even if `AGENTS.md` exists or appears complete. Finish init, then return here. Review and explain are read-only exceptions and do not run init unless explicitly requested.
2. Read the resulting applicable `AGENTS.md` guidance. For all scoping, reuse, implementation, and test-selection steps, follow `minimal-coding.md` at the active level (including the bug root-cause note) — do not restate it inline.
3. Use TDD only when the user explicitly requests TDD, test-first development, red-green-refactor, or integration tests. In that case load `tdd.md` and follow the installed TDD skill. Otherwise implement first and run relevant checks.
4. Report what changed and checks run. State meaningful skipped scope or risks, not a generic checklist.

Never trade away input validation, security, accessibility, data safety, hardware calibration, or an explicit requirement for fewer lines.
