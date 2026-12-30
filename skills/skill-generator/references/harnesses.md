# Harness Adaptation & Description Optimization

Same workflow; mechanics differ. Detect at runtime — capability beats naming.

| Harness | Subagents | Viewer | Install path | Packaging |
|---------|-----------|--------|--------------|-----------|
| Claude Code | yes | server or `--static` | `~/.claude/skills/` or repo `skills/` | `.skill` zip or dir |
| Claude.ai | no | none | upload / paste | `.skill` zip |
| Cowork | yes | `--static` HTML | same as Claude Code | `.skill` zip |
| Devin | yes | browser preview | `.devin/skills/<name>/` or `.agents/skills/<name>/` | copy directory |
| Vercel skills CLI | no | none | `npx skills add <dir-or-owner>/<repo>` | dir with SKILL.md |
| Custom | ? | ? | per harness docs | ship the folder; zip only if required |

- No subagents → inline runs; skip baselines (SKILL.md step 4).
- Token/usage export differs per harness — discover before first run (`evals.md` timing.json); don't assume a harness hides them.
- No filesystem → evals limited to chat output; human review.
- Install = copy folder (minus evals/scratch) to harness path; `scripts/package_skill.py` only for `.skill` targets.

```bash
python SG/scripts/quick_validate.py <skill-dir>
python SG/scripts/package_skill.py <skill-dir> -o <output-dir>   # -> <name>.skill zip
```

`package_skill.py` validates first; excludes `evals/`, caches, `.local/`.

`description` is the primary routing surface (agents preload only `name` + `description`). Optimize after the body is solid.

**1. Query set (~20 queries)** — 8-10 should_trigger, 8-10 should_not_trigger.
- should_trigger: vary phrasing (formal/casual/typos/abbreviations), explicitness (name the domain vs describe the need), detail (terse vs context-heavy: file paths, column names, personal context), complexity (single-step vs multi-step). The most useful are where the skill would help but the query does not name it.
- should_not_trigger: near-misses — share keywords/domain but need a different workflow/tool. Weak negatives (no keyword overlap, or trivially different) test nothing.
- Review the query set with the user — bad queries → bad descriptions. Let them edit, add, remove.

**2. Split** — stratify by should_trigger; train ~60%, held-out ~40%; fix the split across iterations; keep proportional mix; held-out results are hidden from the improver.

**3. Test** — frontmatter-only agent, 3 runs/query; detect triggering from actual skill consultation (tool-call logs, invocation events). Pass rule: a should_trigger query passes if trigger_rate >= 0.5; a should_not_trigger query passes if trigger_rate < 0.5.
- Report TP/FP/TN/FN, precision, recall, accuracy.
- Only train failures guide rewrites; generalize into intent categories; do not append failed-query keywords.

**4. Loop** — repeat until train queries pass or no meaningful gain (cap ~5 iterations). Select the best description by held-out pass rate, not the last edit.

**5. Sanity** — after selection, run 5-10 fresh queries (mixed should_trigger/should_not_trigger) as an unseen check.

Runtime note: some runtimes (e.g., Codex CLI >=0.176.0) may omit descriptions from the initial skill list by default and use name/location only. Optimize `name` too, record the runtime/model, and do not claim trigger gains without runtime-specific evidence.
