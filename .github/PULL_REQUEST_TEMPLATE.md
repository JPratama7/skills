<!--
Fixed five-section PR standard. Keep the description scannable in two minutes.

- Why: one or two sentences. State the problem or need and why it matters now.
- Links: use visible refs. Write `Closes #123` only when merging should close the issue; otherwise use `Relates to #123`, a URL, or `None`.
- Implementation: start with one sentence naming the approach. Then add a responsibility map of two to five bullets, grouped by component or behavior. Do not paste a file-by-file changelog.
- Verification: give each command or manual check and its result. If something was not run, say `Not run: <reason>`.
- Review focus: name the highest-risk decision, invariant, or code path. If the change is routine, say `No special focus; mechanical change.`
- Target 100-180 words. Cut filler and AI-stock phrasing. If an AI tool drafted this, verify every claim against the diff and linked issues before submitting.
-->

## Why

<!-- One or two sentences: what problem or need makes this PR necessary, and why now. -->

## Links

<!-- Visible refs only, one per line. Examples: `Closes #123`, `Relates to #120`, `Design: <url>`, or `None`. -->

## Implementation

<!-- One sentence naming the chosen approach. -->

<!-- Responsibility map: two to five bullets. Group by component or behavior and explain intent, not commit order. Example bullet: - api/search: ranks exact matches before prefix matches so short queries stay useful. -->

## Verification

<!-- One bullet per check: `<command or manual check>: <result>`. If not run: `Not run: <reason>`. -->

## Review focus

<!-- One or two bullets naming the highest-risk decision, invariant, or code path. If routine: `No special focus; mechanical change.` -->
