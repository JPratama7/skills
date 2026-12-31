# Build workflow

Shared process and rules for every document build. The doc type's
interview questions, template, and quality bar are the sections above this
one; the accessibility guide and writing-style rules follow below.

## Process

1. **Interview the user** — ask the doc type's question set, batched into
   one turn. Skip questions the conversation or codebase already answers;
   state what you inferred instead of re-asking. Unanswered questions become
   `TODO:` markers in the draft, never silently invented content.
2. **Apply the accessibility guide** — the "Accessible documents" section
   below gives the default opening and readability rules for every type. The
   doc type includes the required opening order; draft that opening before
   filling other sections. Preserve the type's required sections and
   conventions; the guide adds a shared accessibility layer, not a
   replacement template. A type that explicitly defines a different opening
   overrides the default notice.
3. **Fill the template** — every section gets real content or an explicit
   `TODO:` with what is missing. No placeholder lorem ipsum, no invented
   metrics, dates, or names. Write the prose to the "Writing style" section
   below. Root cause analysis is the exception to hand-filling: write a
   Python draft that builds an `RCA` and let the script render the document.
4. **Check the opening before delivery** — verify the opening required by
   the type. For types using the standard notice, verify the intro and all
   four `Attention Conservation Notice` lines (`For:`, `What:`, `Action:`,
   `Skip if:`) appear in the required position. Do not deliver the document
   until the required opening is present; it is required content, not optional
   guidance. Also confirm the existing type-specific structure is intact, and
   run the pre-delivery scan in the writing-style section: first
   `python3 scripts/slop_check.py` on the doc (pipe unsaved ticket or PR
   drafts through stdin), fix every hit or mark it `TODO:`, then the judgment
   items the script cannot see.
5. **Save the doc** — markdown file, named after the doc (e.g.
   `rca-payment-outage-2026-09.md`, `requirements-search-v2.md`). Ask where
   to save if the repo has no obvious docs location. Tickets and PR
   descriptions are the exception — output them ready to paste into the
   tracker/PR form instead of saving a file, unless the user asks to save.
   Working drafts and scan intermediates go in `/tmp/` — only the delivered
   doc persists.

## Rules

- Root cause analysis is script-driven. Write a Python draft that builds an
  `RCA` (see the Root cause analysis module for the field reference), run
  `python3 <skill-dir>/scripts/rca.py render draft.py -o <doc>.md`, then
  `python3 <skill-dir>/scripts/rca.py check <doc>.md` until it exits clean.
  The script owns which sections appear; the writer owns the prose in each
  field. Do not hand-write the RCA markdown, and do not skip the check.
- Unless a type explicitly defines a different opening, every generated
  document starts with a one- or two-sentence plain intro and an `Attention
  Conservation Notice` containing exactly `For:`, `What:`, `Action:`, and
  `Skip if:` lines. This applies to every type, including bug tickets,
  stories, and PR descriptions. Preserve required identifiers first: ticket
  Summary, then intro and notice; PR Ticket reference, then intro and notice;
  other types, intro and notice immediately after required title or metadata.
  Do not deliver a draft missing its required opening.
- Interview before drafting. A template filled with guesses is worse than a
  short list of questions — wrong facts in an RCA or requirements doc get
  treated as truth later.
- One interview round, not a drip-feed. Batch all questions so the user can
  answer in a single reply.
- Keep the template's section order — downstream readers (reviewers,
  auditors, stakeholders) rely on it.
- Match formality to the type: RCA is factual and blameless, report is
  scannable, requirements are testable statements.
- Narrative docs (RCA, report, decision record) are first-person by
  default: "I deployed", "I found", "I decided". The author owns the
  account — first person keeps responsibility visible where passive voice
  hides it, and it does not conflict with blameless framing ("I ran the
  migration" states a fact, not fault). Any explicit user request — "we",
  third person, a house style — overrides this. Tickets, requirements, and
  PR descriptions keep their conventional voice.
- If the user's request spans types ("RCA plus a report for leadership"),
  produce both docs rather than merging them — the audiences differ.
- Tickets and PR descriptions are paste-ready output for the tracker/PR
  form — do not save them as repo files unless asked. Repo-resident docs
  (RCA, report, requirements, decision records) get saved as files.
- Diagrams are Mermaid — fenced ` ```mermaid ` blocks, never ASCII art.
  ASCII breaks in renderers and drifts from the text it describes. Each doc
  type names the diagram its document requires.
- Generated prose follows the "Writing style" section below: active voice,
  Simplified Technical English vocabulary and sentence limits,
  first-principles explanation, no contractions, ISO dates, no em dashes,
  straight quotes, no emoji, no banned or AI-tell vocabulary, sentence-case
  headings, specific claims over vague ones, varied sentence rhythm. Where it
  conflicts with a doc type's conventions or the accessibility guide, those
  win (see its Precedence section). `scripts/slop_check.py` enforces the
  mechanical subset before delivery, merging house rules with the vendored
  unslop phrase and structure scanners.
