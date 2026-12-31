# PR description

A paste-ready PR description in a fixed five-section reviewer-oriented
format. Use whenever drafting a PR description, including AI-assisted drafts.
The required sections are `Why / Links / Implementation / Verification /
Review focus`.

The format is a generation contract for AI-assisted workflows: AI may draft
from the diff and linked context, but the human submitting the PR corrects
facts before publication. It optimizes for a reviewer understanding need,
links, implementation, evidence, and review attention within two minutes.

## Interview questions

Most answers come from the diff, linked issue, and repository. Ask only what
those sources cannot answer:

1. Why — what problem or need makes this PR necessary? Why now?
2. Links — exact issue, ticket, design doc, or dependent PR refs? Which ones
   close on merge?
3. Implementation — what approach was chosen? Which components or behaviors
   changed, and with what intent?
4. Verification — which tests, commands, or manual checks ran? What were the
   results? What was not run, and why?
5. Review focus — which decision, invariant, migration, or code path carries
   the most review risk?
6. Compression risk — is there a caveat that would be misleading if
   compressed? If yes, ask about it before drafting; do not invent nuance or
   add another section.

## Template

```markdown
## Why
<One or two sentences: the problem or need, why it matters now, and the outcome this PR enables.>

## Links
- <visible issue or ticket reference, using `Closes #123` only when merge closes it; otherwise `Relates to #123` or `None`>

## Implementation
<One sentence naming the chosen approach.>
- `<component or behavior>`: <what changed and why>
- `<component or behavior>`: <what changed and why>

## Verification
- `<command or manual check>`: <result>
- `<command or manual check>`: <result>

## Review focus
- <the highest-risk decision, invariant, migration, or code path reviewers should inspect>
```

Every heading is required and the order is fixed. Do not add a summary,
intro, attention notice, design-notes section, risks section, or
meta-commentary. If no link exists, write `None` under Links. If the change
is routine, write `No special focus; mechanical change.` under Review focus.

## Generation rules

- Draft from the diff plus linked issues or tickets. The diff is evidence
  for implementation; links are the source for intent. Do not infer either
  from the branch name alone.
- Keep the target length to 100-180 words excluding URLs and inline code.
  Exceed it only when a real risk needs the words.
- Implementation is a responsibility map, not a commit summary or file
  inventory. Use two to five bullets grouped by component or behavior. A
  file path is allowed when it is the clearest unit, but the bullet must
  explain intent.
- Verification is evidence, not aspiration. Never say tests pass unless
  they ran. Use `Not run: <reason>` when needed.
- Review focus must name a concrete object: a file, invariant, migration,
  compatibility boundary, security-sensitive path, or design decision.
  Never write `please review`, `feedback welcome`, or a generic risk
  statement.
- The skeleton stays fixed even for tiny PRs. Compress content, not
  structure.
- If material facts are missing, ask before drafting. If the user
  explicitly wants a partial draft, use `TODO:` markers rather than
  inventing facts.

## Quality bar

- A reviewer can answer within two minutes: why this exists, what it
  closes, how it was implemented, what evidence supports it, and where to
  inspect first.
- The implementation map explains design intent rather than restating the
  diff.
- No AI-stock filler, throat-clearing, praise, or summary of the PR inside
  the PR.
- No optional sections. Nuance belongs inside the relevant fixed section.
- The final output is paste-ready markdown only, with no explanation about
  the process.

{{include: shared/workflow.md}}

{{include: shared/accessibility.md}}

{{include: shared/writing-style.md}}

## Type-specific precedence

This type deliberately overrides the shared opening rules. The fixed
five-section skeleton is the complete PR description: `Why` carries the
plain opening and `Review focus` carries the reader action. Do not add an
Attention Conservation Notice, a separate intro, or any extra heading. The
paste-ready output contains only the five sections in the template.

## Reference files (load on demand)

- Drafted PR description feels off, needs a strong/weak contrast →
  `references/examples.md`
