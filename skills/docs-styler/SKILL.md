---
name: docs-styler
version: 1.3.0
description: Turn an existing document into a styled HTML page — reports,
  notes, RCAs, changelogs, proposals, any written doc. Use whenever the user
  asks for a "styled HTML version", "web page version", "printable HTML",
  "render this markdown/doc as HTML", "export this report as a web page", or
  "make this doc look good" — including output produced by docs-builder or any
  other markdown/text source. Charts, diagrams, and data visualizations use
  Chart.js with data-table fallbacks. Not for building apps, sites, or UI
  components.
---

# docs-styler

Style existing content into one polished `.html` file that reads well on
screen and converts cleanly to PDF. The print path is a first-class output:
readers print or export to PDF through Chromium's print-to-PDF (the browser
print dialog), so every document must carry real `@page` setup, correct page
breaks, overflow protection, and print-rendered charts — not just a screen
theme with a `@media print` afterthought. This skill is a presentation
layer: it shapes how a document looks, never what it says.

## Workflow

1. **Get the source** — a file path, pasted content, or output from another
   skill. If there is no source and none is implied by context, ask for it.
   Read the whole source before styling; partial reads produce dropped
   sections.
2. **Pick a theme** — `references/themes.md` defines the named themes
   (`default`, `dark`, `compact`) as complete CSS specs. Match an explicit
   request ("dark version", "for printing", "dense handout") to a theme;
   otherwise use `default`. One theme per document — never blend.
3. **Restructure into semantic HTML** — reorganize for readability
   (headings, lists, callouts, tables) while preserving every fact, number,
   decision, and name from the source. Fidelity rules below. Upgrade the
   representation where the source undersells its own structure: data with
   a row/column shape hiding in prose or bullets — enumerations of pairs
   ("2 = config error, 3 = auth failure"), mappings, old→replacement
   deprecations, item→owner→status sequences — becomes a real `table`
   whenever two or more entries share the same shape. Narrative bullets
   stay bullets; don't force one-off facts into tables.
4. **Build visuals with Chart.js** — when the output includes a chart,
   diagram, or data visualization, follow `references/chartjs.md` exactly.
   Do not add visuals merely because numbers exist; use them when asked for,
   present in the source, or clearly the best representation of source data.
5. **Write the full `.html` file** — the complete document: doctype, head
   with meta and one inlined `<style>` block, semantic body markup. Assemble
   the stylesheet from the chosen theme's CSS plus the block CSS for every
   block used (`references/blocks.md`). Copy theme/block CSS verbatim and
   only adjust via the theme's CSS variables — do not freewheel new colors,
   fonts, or spacing outside the tokens.
6. **Validate** — run `python3 <skill-dir>/scripts/check_html.py <file>.html`
   and fix every reported problem before delivery. The check is the contract
   for a print-ready document; a document that fails it is not done. When a
   headless Chromium binary is available, also smoke-test the print path:
   `--headless --print-to-pdf=out.pdf --no-pdf-header-footer file.html` and
   skim the rasterized pages for clipped or missing content — the validator
   checks structure, but only rendering exposes layout surprises. This
   rendering pass is optional when no Chromium binary exists.
7. **Deliver** — save beside the source as `<source-name>.html` unless the
   user names a location. Report the path and the theme used.

## Fidelity rules

The skill restyles content; it does not author it.

- Preserve all substance: facts, figures, dates, names, decisions, caveats.
  Reorder and reformat freely; drop nothing decision-bearing.
- Never invent content to fill a gap — no placeholder lorem ipsum, no made-up
  metrics or attributions. Genuinely missing material becomes a visible
  `TODO:` line describing what is needed.
- Section order may change only when the source has no required order. Docs
  from docs-builder (RCA, report, requirements, decision record) keep their
  section order — downstream readers rely on it. An `Attention Conservation
  Notice` block stays near the top; style it with the `.acn` block, do not
  remove it.

## Visual rules

- Chart.js is the required renderer for every chart, diagram, or data
  visualization the output builds. Do not use Mermaid, D3, inline SVG
  drawings, or generated images as substitutes.
- Translate source Mermaid and ASCII diagrams into the Chart.js node-edge
  pattern from `references/chartjs.md`; preserve every label and relationship.
- Every visual has a real data-table fallback. Charts use the plotted values;
  diagrams use edge, node, or event rows.
- Documents without visuals ship without JavaScript. Documents with visuals
  use only the pinned Chart.js CDN script and one inline initialization
  script described in `references/chartjs.md`.
- Visuals never invent values. If the needed values or relationships are not
  in the source, use a table or text instead and mark the gap with `TODO:`.

## Rules

- One HTML file: all CSS inside a single `<style>` element in `<head>`; no
  `<link>` stylesheets, external fonts, images, scripts, or CDN URLs; no
  `@import` and no `url(...)` pointing outside the file. The only exception
  is the pinned Chart.js CDN script when the document contains a visual.
- No JavaScript in documents without visuals. In documents with visuals,
  JavaScript is limited to Chart.js loading and initialization.
- Always include the `@page` rule and `@media print` rules exactly as the
  theme spec ships them: white background, dark text, deliberate margins,
  headings that keep their color, tables that split between rows with
  repeated headers, and no clipped wide content. Print output never depends
  on the screen theme — a `dark` doc prints light.
- Screen output respects the theme as written: responsive measure, generous
  line-height, no auto `prefers-color-scheme` switching — theme choice is
  explicit so the file renders identically for every reader.
- Semantic HTML only: `main`, `header`, `nav`, `section`, `article`,
  `figure`/`figcaption`, real `table` markup, ordered heading hierarchy.
  Styling hooks are classes from `references/blocks.md` and
  `references/chartjs.md`, not `div` soup.
- Every in-page link (`href="#id"`) resolves to an existing `id` — the
  validator enforces this; a TOC with dead anchors is worse than no TOC.
- Keep the document's voice and person. Restyling an "I deployed" RCA into
  third person changes the account, not just the look.

## Memory

`.memory/memory.json` → `docs-styler`: default theme and default output
directory, if the user names them. A stored default theme applies when the
request does not specify one.

## Bundled scripts

- `scripts/check_html.py <file.html>` — validates the delivery contract:
  single `<style>` with real CSS, no external references beyond the pinned
  Chart.js CDN when visuals exist, `@page` and `@media print` rules with
  `print-color-adjust` present, `<title>`/`lang`/viewport/charset present,
  scripts limited to the Chart.js contract, every `href="#..."` resolves,
  every table has a `thead`, and every canvas has the required print image
  and fallback markup. Exit 0 clean, exit 1 with one line per problem.

## Reference files (load on demand)

- Picking or applying a theme, the document skeleton, shared print rules →
  `references/themes.md`
- Callouts, TOC, tables, figures, code blocks, doc headers, ACN styling →
  `references/blocks.md`
- Chart.js script tag, canvas markup, fallback tables, diagram rendering →
  `references/chartjs.md`
