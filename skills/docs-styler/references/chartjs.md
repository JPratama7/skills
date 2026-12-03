# Chart.js visuals

Load this file whenever the output will include a chart, diagram, or data
visualization. Chart.js is the required renderer for those visuals. Do not
use Mermaid, D3, inline SVG drawings, or generated images as substitutes.

## When to build a visual

Build a visual only when one of these is true:

- The user asks for a chart, diagram, or visual presentation.
- The source already contains a chart or diagram, including Mermaid or ASCII
  diagram source.
- A visual is clearly the best way to present numeric or structural source
  data, and every value or relationship comes directly from the source.

Do not add a visual merely because a document contains numbers. If the data
needed for a visual is missing or ambiguous, keep the source table or text
and mark the gap with `TODO:`.

## Required scripts

A document with no visuals keeps the old contract: no `<script>` elements.

A document with one or more visuals includes exactly one external script,
inside `<head>` after the `<style>` element. Copy it verbatim:

```html
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.6.1/dist/chart.umd.min.js" integrity="sha384-Emf5ZVIUiarAdhkgtqK+5/Z5qIvM6QoVrS+qAVtfyZVuD5lIHrac0me485+Antp0" crossorigin="anonymous" defer></script>
```

Also include exactly one inline script immediately before `</body>`. That
script initializes every canvas in the document and renders every print
image. Do not add one script per chart.

## The print contract — read before writing any chart code

Print and PDF conversion never show the interactive canvas. Chromium's
print-to-PDF is the target print path, and recoloring charts at print time
(via `beforeprint` or `matchMedia`) is unreliable — the printed bitmap does
not reflect the update. Instead, every visual ships a pre-rendered static
image in a fixed light print palette, generated once at load time:

- Screen: the interactive canvas shows; the print image and the fallback
  table stay hidden (the fallback remains accessible to assistive tech).
- Print/PDF: the canvas hides, the print image shows, and the fallback data
  table prints below the image — the image carries the shape, the table
  carries the exact values.
- No JavaScript or CDN failure: neither canvas nor image exists; the
  fallback table is simply visible everywhere. Nothing breaks.

This is why every chart is built twice from one configuration builder: once
with the screen palette for the canvas, once with the print palette for the
image. The builder pattern is not optional — recoloring a live chart does
not survive into the PDF.

## Required visual markup

Every chart or diagram uses this structure:

```html
<figure class="chart-visual" id="metrics-visual">
  <div class="chart-canvas">
    <canvas id="metrics-chart" role="img"
            aria-label="Bar chart comparing current and target metrics"
            aria-describedby="metrics-chart-data"></canvas>
  </div>
  <img class="chart-print-img" id="metrics-chart-print"
       alt="Bar chart comparing current and target metrics">
  <figcaption>Current migration metrics against their targets.</figcaption>
  <div class="chart-fallback" id="metrics-chart-data">
    <p class="fallback-label">Chart data</p>
    <table>
      <thead><tr><th>Metric</th><th>Current</th><th>Target</th></tr></thead>
      <tbody>
        <tr><td>Dunning coverage</td><td>60%</td><td>100%</td></tr>
      </tbody>
    </table>
  </div>
</figure>
```

Rules:

- Each canvas has a unique `id`, `role="img"`, a specific `aria-label`, and
  `aria-describedby` pointing at its fallback table wrapper.
- Each visual has exactly one `img.chart-print-img` with a unique `id` of the
  form `<canvas-id>-print` and a meaningful `alt`. The `src` is never written
  into the markup — the inline script sets it. Without a `src` the image
  stays hidden in print, so CDN failures degrade cleanly.
- The fallback is a real table, not an image or paraphrase. Charts use rows
  for the plotted values. Diagrams use `From`/`To`/`Label` edge rows or the
  node/event rows that fit the source.
- Do not wrap the fallback in closed `<details>`. It must render when
  JavaScript is off or the CDN fails.
- Preserve the unit and precision from the source. Do not turn `99.97%` into
  `100%` or drop a unit to make the chart cleaner.
- Strings inside JavaScript must be valid escaped JavaScript strings. Escape
  backslashes, quotes, control characters, and `<\/script>` if that sequence
  appears in source text.

## Visual CSS

Copy this block CSS after the theme CSS when the document uses visuals. The
print portion is part of this block — do not duplicate chart print rules
elsewhere:

```css
figure.chart-visual {
  border: 1px solid var(--border); border-radius: 6px;
  background: var(--bg); padding: 1em; margin: 1.4em 0;
}
.chart-canvas {
  position: relative; height: min(62vw, 360px); min-height: 240px;
  width: 100%;
}
.chart-canvas canvas { width: 100% !important; height: 100% !important; }
.chart-print-img { display: none; }
.chart-fallback { margin-top: 0.9em; }
.fallback-label {
  color: var(--muted); font-size: 0.85em; font-weight: 600;
  text-transform: uppercase; letter-spacing: 0.04em; margin: 0 0 0.3em;
}
html.charts-enabled .chart-fallback {
  position: absolute !important; width: 1px !important; height: 1px !important;
  padding: 0 !important; margin: -1px !important; overflow: hidden !important;
  clip: rect(0, 0, 0, 0) !important; white-space: nowrap !important;
  border: 0 !important;
}
@media print {
  figure.chart-visual { background: #ffffff; }
  .chart-canvas { display: none !important; }
  .chart-print-img { display: block !important; width: 100%; height: auto; }
  .chart-print-img:not([src]) { display: none !important; }
  html.charts-enabled .chart-fallback, .chart-fallback {
    display: block !important; position: static !important;
    width: auto !important; height: auto !important; margin: 0.9em 0 0 !important;
    overflow: visible !important; clip: auto !important; white-space: normal !important;
    padding: 0 !important; border: 0 !important;
  }
}
```

The fallback reveal inside print must keep the `html.charts-enabled` selector
with `!important` declarations exactly as written. The screen hiding rule is
more specific than a bare `.chart-fallback` print rule, so without this
exact selector the fallback table stays invisible in print whenever Chart.js
loaded — and PDFs end up with neither chart nor data.

## Inline script contract

Start from this shape. The palette objects, the `renderPrintImage` helper,
and the build-twice pattern are fixed — copy them verbatim and only the
per-chart builder functions change:

```html
<script>
document.addEventListener('DOMContentLoaded', () => {
  if (!window.Chart) return;
  document.documentElement.classList.add('charts-enabled');

  const css = getComputedStyle(document.documentElement);
  const screen = {
    ink: css.getPropertyValue('--fg').trim() || '#1c1e21',
    muted: css.getPropertyValue('--muted').trim() || '#5f6368',
    accent: css.getPropertyValue('--accent').trim() || '#1a4fa0',
    surface: css.getPropertyValue('--bg').trim() || '#ffffff',
    grid: css.getPropertyValue('--border').trim() || '#d9dce0'
  };
  const print = { ink: '#1a1a1a', muted: '#444444', accent: '#1a4fa0',
                  surface: '#ffffff', grid: '#cccccc' };

  Chart.defaults.font.family = getComputedStyle(document.body).fontFamily;

  // Renders a config builder into an offscreen canvas with print defaults,
  // exports a crisp raster, and points the print image at it. Copy verbatim.
  function renderPrintImage(imgId, buildConfig, aspectW, aspectH) {
    const SCALE = 2;
    const w = 640, h = Math.round(w * aspectH / aspectW);
    const off = document.createElement('canvas');
    off.width = w * SCALE; off.height = h * SCALE;
    const savedColor = Chart.defaults.color;
    const savedBorder = Chart.defaults.borderColor;
    Chart.defaults.color = print.ink;
    Chart.defaults.borderColor = print.grid;
    const config = buildConfig(print);
    config.options = config.options || {};
    config.options.responsive = false;
    config.options.maintainAspectRatio = false;
    config.options.animation = false;
    config.options.devicePixelRatio = SCALE;
    const pc = new Chart(off, config);
    pc.update();
    document.getElementById(imgId).src = off.toDataURL('image/png');
    pc.destroy();
    Chart.defaults.color = savedColor;
    Chart.defaults.borderColor = savedBorder;
  }

  function exampleConfig(p) {
    return {
      type: 'bar',
      data: {
        labels: ['Current', 'Target'],
        datasets: [{
          label: 'Dunning coverage',
          data: [60, 100],
          backgroundColor: [p.accent, p.muted]
        }]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: { legend: { position: 'bottom' } }
      }
    };
  }
  new Chart(document.getElementById('example-chart'), exampleConfig(screen));
  renderPrintImage('example-chart-print', exampleConfig, 16, 9);
});
</script>
```

Contract rules:

- Every chart or diagram is defined exactly once, as a function
  `<name>Config(p)` returning a fresh configuration object. It is called
  twice: `new Chart(canvas, <name>Config(screen))` for the canvas and
  `renderPrintImage('<img-id>', <name>Config, 16, 9)` for the print image.
- Every color in the config comes from the palette parameter `p` —
  `p.accent`, `p.muted`, `p.ink`, `p.surface`, `p.grid`. Never hardcode
  hex colors inside a builder: the same builder feeds the dark screen and
  the white printed page, and a hardcoded color is invisible on one of them.
  Rare semantic accents (a red for severe impact) may be hardcoded only when
  they are mid-tones that read on both white and near-black.
- Never clone configurations through `JSON.parse(JSON.stringify(...))` —
  function-valued config (plugins, callbacks) does not survive serialization,
  which is exactly what diagrams need. The builder function exists so each
  render gets a complete fresh config.
- The `renderPrintImage` defaults swap covers tick, grid, and legend text
  for standard chart types; dataset and custom-drawn colors still must come
  from `p`.
- Aspect: `16, 9` suits most charts. Wide shallow timelines can use `21, 9`;
  tall dense diagrams `4, 3`. The print image always scales to full text
  width, so taller aspects cost paper.
- `renderPrintImage` runs synchronously at load, so print images are ready
  long before anyone prints. Do not defer them to print events.

## Choosing chart types

Use the chart type that matches the data shape:

| Source shape | Chart.js type |
|---|---|
| Values over time | `line` |
| Category comparison | `bar` |
| Part of a whole with few categories | `doughnut` or `pie` |
| X/Y relationship | `scatter` |
| Two numeric dimensions plus size | `bubble` |
| Multivariate profile | `radar` |

Do not use a visually impressive type that misstates the data. A plain bar
chart is better than a polished chart with a broken scale.

## Diagrams through Chart.js

Flow, architecture, dependency, and timeline diagrams use a hidden scatter
plot as a coordinate system, then draw nodes and arrows with a small Chart.js
plugin. This is intentionally repetitive: a fixed pattern is easier to verify
than a different drawing routine in every document.

Use coordinates from `0` to `100`. Keep nodes inside x `8..92` and y
`10..90`; y increases downward because the y scale is reversed.

Define this helper once inside the single inline script when the document
has a diagram:

```javascript
function drawNodeEdgeDiagram(chart) {
  const spec = chart.config.options.plugins.nodeEdge;
  if (!spec) return;

  const { ctx } = chart;
  const xScale = chart.scales.x;
  const yScale = chart.scales.y;
  const nodes = new Map(spec.nodes.map((node) => [node.id, node]));
  const point = (node) => ({
    x: xScale.getPixelForValue(node.x),
    y: yScale.getPixelForValue(node.y)
  });
  const edgeColor = spec.edgeColor || '#777777';
  const nodeBackground = spec.nodeBackground || '#ffffff';
  const nodeBorder = spec.nodeBorder || '#1a4fa0';
  const nodeColor = spec.nodeColor || '#1c1e21';

  ctx.save();
  ctx.font = '12px sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.lineWidth = 1.5;

  const box = (node) => {
    const center = point(node);
    const label = String(node.label);
    const width = node.w || Math.max(76, Math.ceil(ctx.measureText(label).width + 26));
    const height = node.h || 36;
    return { ...center, width, height };
  };

  const drawArrow = (x1, y1, x2, y2) => {
    const angle = Math.atan2(y2 - y1, x2 - x1);
    const head = 8;
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(x2, y2);
    ctx.lineTo(x2 - head * Math.cos(angle - Math.PI / 6), y2 - head * Math.sin(angle - Math.PI / 6));
    ctx.lineTo(x2 - head * Math.cos(angle + Math.PI / 6), y2 - head * Math.sin(angle + Math.PI / 6));
    ctx.closePath();
    ctx.fill();
  };

  ctx.strokeStyle = edgeColor;
  ctx.fillStyle = edgeColor;
  for (const edge of spec.edges) {
    const fromNode = nodes.get(edge.from);
    const toNode = nodes.get(edge.to);
    if (!fromNode || !toNode) continue;
    const a = point(fromNode);
    const b = point(toNode);
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const length = Math.hypot(dx, dy) || 1;
    const sx = a.x + (dx / length) * 28;
    const sy = a.y + (dy / length) * 28;
    const ex = b.x - (dx / length) * 34;
    const ey = b.y - (dy / length) * 34;
    drawArrow(sx, sy, ex, ey);
    if (edge.label) {
      ctx.fillText(String(edge.label), (sx + ex) / 2, (sy + ey) / 2 - 8);
    }
  }

  for (const node of spec.nodes) {
    const b = box(node);
    ctx.beginPath();
    if (typeof ctx.roundRect === 'function') {
      ctx.roundRect(b.x - b.width / 2, b.y - b.height / 2, b.width, b.height, 6);
    } else {
      ctx.rect(b.x - b.width / 2, b.y - b.height / 2, b.width, b.height);
    }
    ctx.fillStyle = nodeBackground;
    ctx.fill();
    ctx.strokeStyle = nodeBorder;
    ctx.stroke();
    ctx.fillStyle = nodeColor;
    ctx.fillText(String(node.label), b.x, b.y);
  }
  ctx.restore();
}
```

The diagram builder follows the same palette contract as any chart — note
how the node-edge colors come from `p`:

```javascript
const nodes = [
  { id: 'deploy', label: 'Deploy 1.9.0', x: 14, y: 50 },
  { id: 'alarms', label: '5xx alarms', x: 50, y: 50 },
  { id: 'rollback', label: 'Rollback', x: 86, y: 50 }
];
const edges = [
  { from: 'deploy', to: 'alarms', label: '5 min' },
  { from: 'alarms', to: 'rollback', label: '38 min' }
];

function flowConfig(p) {
  return {
    type: 'scatter',
    data: {
      datasets: [{
        data: nodes.map(({ x, y }) => ({ x, y })),
        pointRadius: 0,
        showLine: false
      }]
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      scales: {
        x: { min: 0, max: 100, display: false },
        y: { min: 0, max: 100, reverse: true, display: false }
      },
      plugins: {
        legend: { display: false },
        tooltip: { enabled: false },
        nodeEdge: {
          nodes,
          edges,
          edgeColor: p.muted,
          nodeBackground: p.surface,
          nodeBorder: p.accent,
          nodeColor: p.ink
        }
      }
    },
    plugins: [{ id: 'nodeEdge', afterDraw: drawNodeEdgeDiagram }]
  };
}
new Chart(document.getElementById('incident-flow-chart'), flowConfig(screen));
renderPrintImage('incident-flow-chart-print', flowConfig, 16, 9);
```

Keep the original relationships and labels. A Mermaid source diagram is not
copied as a Mermaid block; translate it into nodes and edges. If the source
diagram is too dense for one readable canvas, split it into stages only when
the split does not drop relationships. Otherwise preserve the source as text
and mark the visual gap with `TODO:`.

The `window.Chart` guard matters: if the CDN is unreachable, the fallback
tables stay visible instead of the page failing. The `charts-enabled` class
is added only after Chart.js loads; CSS uses it to hide fallback tables on
screen.
