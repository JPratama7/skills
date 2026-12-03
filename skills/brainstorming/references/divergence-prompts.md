# Divergence Prompts

Load when Phase 2 is stalling — you're generating options that feel like variations of the same idea, or the spread isn't wide enough.

## Diagnose the stall

First, figure out *why* the options are converging:

- **Anchored to one solution shape?** All options assume the same architecture / approach / tool. → First-principles.
- **Anchored to one constraint?** All options respect a constraint the user stated, but it might be softer than they think. → Constraint removal.
- **Only varying implementation detail?** Options differ in *how* but not *what*. → Jobs-to-be-done.
- **Only safe options?** Everything generated is reasonable and boring. → Inversion or steelman.

## Re-framing moves

If the frameworks above aren't breaking the stall, try changing the *frame* of the problem:

- **Change the timescale:** "what's the 1-week version? the 1-year version?" — the gap between them reveals what's essential vs. what's ambition.
- **Change the actor:** "what if the user wasn't a person but a cron job / another system / a non-technical stakeholder?" — surfaces assumptions about who does what.
- **Change the scope of the problem:** "what if this were 10x bigger? 10x smaller?" — reveals whether the current shape scales or is accidental.
- **Invert the goal:** "what would make this problem *worse* / more interesting / someone else's problem?" — sometimes the right move is to reframe the problem, not solve the stated one.

## When to stop diverging

Stop when you have 4–6 options that a reader would describe as genuinely different approaches, not "variations on X." If after the moves above you still can't get there, say so — it may mean the problem is narrow enough that 2–3 real options is the honest answer, and that's fine.
