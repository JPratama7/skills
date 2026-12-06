---
name: planning
version: 1.2.1
description: Turn any goal into a concrete, executable plan. Covers three planning styles — coding/engineering plans, personal/task plans, and agile sprint plans — and picks the right one for the situation. Use whenever the user asks to "make a plan", "plan this out", "break this down into steps", "what are the next steps", "how do I start", "create a roadmap", "scope this project", "80/20", "pareto", "highest leverage", "biggest impact", "what's the 20% that matters", or describes work that needs organizing before it starts — even if they never say the word "plan". Produces the plan only; execution is a separate step.
---

# Planning

## Prime directive

Produce the plan; do not execute it. The plan's job is to be specific enough that anyone — a fresh session, another agent, a coworker, or future you — can execute it without the conversation that produced it. After delivering the plan, stop and wait for the user to decide what happens next.

## Session flow

Work through these phases in order, but keep the interview tight — ask only what the plan actually depends on, and infer the rest:

1. **Interview.** Establish: the goal (what success looks like), the deadline or time budget, what already exists, and what's blocking or unknown. One or two questions usually suffice; don't interrogate.
2. **Pick the mode.** Match the situation to a planning style and load its reference file (engineering → coding, personal → personal, team/sprint → agile — see Reference files below). If the domain is ambiguous, ask the user which mode fits — or plan in the general style below.
3. **Ask where the plan should live.** The user may want it as a markdown file (suggest `.plan/<topic>.md` or `plans/` unless they name a location), inline in chat, or both. If they don't care, default to a file — plans are for later, and files survive context loss.
4. **Gather context.** For coding plans this means reading the actual code (see `references/coding.md`). For personal and agile plans it means pinning down deadlines, capacity, and dependencies. Never invent facts about the codebase or the team; ask or look. If the plan or its first handoff depends on a concrete type, payload, or interface shape that is not in the repo or docs, ask for the shape before finalizing that step — do not plan around a guess. If it is still unknown, the dependent step stays blocked; do not substitute a placeholder contract unless the user explicitly approves that placeholder.
5. **Write the plan.** Follow the task anatomy below and the mode-specific structure in the reference file. Order steps by dependency, mark which can run in parallel, and surface unknowns as explicit questions rather than burying them.
6. **Present and confirm.** Show the plan and ask: "Does this cover everything? Any task that's unclear or needs breaking down further?" Revise based on the answer. Then stop — do not start executing unless explicitly asked.

## The task anatomy (all modes)

The difference between a plan that works and one that doesn't is specificity. "Set up the codebase" is not a task; "Fork the repo, install dependencies with `pnpm install`, run `pnpm test` to confirm the baseline, record the output" is. Every task in every mode must include:

- **Action** — a verb + object ("implement X", "write Y", "call Z")
- **What's involved** — the exact files, repos, commands, people, or resources
- **Verify** — how you know it's done, concretely ("tests pass", "page loads with no console errors", "contact replies")
- **Time** — an honest estimate. Use hours, not vague "days"; if a task takes more than a day, break it down further.

## The 80/20 lens (Pareto prioritization)

Two triggers, one method:

- **Standalone ask** — "what's the 20% that matters", "80/20 this", "where's the leverage": run step 1 below and deliver the vital-few list as the answer. No full plan needed unless asked.
- **Inside any plan** — when the user invokes it or the task list is long enough that order matters, apply it as a prioritization pass before presenting the plan.

Method:

1. **List candidate efforts** — tasks, topics, or actions, whichever the ask is about. For a topic ("80/20 this subject"), the candidates are sub-areas of the subject; for a plan, they're the tasks.
2. **Score impact vs effort.** For each: what outcome does it move, and how much does it cost? Impact is judged against the user's stated goal — never invented. Where the user hasn't said what they value, ask one question instead of guessing.
3. **Cut at the knee.** Identify the vital few — typically ~20% of items producing ~80% of the impact. The ratio is a heuristic, not a quota: if it's 90/10 or 60/30, report the actual split.
4. **Mark, don't delete.** In a plan, mark vital-few tasks as the critical path and the rest as "defer until the core lands." In a standalone ask, name what was left out and why — a Pareto cut that hides the 80% is just a biased plan.

Anti-pattern: using 80/20 to skip thinking. The lens orders work; it doesn't shrink scope the user asked for. If the user wants everything, plan everything — with the critical path marked.

## Anti-patterns: what makes a bad plan

If you catch yourself writing any of these, stop and fix it:

- **Milestones instead of tasks** — "Week 1: build the model" tells the executor nothing. Break it down.
- **Tasks without verification** — "set up environment" with no way to confirm success.
- **Tasks that depend on unknowns without surfacing them** — "get the lab data" when you don't know who has it or whether it's been requested. An unknown isn't a task; it's a question for the user.
- **No time estimates** — a plan with no sense of scale can't be prioritized or scheduled.
- **Hiding assumptions** — state them explicitly ("assumes read access to the vendor API") so a wrong assumption surfaces early instead of failing mid-execution.
- **Over-planning** — if the whole thing is one sitting's work, a two-line checklist beats a five-page plan. Match the depth to the size.
- **Prose-only hard bans** — if the plan absolutely forbids a command or tool action, include the hook/permission configuration that enforces it. A written ban alone is advisory. Never plan to run the banned command, even as a negative enforcement test; verify enforcement by inspecting the hook/permission configuration instead.

## Memory

`.memory/memory.json` → `planning`: default plan dir (override for `.plan/`)
and preferred planning mode. Plans stay in `.plan/` — the store holds the
defaults.

## Reference files (load on demand)

- Engineering work: features, refactors, migrations, anything involving a codebase → `references/coding.md`
- Personal or project tasks: side projects, life goals, multi-step personal work → `references/personal.md`
- Team/sprint work: backlog, capacity, iterations → `references/agile.md`
