"""Turns the CurseForge description (docs/CURSEFORGE.md) into a web page to copy from.

CurseForge's description editor is a rich-text editor: pasted Markdown shows raw ** and |,
but text copied from a web page keeps its formatting. This writes
build/curseforge_description.html with two buttons, "Copy summary" and "Copy description",
and opens it in the browser. Standard library only.

    python -I scripts/curseforge_html.py            # write the page and open it
    python -I scripts/curseforge_html.py --no-open  # write it only

How docs/CURSEFORGE.md is read:
- Everything after the first "---" line is the page.
- The summary (the line under the project name on CurseForge) is a "> " quote line if there
  is one, else the italic line right under the "# " title.
- The description is the rest, headed by the "# " title (the project name); only the
  summary line is left out, as CurseForge shows the summary in its own place.
- Markdown understood: # / ## / ### headings, "- " lists, | tables | (first row as headers,
  the |---| row skipped), paragraphs, **bold**, *italic*, `code`, [text](url) links and bare
  https:// addresses. HTML is escaped first.
"""
import argparse
import html
import pathlib
import re
import sys
import webbrowser

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs" / "CURSEFORGE.md"
OUT = ROOT / "build" / "curseforge_description.html"

LINK_STYLE = "color:#0b5cad;"
CODE_STYLE = "font-family:Consolas,monospace;background:#f1f1f1;padding:0 3px;"


def split_source(text):
    """(summary, description lines) from the Markdown file."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip() == "---":
            lines = lines[i + 1:]
            break
    else:
        sys.exit("No '---' line in %s: nothing to convert." % SOURCE)
    summary, body = None, []
    after_title = False
    for line in lines:
        s = line.strip()
        if summary is None and s.startswith("> "):
            summary = s[2:].strip()
            continue
        if s.startswith("# ") and not any(b.strip() for b in body):
            after_title = True  # the project name: kept as the description's header (Austin, 2026-12-01)
            body.append(line)
            continue
        if after_title and summary is None and s and re.fullmatch(r"\*[^*].*[^*]\*|_[^_].*[^_]_", s):
            summary = s[1:-1].strip()
            after_title = False
            continue
        if s:
            after_title = False
        body.append(line)
    while body and not body[0].strip():
        body.pop(0)
    return summary, body


def inline(text):
    """Escape, then turn inline Markdown into HTML."""
    text = html.escape(text, quote=True)
    kept = []

    def keep(fragment):
        kept.append(fragment)
        return "\x00%d\x00" % (len(kept) - 1)

    text = re.sub(r"`([^`]+)`", lambda m: keep('<code style="%s">%s</code>' % (CODE_STYLE, m.group(1))), text)
    text = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)",
                  lambda m: keep('<a href="%s" style="%s">%s</a>' % (m.group(2), LINK_STYLE, m.group(1))), text)
    text = re.sub(r"(?<![\"=])(https?://[^\s<]+?)(?=[.,;:!?)]?(\s|$))",
                  lambda m: keep('<a href="%s" style="%s">%s</a>' % (m.group(1), LINK_STYLE, m.group(1))), text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<em>\1</em>", text)
    return re.sub(r"\x00(\d+)\x00", lambda m: kept[int(m.group(1))], text)


def table(rows):
    def cells(row):
        return [c.strip() for c in row.strip().strip("|").split("|")]
    out = ['<table style="border-collapse:collapse;margin:8px 0;">']
    head, rest = rows[0], [r for r in rows[1:] if not re.fullmatch(r"\s*\|?[\s:|-]+\|?\s*", r)]
    td = "border:1px solid #ccc;padding:4px 8px;text-align:left;"
    out.append("<tr>" + "".join('<th style="%s">%s</th>' % (td, inline(c)) for c in cells(head)) + "</tr>")
    for r in rest:
        out.append("<tr>" + "".join('<td style="%s">%s</td>' % (td, inline(c)) for c in cells(r)) + "</tr>")
    out.append("</table>")
    return "\n".join(out)


def blocks(lines):
    """Markdown lines -> HTML."""
    out, para, items, rows = [], [], [], []

    def flush():
        if para:
            out.append("<p>%s</p>" % inline(" ".join(p.strip() for p in para)))
            para.clear()
        if items:
            out.append("<ul>\n%s\n</ul>" % "\n".join("<li>%s</li>" % inline(i) for i in items))
            items.clear()
        if rows:
            out.append(table(rows))
            rows.clear()

    for line in lines:
        s = line.strip()
        m = re.match(r"(#{1,3})\s+(.*)", s)
        if not s:
            flush()
        elif m:
            flush()
            level = len(m.group(1))
            out.append("<h%d>%s</h%d>" % (level, inline(m.group(2)), level))
        elif s.startswith("- "):
            if para or rows:
                flush()
            items.append(s[2:])
        elif s.startswith("|"):
            if para or items:
                flush()
            rows.append(s)
        else:
            if items or rows:
                flush()
            para.append(s)
    flush()
    return "\n".join(out)


PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>CurseForge description</title>
</head>
<body style="margin:0;font-family:Segoe UI,Arial,sans-serif;font-size:15px;line-height:1.5;color:#222;background:#fff;">
<div style="position:sticky;top:0;background:#f4f4f4;border-bottom:1px solid #ccc;padding:10px 16px;display:flex;gap:10px;align-items:center;">
  <button type="button" data-copy="summary" style="padding:6px 14px;font-size:14px;cursor:pointer;">Copy summary</button>
  <button type="button" data-copy="description" style="padding:6px 14px;font-size:14px;cursor:pointer;">Copy description</button>
  <span id="status" style="color:#2a7a2a;font-weight:bold;"></span>
  <span style="margin-left:auto;color:#666;font-size:13px;">Made from docs/CURSEFORGE.md</span>
</div>
<div style="max-width:860px;margin:0 auto;padding:8px 16px 40px;">
<h2 style="color:#666;font-size:14px;text-transform:uppercase;margin:18px 0 4px;">Summary</h2>
<div id="summary" style="border:1px dashed #bbb;padding:8px 12px;">%(summary)s</div>
<h2 style="color:#666;font-size:14px;text-transform:uppercase;margin:24px 0 4px;">Description</h2>
<div id="description" style="border:1px dashed #bbb;padding:4px 16px;">
%(description)s
</div>
</div>
<script>
document.querySelectorAll("button[data-copy]").forEach(function (button) {
  button.addEventListener("click", function () {
    var part = document.getElementById(button.getAttribute("data-copy"));
    var range = document.createRange();
    range.selectNodeContents(part);
    var selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    var ok = false;
    try { ok = document.execCommand("copy"); } catch (e) { ok = false; }
    var status = document.getElementById("status");
    status.textContent = ok ? "Copied" : "Press Ctrl+C";
    status.style.color = ok ? "#2a7a2a" : "#b04000";
    if (ok) { setTimeout(function () { selection.removeAllRanges(); }, 400); }
  });
});
</script>
</body>
</html>
"""


def build():
    summary, body = split_source(SOURCE.read_text(encoding="utf-8"))
    if summary is None:
        print("Note: no summary line found (a '> ' line, or an italic line under the title).")
    page = PAGE % {"summary": inline(summary or ""), "description": blocks(body)}
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(page, encoding="utf-8")
    return summary, body, page


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--no-open", action="store_true", help="write the page without opening it")
    args = parser.parse_args()
    build()
    print("Wrote", OUT)
    if not args.no_open:
        webbrowser.open(OUT.as_uri())


if __name__ == "__main__":
    main()
