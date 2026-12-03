#!/usr/bin/env python3
"""Validate a docs-styler output file against the delivery contract.

Usage: python3 check_html.py <file.html>
Exit 0 and print nothing on success; exit 1 with one problem per line.
"""

import re
import sys
from html.parser import HTMLParser
from pathlib import Path

CHARTJS_SRC = "https://cdn.jsdelivr.net/npm/chart.js@4.6.1/dist/chart.umd.min.js"
CHARTJS_INTEGRITY = "sha384-Emf5ZVIUiarAdhkgtqK+5/Z5qIvM6QoVrS+qAVtfyZVuD5lIHrac0me485+Antp0"
VOID_TAGS = {
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "track", "wbr",
}


class DocScan(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.tags = []
        self.ids = set()
        self.anchors = []
        self.external = []
        self.event_handlers = []
        self.javascript_urls = []
        self.title_text = []
        self._in_title = False
        self._in_style = False
        self.style_text = []
        self.html_attrs = {}
        self.scripts = []
        self._open_script = None
        self.stack = []
        self.figures = []
        self.canvas_attrs = []
        self.tables = []

    def current_figure(self):
        for entry in reversed(self.stack):
            if "figure_info" in entry:
                return entry["figure_info"]
        return None

    def inside_fallback(self, figure):
        for entry in reversed(self.stack):
            if entry.get("figure_info") is figure:
                return False
            if entry.get("fallback_for") is figure:
                return True
        return False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        self.tags.append(tag)
        if tag == "html":
            self.html_attrs = a
        if "id" in a:
            self.ids.add(a["id"])

        for attr_name in a:
            if attr_name.lower().startswith("on"):
                self.event_handlers.append(f"<{tag} {attr_name}>")

        for attr in ("href", "src", "action", "data", "poster"):
            v = a.get(attr, "")
            if not isinstance(v, str):
                continue
            value = v.strip()
            if value.lower().startswith("javascript:"):
                self.javascript_urls.append(f"<{tag} {attr}>")
            if attr == "href" and value.startswith("#"):
                self.anchors.append(value[1:])
            elif re.match(r"(https?:)?//", value) or value.startswith("http"):
                if not (tag == "script" and attr == "src" and value == CHARTJS_SRC):
                    self.external.append(f"<{tag} {attr}={value!r}>")

        if tag == "title":
            self._in_title = True
        if tag == "style":
            self._in_style = True
        if tag == "script":
            script = {
                "attrs": a,
                "src": a.get("src", ""),
                "integrity": a.get("integrity", ""),
                "crossorigin": a.get("crossorigin", ""),
                "text": [],
            }
            self.scripts.append(script)
            self._open_script = script

        entry = {"tag": tag, "attrs": a}
        figure = self.current_figure()
        if tag == "figure":
            info = {
                "class": a.get("class", ""),
                "canvases": [],
                "fallback_elements": 0,
                "fallback_tables": 0,
                "print_imgs": 0,
            }
            entry["figure_info"] = info
            self.figures.append(info)
        elif figure is not None:
            classes = a.get("class", "").split()
            if tag == "canvas":
                figure["canvases"].append(a)
                self.canvas_attrs.append(a)
            if "chart-print-img" in classes and tag == "img":
                figure["print_imgs"] += 1
            if "chart-fallback" in classes:
                entry["fallback_for"] = figure
                figure["fallback_elements"] += 1
            if tag == "table" and self.inside_fallback(figure):
                figure["fallback_tables"] += 1
        elif tag == "canvas":
            self.canvas_attrs.append(a)

        if tag == "table":
            self.tables.append({"thead": 0})
        elif tag == "thead" and self.tables:
            self.tables[-1]["thead"] += 1

        if tag not in VOID_TAGS:
            self.stack.append(entry)

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if self.stack and self.stack[-1]["tag"] == tag:
            self.stack.pop()
        if tag == "script":
            self._open_script = None

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False
        if tag == "style":
            self._in_style = False
        if tag == "script":
            self._open_script = None
        if tag in VOID_TAGS:
            return
        for index in range(len(self.stack) - 1, -1, -1):
            if self.stack[index]["tag"] == tag:
                del self.stack[index:]
                break

    def handle_data(self, data):
        if self._in_title:
            self.title_text.append(data)
        if self._in_style:
            self.style_text.append(data)
        if self._open_script is not None:
            self._open_script["text"].append(data)


def check(path: Path):
    problems = []
    text = path.read_text(encoding="utf-8", errors="replace")

    if not re.search(r"<!doctype\s+html", text, re.I):
        problems.append("missing <!DOCTYPE html>")

    scan = DocScan()
    scan.feed(text)
    css = "\n".join(scan.style_text)

    if "style" not in scan.tags:
        problems.append("no <style> element — CSS must be inlined")
    elif not css.strip():
        problems.append("<style> element is empty")
    if scan.tags.count("style") > 1:
        problems.append("more than one <style> element — keep CSS in a single block")

    if "@media print" not in css:
        problems.append("no @media print rules — document is not print-ready")
    if not re.search(r"@page\s*\{", css):
        problems.append("no @page rule — print margins are uncontrolled")
    if "print-color-adjust" not in css:
        problems.append("no print-color-adjust — background tints vanish in PDF without it")
    if "@import" in css:
        problems.append("CSS contains @import — external resources are not allowed")
    for m in re.finditer(r"url\(\s*['\"]?(https?:)?//", css):
        problems.append(f"CSS url() points outside the file near offset {m.start()}")

    if "link" in scan.tags:
        problems.append("<link> element found — no external resources allowed")

    canvas_count = len(scan.canvas_attrs)
    external_scripts = [s for s in scan.scripts if s["src"].strip()]
    inline_scripts = [s for s in scan.scripts if not s["src"].strip()]

    if canvas_count == 0 and scan.scripts:
        problems.append("<script> element found in a document without Chart.js visuals")

    if canvas_count:
        if len(external_scripts) != 1:
            problems.append(
                "Chart.js visuals require exactly one external Chart.js CDN script"
            )
        else:
            script = external_scripts[0]
            if script["src"].strip() != CHARTJS_SRC:
                problems.append(f"Chart.js script src must be exactly {CHARTJS_SRC}")
            if script["integrity"] != CHARTJS_INTEGRITY:
                problems.append("Chart.js script has the wrong or missing integrity hash")
            if script["crossorigin"].lower() != "anonymous":
                problems.append('Chart.js script must include crossorigin="anonymous"')
            if "defer" not in script["attrs"]:
                problems.append("Chart.js script must include defer")

        if len(inline_scripts) != 1:
            problems.append(
                "Chart.js visuals require exactly one inline initialization script"
            )
        else:
            body = "\n".join(inline_scripts[0]["text"])
            if "window.Chart" not in body:
                problems.append("inline chart script must guard with window.Chart")
            if "charts-enabled" not in body:
                problems.append("inline chart script must add the charts-enabled class")
            if not re.search(r"\bnew\s+Chart\s*\(", body):
                problems.append("inline chart script does not initialize Chart.js with new Chart(")
            if "toDataURL" not in body:
                problems.append("inline chart script does not render print images (toDataURL missing)")
        if "chart-print-img" not in css:
            problems.append("no .chart-print-img print CSS — charts will not render in PDF")

    for index, attrs in enumerate(scan.canvas_attrs, 1):
        if attrs.get("role") != "img":
            problems.append(f'canvas {index} missing role="img"')
        if not attrs.get("aria-label", "").strip():
            problems.append(f"canvas {index} missing a non-empty aria-label")
        describedby = attrs.get("aria-describedby", "").strip()
        if not describedby:
            problems.append(f"canvas {index} missing aria-describedby")
        elif describedby not in scan.ids:
            problems.append(
                f'canvas {index} aria-describedby="{describedby}" has no matching id'
            )

    canvases_in_figures = sum(len(figure["canvases"]) for figure in scan.figures)
    if canvases_in_figures != canvas_count:
        problems.append("every canvas must sit inside a figure.chart-visual element")

    for index, figure in enumerate(scan.figures, 1):
        classes = figure["class"].split()
        is_chart_visual = "chart-visual" in classes
        if is_chart_visual:
            if len(figure["canvases"]) != 1:
                problems.append(f"figure.chart-visual {index} must contain exactly one canvas")
            if figure["print_imgs"] != 1:
                problems.append(f"figure.chart-visual {index} must contain exactly one img.chart-print-img")
            if figure["fallback_elements"] == 0:
                problems.append(f"figure.chart-visual {index} missing .chart-fallback")
            if figure["fallback_tables"] == 0:
                problems.append(f"figure.chart-visual {index} fallback must contain a table")
        elif figure["canvases"]:
            problems.append(f"figure {index} contains a canvas but lacks the chart-visual class")

    for ref in scan.external:
        problems.append(f"external resource reference: {ref}")
    for ref in scan.event_handlers:
        problems.append(f"inline event handler is not allowed: {ref}")
    for ref in scan.javascript_urls:
        problems.append(f"javascript: URL is not allowed: {ref}")

    if not "".join(scan.title_text).strip():
        problems.append("missing or empty <title>")
    if "lang" not in scan.html_attrs:
        problems.append("<html> missing lang attribute")

    if not re.search(r"<meta[^>]+charset", text, re.I):
        problems.append("missing <meta charset>")
    if not re.search(r"<meta[^>]+name=(?:\"|\')viewport", text, re.I):
        problems.append("missing viewport <meta>")

    for tindex, table in enumerate(scan.tables, 1):
        if table["thead"] == 0:
            problems.append(f"table {tindex} has no <thead> — header row will not repeat across printed pages")

    for anchor in scan.anchors:
        if anchor and anchor not in scan.ids:
            problems.append(f'dead anchor: href="#{anchor}" has no matching id')

    return problems


def main():
    if len(sys.argv) != 2:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    path = Path(sys.argv[1])
    if not path.is_file():
        print(f"not a file: {path}", file=sys.stderr)
        sys.exit(2)
    problems = check(path)
    if problems:
        for p in problems:
            print(p)
        sys.exit(1)


if __name__ == "__main__":
    main()
