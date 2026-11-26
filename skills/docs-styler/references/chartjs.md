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
script initializes every canvas in the document. Do not add one script per
chart. Start from this shape:

```html
<script>
document.addEventListener('DOMContentLoaded', () => {
  if (!window.Chart) return;
  document.documentElement.classList.add('charts-enabled');

  const css = getComputedStyle(document.documentElement);
  const ink = css.getPropertyValue('--fg').trim() || '#1c1e21';
  const muted = css.getPropertyValue('--muted').trim() || '#5f6368';
  const accent = css.getPropertyValue('--accent').trim() || '#1a4fa0';
  const surface = css.getPropertyValue('--bg').trim() || '#ffffff';
  const border = css.getPropertyValue('--border').trim() || '#d9dce0';

  Chart.defaults.color = ink;
  Chart.defaults.borderColor = border;
  Chart.defaults.font.family = getComputedStyle(document.body).fontFamily;

  const example = document.getElementById('example-chart');
  if (example) {
    new Chart(example, {
      type: 'bar',
      data: {
        labels: ['Current', 'Target'],
        datasets: [{
          label: 'Dunning coverage',
          data: [60, 100],
          backgroundColor: [accent, muted]
        }]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: {
          legend: { position: 'bottom' }
        }
      }
    });
  }
});
</script>
```

The `window.Chart` guard matters: if the CDN is unreachable, the fallback
tables stay visible instead of the page failing. The `charts-enabled` class
is added only after Chart.js loads; CSS uses it to hide fallback tables on
screen.

## Required visual markup

Every chart or diagram uses this structure:

```html
<figure class="chart-visual" id="metrics-visual">
  <div class="chart-canvas">
    <canvas id="metrics-chart" role="img"
            aria-label="Bar chart comparing current and target metrics"
            aria-describedby="metrics-chart-data"></canvas>
  </div>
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

Copy this block CSS after the theme CSS when the document uses visuals:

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
```

The visually hidden fallback stays available to assistive technology. The
shared print rules in `themes.md` hide the canvas and make the fallback table
fully visible in print. This keeps printed output light and readable even
when the screen theme is dark.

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

Use it like this inside the same `DOMContentLoaded` callback as any other
charts:

```javascript
const flow = document.getElementById('incident-flow-chart');
if (flow) {
  const nodes = [
    { id: 'deploy', label: 'Deploy 1.9.0', x: 14, y: 50 },
    { id: 'alarms', label: '5xx alarms', x: 42, y: 50 },
    { id: 'rollback', label: 'Rollback', x: 70, y: 50 }
  ];
  const edges = [
    { from: 'deploy', to: 'alarms', label: '5 min' },
    { from: 'alarms', to: 'rollback', label: '38 min' }
  ];
  new Chart(flow, {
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
          edgeColor: muted,
          nodeBackground: surface,
          nodeBorder: accent,
          nodeColor: ink
        }
      }
    },
    plugins: [{ id: 'nodeEdge', afterDraw: drawNodeEdgeDiagram }]
  });
}
```

Keep the original relationships and labels. A Mermaid source diagram is not
copied as a Mermaid block; translate it into nodes and edges. If the source
diagram is too dense for one readable canvas, split it into stages only when
the split does not drop relationships. Otherwise preserve the source as text
and mark the visual gap with `TODO:`.
