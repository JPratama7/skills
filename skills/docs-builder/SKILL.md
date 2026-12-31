---
name: docs-builder
version: 3.0.0
description: Create structured documents — root cause analyses, reports,
  requirements docs, decision records, tracker tickets, and PR
  descriptions — by interviewing the user and filling proven templates.
  Use whenever the user asks to write, draft, or create an RCA, incident
  review, postmortem, status/project report, requirements doc, PRD, spec,
  ADR or any decision record, Jira ticket, GitHub issue, bug report,
  story, or PR description — even if they only say "write a doc" or
  "document this". Never let the user start from a blank page.
---

# docs-builder

Each supported doc type ships a self-contained module holding the interview
questions, template, quality bar, and shared build rules.

## Doc types

| Type | Use when | Module |
|------|----------|--------|
| Root cause analysis | Incident, outage, bug postmortem, "why did X happen" | `references/modules/rca.md` |
| Report | Status update, progress summary, investigation findings, periodic review | `references/modules/report.md` |
| Requirements | New feature/system spec, PRD, "what should we build" | `references/modules/requirements.md` |
| Decision record | Any consequential choice — technical, product, process, org; ADR, "record why we chose X" | `references/modules/decision-record.md` |
| Ticket | Jira task/bug/story, GitHub issue, "file a bug", "write a ticket" | `references/modules/ticket.md` |
| PR description | Drafting the fixed five-section reviewer-focused description when opening a PR | `references/modules/pr-description.md` |

## Dispatch

1. Match the request to a type (explicit name wins; ask one clarifying
   question when ambiguous).
2. Read the type's module — it is the complete instruction set; follow it.
3. Multi-type requests: one document per type — the audiences differ.

## Memory

`.memory/memory.json` → `docs-builder`: default save directory for docs, if
the user names one. Delivered docs remain files in the repo, not the store.
