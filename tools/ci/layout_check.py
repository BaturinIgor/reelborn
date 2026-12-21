#!/usr/bin/env python3
"""Machine check of the CI screenshots' layout dumps (R11).

The app writes NN.json beside every NN.png in -shot mode (Reelborn/Game/LayoutDump.swift): every visible text,
button, art sprite and large plain-colour sprite with its rectangle in points (origin top-left, like the picture).
This script reads every dump under <shots_dir> and reports:

  OVERLAP    two texts whose ink overlaps by more than 2 pt in both axes (and are not copies of one text)
  OFFSCREEN  text that leaves the screen
  EDGE       text closer than 8 pt to a screen edge
  SMALL      text drawn under 12 pt (font size x accumulated scale)
  BADTEXT    text with "…", "(null)" or an unfilled "%@"
  BUTTON     text that crosses a button's edge and does not belong to that button

Lines look like:  squad/05: OVERLAP "24" × "×1.0" 14×9 pt
The same problem on several frames of one shot is printed once, with the other frames listed.
tools/ci/layout_allow.txt holds regexes (one per line) for lines that are known to be fine.

Usage: layout_check.py <shots_dir> [--strict] [--no-report] [--allow FILE]
       layout_check.py --selftest
Exit code is 0 (1 only with --strict and issues, or a failed --selftest). Last line: LAYOUT ISSUES: N
"""
import json
import os
import re
import sys

# ---- thresholds (points) ----
EDGE = 8.0            # text must stay this far from every screen edge
OVERLAP = 2.0         # texts may overlap by up to this much in one axis
MIN_PT = 12.0         # smallest text allowed
PT_EPS = 0.05         # rounding slack for MIN_PT
MIN_ALPHA = 0.35      # fainter nodes are fading in or out: not checked
DUP_DIST = 6.0        # same text with centres this close = one text drawn twice (echo, ghost, shadow)
OVERLAY_COVER = 0.6   # a plain-colour sprite over this share of the screen is a dim behind a popup
OVERLAY_ALPHA = 0.4
INK_TOP = 1.0         # share of the "ascender - cap height" gap cut from the top of a text box
INK_BOTTOM = 0.6      # share of the "descender + leading" gap cut from the bottom
TALL_SCRIPTS = {"th", "ja", "ko", "zh-Hans", "zh-Hant"}   # marks above the cap height: cut less from the top
INK_TOP_TALL = 0.5
BAD_TEXT = [("…", "…"), ("(null)", "(null)"), ("%@", "%@")]
BAD_FORMAT = re.compile(r"%\d+\$[@ds]")

ORDER = ["OVERLAP", "BUTTON", "OFFSCREEN", "EDGE", "SMALL", "BADTEXT"]


def clip(text, n=40):
    t = " ".join(str(text).split())
    return t if len(t) <= n else t[: n - 1] + "~"


def ink(item, lang):
    """The part of a text box that holds ink: [x0, y0, x1, y1]."""
    x, y, w, h = item["r"]
    top = bottom = 0.0
    m = item.get("m")
    if m and not item.get("rot") and h > 0:
        top = m[0] * (INK_TOP_TALL if lang in TALL_SCRIPTS else INK_TOP)
        bottom = m[1] * INK_BOTTOM
        if top + bottom > 0.6 * h:          # never cut a box to less than 40 % of its height
            k = 0.6 * h / (top + bottom)
            top, bottom = top * k, bottom * k
    return [x, y + top, x + w, y + h - bottom]


def box(item):
    x, y, w, h = item["r"]
    return [x, y, x + w, y + h]


def inter(a, b):
    return min(a[2], b[2]) - max(a[0], b[0]), min(a[3], b[3]) - max(a[1], b[1])


def inside(a, b, tol=1.0):
    """a lies inside b."""
    return a[0] >= b[0] - tol and a[1] >= b[1] - tol and a[2] <= b[2] + tol and a[3] <= b[3] + tol


def centre(a):
    return (a[0] + a[2]) / 2, (a[1] + a[3]) / 2


def depth(item):
    return (item.get("z", 0), item.get("o", 0))


def same_text_copy(a, b, ra, rb):
    if a.get("t") != b.get("t"):
        return False
    (ax, ay), (bx, by) = centre(ra), centre(rb)
    if abs(ax - bx) <= DUP_DIST and abs(ay - by) <= DUP_DIST:
        return True
    # a ghost of the same text growing or shrinking around the same spot
    return (rb[0] <= ax <= rb[2] and rb[1] <= ay <= rb[3]) or (ra[0] <= bx <= ra[2] and ra[1] <= by <= ra[3])


def check(dump):
    """Returns (issues, notes): lists of (kind, key, message, size)."""
    W, H = float(dump.get("w", 0)), float(dump.get("h", 0))
    lang = dump.get("lang", "en")
    items = [i for i in dump.get("items", []) if isinstance(i.get("r"), list) and len(i["r"]) == 4]
    texts = [i for i in items if i.get("k") == "text" and i.get("a", 1) >= MIN_ALPHA and str(i.get("t", "")).strip()]
    buttons = [i for i in items if i.get("k") == "button" and i.get("a", 1) >= MIN_ALPHA]
    arts = [i for i in items if i.get("k") == "art" and i.get("a", 1) >= MIN_ALPHA]
    overlays = sorted(depth(i) for i in items if i.get("k") == "fill" and i.get("ca", 0) >= OVERLAY_ALPHA
                      and W * H > 0 and i["r"][2] * i["r"][3] >= OVERLAY_COVER * W * H)

    def level(i):   # how many dims lie under the item: texts on different levels are not on screen "together"
        d = depth(i)
        return sum(1 for o in overlays if o < d)

    issues, notes = [], []
    inks = [ink(t, lang) for t in texts]
    levels = [level(t) for t in texts]

    for n, t in enumerate(texts):
        txt, r = str(t["t"]), inks[n]
        q = '"%s"' % clip(txt)
        # (d) broken text
        for needle, name in BAD_TEXT:
            if needle in txt:
                issues.append(("BADTEXT", (q, name), 'BADTEXT %s contains "%s"' % (q, name), 0))
        if BAD_FORMAT.search(txt):
            issues.append(("BADTEXT", (q, "format"), "BADTEXT %s contains an unfilled format" % q, 0))
        # (c) too small
        pt = t.get("pt")
        if pt is not None and pt < MIN_PT - PT_EPS:
            issues.append(("SMALL", q, "SMALL %s %.1f pt" % (q, pt), MIN_PT - pt))
        if t.get("crop"):
            continue          # inside a crop node (a reel window): its clipped part is not on screen
        # (b) off the screen, or too close to an edge
        if W > 0 and H > 0:
            out = max(-r[0], -r[1], r[2] - W, r[3] - H)
            if out > 0.5:
                issues.append(("OFFSCREEN", q, "OFFSCREEN %s by %.0f pt" % (q, out), out))
            else:
                gaps = {"left": r[0], "top": r[1], "right": W - r[2], "bottom": H - r[3]}
                side = min(gaps, key=gaps.get)
                if gaps[side] < EDGE - 0.05:
                    issues.append(("EDGE", (q, side), "EDGE %s %.0f pt from the %s edge" % (q, max(0, gaps[side]), side),
                                   EDGE - gaps[side]))
        # (e) text over a button it does not belong to
        for b in buttons:
            if t.get("b") == b.get("id") or level(b) != levels[n]:
                continue
            rb = box(b)
            iw, ih = inter(r, rb)
            if iw <= OVERLAP or ih <= OVERLAP:
                continue
            # a text on its own plate (a badge drawn between the button and the text) belongs to the plate
            if any(depth(b) < depth(s) < depth(t) and inside(r, box(s), 2.0) for s in arts):
                continue
            bq = '"%s"' % clip(b.get("t", "") or "button")
            if inside(r, rb):
                notes.append(("ONBUTTON", (q, bq), "ONBUTTON %s lies on button %s without being its child" % (q, bq), 0))
            else:
                issues.append(("BUTTON", (q, bq), "BUTTON %s × button %s %.0f×%.0f pt" % (q, bq, iw, ih), iw * ih))

    # (a) two texts on top of each other
    for i in range(len(texts)):
        if texts[i].get("crop"):
            continue
        for j in range(i + 1, len(texts)):
            if texts[j].get("crop") or levels[i] != levels[j]:
                continue
            iw, ih = inter(inks[i], inks[j])
            if iw <= OVERLAP or ih <= OVERLAP:
                continue
            if same_text_copy(texts[i], texts[j], inks[i], inks[j]):
                continue
            a, b = '"%s"' % clip(texts[i]["t"]), '"%s"' % clip(texts[j]["t"])
            issues.append(("OVERLAP", tuple(sorted((a, b))), "OVERLAP %s × %s %.0f×%.0f pt" % (a, b, iw, ih), iw * ih))
    return issues, notes


def load_allow(path):
    out = []
    if path and os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#"):
                    try:
                        out.append(re.compile(line))
                    except re.error as e:
                        print("layout_allow: bad regex %r: %s" % (line, e))
    return out


def find_dumps(root):
    found = []
    for base, dirs, files in os.walk(root):
        dirs.sort()
        for name in sorted(files):
            if not name.endswith(".json"):
                continue
            path = os.path.join(base, name)
            try:
                with open(path, encoding="utf-8") as f:
                    data = json.load(f)
            except (OSError, ValueError):
                continue
            if isinstance(data, dict) and "items" in data and "scene" in data:
                rel = os.path.relpath(path, root)[: -len(".json")].replace(os.sep, "/")
                found.append((rel, data))
    return found


def run(root, allow):
    """Returns (lines, count, summary) for every dump under root."""
    dumps = find_dumps(root)
    grouped = {}          # (shot, kind, key) -> [first frame, message, size, other frames]
    noted = {}
    counts = {}           # shot -> (max nodes, max acting)
    for rel, data in dumps:
        shot, frame = (rel.rsplit("/", 1) + [""])[:2] if "/" in rel else ("", rel)
        n0, a0 = counts.get(shot, (0, 0))
        counts[shot] = (max(n0, int(data.get("nodes", 0))), max(a0, int(data.get("acting", 0))))
        issues, notes = check(data)
        for bucket, found in ((grouped, issues), (noted, notes)):
            for kind, key, msg, size in found:
                g = bucket.get((shot, kind, key))
                if g is None:
                    bucket[(shot, kind, key)] = [frame, msg, size, []]
                else:
                    g[3].append(frame)
                    if size > g[2]:
                        g[1], g[2] = msg, size

    def render(bucket):
        rows = []
        for (shot, kind, key), (frame, msg, size, more) in bucket.items():
            where = (shot + "/" if shot else "") + frame
            line = "%s: %s" % (where, msg)
            if more:
                line += "  [also %s]" % ",".join(more[:8]) + ("…" if len(more) > 8 else "")
            rows.append((ORDER.index(kind) if kind in ORDER else 99, shot, frame, line, kind))
        rows.sort()
        return rows

    lines, kinds, allowed = [], {}, 0
    for _, _, _, line, kind in render(grouped):
        if any(rx.search(line) for rx in allow):
            allowed += 1
            continue
        lines.append(line)
        kinds[kind] = kinds.get(kind, 0) + 1
    count = len(lines)
    note_lines = ["note " + line for _, _, _, line, _ in render(noted) if not any(rx.search(line) for rx in allow)]
    tail = []
    if note_lines:
        tail += ["", "Notes (not counted):"] + note_lines
    busiest = sorted(counts.items(), key=lambda kv: -kv[1][0])[:8]
    if busiest and busiest[0][1][0] > 0:
        tail += ["", "Busiest screens (largest node tree, most nodes with running actions):"]
        tail += ["  %-28s %5d nodes  %4d acting" % (k or ".", v[0], v[1]) for k, v in busiest]
    summary = "%d dumps checked, %d allowed by layout_allow.txt" % (len(dumps), allowed)
    if kinds:
        summary += "; " + ", ".join("%s %d" % (k, kinds[k]) for k in ORDER if k in kinds)
    return lines + tail + ["", summary, "LAYOUT ISSUES: %d" % count], count, len(dumps)


def selftest(here):
    root = os.path.join(here, "fixtures")
    expect = {"clean": None, "bad_overlap": "OVERLAP", "bad_offscreen": "OFFSCREEN", "bad_edge": "EDGE",
              "bad_small": "SMALL", "bad_text": "BADTEXT", "bad_button": "BUTTON"}
    ok = True
    for name, kind in expect.items():
        folder = os.path.join(root, name)
        lines, count, dumps = run(folder, [])
        found = [l for l in lines if any((": " + k + " ") in l for k in ORDER)]
        good = dumps > 0 and ((kind is None and count == 0) or
                              (kind is not None and count >= 1 and all((": " + kind + " ") in l for l in found)))
        ok = ok and good
        print("%-14s %s  (%d dumps, %d issues)" % (name, "ok" if good else "FAILED", dumps, count))
        for l in found:
            print("    " + l)
    print("SELFTEST " + ("OK" if ok else "FAILED"))
    return 0 if ok else 1


def main(argv):
    here = os.path.dirname(os.path.abspath(__file__))
    if "--selftest" in argv:
        return selftest(here)
    args = [a for a in argv if not a.startswith("--")]
    if not args:
        print(__doc__)
        return 0
    root = args[0]
    allow_path = os.path.join(here, "layout_allow.txt")
    if "--allow" in argv and argv.index("--allow") + 1 < len(argv):
        allow_path = argv[argv.index("--allow") + 1]
        args = [a for a in args if a != allow_path]
        root = args[0] if args else root
    lines, count, dumps = run(root, load_allow(allow_path))
    if dumps == 0:
        lines.insert(0, "no layout dumps (*.json with items) under %s" % root)
    text = "\n".join(lines) + "\n"
    sys.stdout.write(text)
    if "--no-report" not in argv:
        try:
            with open(os.path.join(root, "layout_report.txt"), "w", encoding="utf-8") as f:
                f.write(text)
        except OSError as e:
            print("could not write layout_report.txt: %s" % e)
    return 1 if ("--strict" in argv and count > 0) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
