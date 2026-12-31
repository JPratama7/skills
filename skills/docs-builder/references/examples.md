# Worked Examples

Calibration examples for each template type. Load this when the user wants to
see what a good ticket looks like, or when a drafted ticket feels off and you
need a concrete contrast to diagnose why. Each type has a strong and a weak
example — the gap between them is the lesson.

## Task

### Strong
```
Summary: [BE] Add ICD10 search API for claims intake

## Context
Claims adjusters manually look up ICD10 codes on a separate site, adding ~40s
per claim. Part of the claims-speed epic (PAY-220).

## Scope
- New GET /api/icd10/search?q= endpoint, prefix match on code and description
- Return top 20 results, ranked by exact-code > prefix-code > description match
- Rate-limited to 60 req/min per user

## Refs
*Repo:* clinic-api
*Epic:* PAY-220

## Acceptance Criteria
- Search returns results within 200ms p95 for queries of 3+ characters
- Empty query or <3 characters returns 400 with a clear error message
- Results include code, short description, and category
```

### Weak (and why)
```
Summary: [BE] ICD10 stuff

## Context
We need ICD10 search.

## Scope
- Add search
- Make it fast
- Maybe caching? Confirm during discovery.

## Acceptance Criteria
- Works correctly
- Good performance
```
- **Summary** describes nothing actionable; no outcome.
- **Context** has no "why this exists" or link to the larger effort.
- **Scope** hedges ("confirm during discovery") instead of committing; "make
  it fast" has no target. The conditional caching item should be stated as a
  condition ("Redis cache if p95 exceeds 200ms at 100 RPS"), not a hedge.
- **Acceptance Criteria** are untestable — "works correctly" and "good
  performance" cannot be verified with a single check.

## Bug

### Strong
```
Summary: [BUG] Export CSV drops rows when description contains a comma

## Reproduction
*Steps:*
1. Open the claims list, filter to status=paid
2. Click "Export CSV"
3. Open the file: 312 rows expected (matches filter count), 298 present

*Expected:* Exported row count matches the filtered list count.
*Actual:* 14 rows missing; every missing row has a comma in the description
field.

## Environment
*Env:* staging
*Version:* clinic-api@a1b2c3d
*Repo:* clinic-api

## Refs
*PRs:* #482

## Acceptance Criteria
- Exported row count equals filtered list count for any description content
- Descriptions containing commas are quoted per RFC 4180
- Existing exports without commas are byte-identical to pre-fix output
```

### Weak (and why)
- Summary says "Export is broken" — no specificity, unsearchable in a backlog
  of 200 bugs.
- Reproduction lists "click export" but not the filter or the expected vs
  actual counts — the reporter knows the gap is the signal.
- Environment omitted. Without the version, the fixer can't reproduce.
- Acceptance criteria: "Export works" — doesn't pin the failure mode, so the
  fix can regress silently.

## Story

### Strong
```
Summary: [STORY] Clinicians can batch-approve routine claims

## User Story
As a claims lead,
I want to select and approve up to 50 routine claims in one action,
so that I spend my review time on complex claims instead of clicking
through 200 identical $12 co-pays.

## Context
Routine claims under $50 with no flags account for 60% of review volume but
2% of dispute risk. Batch approval is the highest-leverage cut in the
claims-speed epic.

## Scope
- Multi-select on the claims list (shift-click range, ctrl-click individual)
- "Approve selected" action, capped at 50 per batch
- Confirmation modal listing count and total value before commit
- Audit log entry per claim (not per batch) for compliance

## Out of Scope
- Bulk rejection (separate story, PAY-241)
- Saved filter presets (PAY-238)

## Refs
*Epic:* PAY-220
*PRs:* #490

## Acceptance Criteria
- Selecting 50 claims and approving completes in one round-trip
- Selecting 51 claims disables the approve button with a visible reason
- Each approved claim gets its own audit entry with reviewer id and timestamp
- Confirmation modal shows exact count and sum before the action commits
```

### Weak (and why)
- User story's "so that" restates the capability ("so that I can batch
  approve") instead of naming the benefit.
- Scope mixes in "maybe bulk reject too" — that belongs in Out of Scope or a
  separate story, not as a hedge inside scope.
- Acceptance criteria miss the edge case (the 51st claim) and the compliance
  requirement (per-claim audit). Both are the kind of thing that causes
  rework.

## PR Description

### Strong
```
## Why
Claims adjusters lose time copying ICD10 codes from a separate reference site. This PR adds an API search endpoint so claims intake can resolve codes inline.

## Links
- Closes #245
- Design context: PAY-245

## Implementation
The endpoint performs ranked prefix search in one SQL query and reuses the API's existing rate-limit middleware.
- `api/icd10`: ranks exact code matches before prefix and description matches so short queries return the most useful rows first.
- `middleware/ratelimit`: applies the standard per-user token bucket, keeping throttling consistent with the rest of the API.
- `openapi`: documents the 3-character minimum and 20-result cap so clients can validate input before calling.

## Verification
- `pytest tests/test_icd10_search.py`: passed, including comma and special-character descriptions.
- Local benchmark of 3-character queries: p95 184 ms over 500 requests.
- Manual check of the 61st request in one minute: returned 429.

## Review focus
- Check whether the SQL `ORDER BY CASE` ranking remains correct for codes that share a prefix.
```

### Weak (and why)
```
## Why
This PR adds ICD10 functionality needed by users.

## Links
- Various tickets

## Implementation
- Updated search logic
- Added rate limiting
- Changed API docs

## Verification
- Tests pass

## Review focus
- Please review carefully
```
- Why does not name the operational pain or outcome.
- Links are unusable because no exact refs are given.
- Implementation is a component inventory, not a responsibility map.
- Verification claims a result without naming what ran.
- Review focus names no concrete risk.
