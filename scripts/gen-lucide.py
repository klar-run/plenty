#!/usr/bin/env python3
"""Generate Sources/Headroom/Views/Icons/LucideIcons.swift from a lucide-react package.

Usage: python3 -I scripts/gen-lucide.py <path-to-lucide-react> <output.swift>

Every SVG element (path, circle, ellipse, rect, line, polyline, polygon) is flattened into
one string of absolute M/L/C/Z commands on Lucide's 24×24 grid. Arcs and quadratic curves
become cubic Béziers, so the Swift side only needs a tiny parser. The package files are
read as data. Nothing in them is executed.
"""
import math
import re
import sys
from pathlib import Path

# The icons Headroom uses. Add names here, then re-run.
ICONS = [
    "gauge", "memory-stick", "sparkles", "file-search", "history", "hard-drive", "cpu",
    "zap", "unplug", "trash-2", "scan-search", "shield-check", "eye", "undo-2", "user-round",
    "hand", "info", "lock", "lock-open", "check", "x", "package", "scroll-text",
    "triangle-alert", "circle-arrow-down", "file-cog", "file", "refresh-cw", "search", "cloud",
    "arrow-left-right", "shrink", "activity", "layers", "chevron-right", "circle-check",
    "circle-alert", "square-terminal", "folder-open", "copy", "settings", "trash", "files",
    "app-window", "gauge-circle", "circle-check-big", "plus", "globe", "code",
]

NUM = re.compile(r"[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?")


def fmt(v: float) -> str:
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


class PathData:
    """A tiny SVG path-data reader that handles compact arc flags ("a1 1 0 011 1")."""

    def __init__(self, d: str):
        self.s = d
        self.i = 0

    def skip(self):
        while self.i < len(self.s) and self.s[self.i] in " ,\t\n\r":
            self.i += 1

    def peek_command(self):
        self.skip()
        if self.i < len(self.s) and self.s[self.i].isalpha():
            return self.s[self.i]
        return None

    def command(self):
        c = self.peek_command()
        self.i += 1
        return c

    def has_number(self):
        self.skip()
        return self.i < len(self.s) and (self.s[self.i].isdigit() or self.s[self.i] in "+-.")

    def number(self) -> float:
        self.skip()
        m = NUM.match(self.s, self.i)
        if not m:
            raise ValueError(f"number expected at {self.i}: {self.s[self.i:self.i+12]!r}")
        self.i = m.end()
        return float(m.group())

    def flag(self) -> int:
        self.skip()
        ch = self.s[self.i]
        if ch not in "01":
            raise ValueError("arc flag expected")
        self.i += 1
        return int(ch)


def arc_to_cubics(x1, y1, rx, ry, phi_deg, large, sweep, x2, y2):
    """SVG spec F.6.5 endpoint → centre conversion, split into ≤90° cubic segments."""
    if rx == 0 or ry == 0 or (x1 == x2 and y1 == y2):
        return [("L", x2, y2)]
    phi = math.radians(phi_deg)
    cos_p, sin_p = math.cos(phi), math.sin(phi)
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p = cos_p * dx + sin_p * dy
    y1p = -sin_p * dx + cos_p * dy
    rx, ry = abs(rx), abs(ry)
    lam = (x1p ** 2) / (rx ** 2) + (y1p ** 2) / (ry ** 2)
    if lam > 1:
        rx *= math.sqrt(lam)
        ry *= math.sqrt(lam)
    num = rx ** 2 * ry ** 2 - rx ** 2 * y1p ** 2 - ry ** 2 * x1p ** 2
    den = rx ** 2 * y1p ** 2 + ry ** 2 * x1p ** 2
    coef = math.sqrt(max(0.0, num / den)) if den else 0.0
    if large == sweep:
        coef = -coef
    cxp = coef * rx * y1p / ry
    cyp = -coef * ry * x1p / rx
    cx = cos_p * cxp - sin_p * cyp + (x1 + x2) / 2
    cy = sin_p * cxp + cos_p * cyp + (y1 + y2) / 2

    def angle(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a

    theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
    dtheta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not sweep and dtheta > 0:
        dtheta -= 2 * math.pi
    elif sweep and dtheta < 0:
        dtheta += 2 * math.pi

    segments = max(1, int(math.ceil(abs(dtheta) / (math.pi / 2) - 1e-9)))
    delta = dtheta / segments
    t = 4 / 3 * math.tan(delta / 4)
    out = []
    th = theta1
    for _ in range(segments):
        c1, s1 = math.cos(th), math.sin(th)
        c2, s2 = math.cos(th + delta), math.sin(th + delta)
        p1 = (c1 - t * s1, s1 + t * c1)
        p2 = (c2 + t * s2, s2 - t * c2)
        p3 = (c2, s2)

        def tr(p):
            x, y = p[0] * rx, p[1] * ry
            return (cos_p * x - sin_p * y + cx, sin_p * x + cos_p * y + cy)

        a, b, c = tr(p1), tr(p2), tr(p3)
        out.append(("C", a[0], a[1], b[0], b[1], c[0], c[1]))
        th += delta
    return out


def normalize(d: str):
    p = PathData(d)
    out = []
    x = y = sx = sy = 0.0
    last_c2 = None   # last cubic control point, for S
    last_q = None    # last quadratic control point, for T
    cmd = None
    while True:
        nxt = p.peek_command()
        if nxt:
            cmd = p.command()
        elif not p.has_number():
            break
        if cmd is None:
            break
        rel = cmd.islower()
        C = cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        if C == "Z":
            out.append(("Z",))
            x, y = sx, sy
            last_c2 = last_q = None
            cmd = None
            continue
        if C == "M":
            x, y = ox + p.number(), oy + p.number()
            sx, sy = x, y
            out.append(("M", x, y))
            cmd = "l" if rel else "L"  # implicit lineto after moveto
            last_c2 = last_q = None
        elif C == "L":
            x, y = ox + p.number(), oy + p.number()
            out.append(("L", x, y))
            last_c2 = last_q = None
        elif C == "H":
            x = ox + p.number()
            out.append(("L", x, y))
            last_c2 = last_q = None
        elif C == "V":
            y = oy + p.number()
            out.append(("L", x, y))
            last_c2 = last_q = None
        elif C == "C":
            x1, y1 = ox + p.number(), oy + p.number()
            x2, y2 = ox + p.number(), oy + p.number()
            x, y = ox + p.number(), oy + p.number()
            out.append(("C", x1, y1, x2, y2, x, y))
            last_c2, last_q = (x2, y2), None
        elif C == "S":
            x1, y1 = (2 * x - last_c2[0], 2 * y - last_c2[1]) if last_c2 else (x, y)
            x2, y2 = ox + p.number(), oy + p.number()
            x, y = ox + p.number(), oy + p.number()
            out.append(("C", x1, y1, x2, y2, x, y))
            last_c2, last_q = (x2, y2), None
        elif C in ("Q", "T"):
            if C == "Q":
                qx, qy = ox + p.number(), oy + p.number()
            else:
                qx, qy = (2 * x - last_q[0], 2 * y - last_q[1]) if last_q else (x, y)
            ex, ey = ox + p.number(), oy + p.number()
            out.append(("C", x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y),
                        ex + 2 / 3 * (qx - ex), ey + 2 / 3 * (qy - ey), ex, ey))
            x, y = ex, ey
            last_q, last_c2 = (qx, qy), None
        elif C == "A":
            rx, ry, rot = p.number(), p.number(), p.number()
            large, sweep = p.flag(), p.flag()
            ex, ey = ox + p.number(), oy + p.number()
            out.extend(arc_to_cubics(x, y, rx, ry, rot, large, sweep, ex, ey))
            x, y = ex, ey
            last_c2 = last_q = None
        else:
            raise ValueError(f"unsupported command {cmd}")
    return out


def ellipse(cx, cy, rx, ry):
    k = 0.5522847498
    return [
        ("M", cx + rx, cy),
        ("C", cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry),
        ("C", cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy),
        ("C", cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry),
        ("C", cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy),
        ("Z",),
    ]


def rect(x, y, w, h, rx, ry):
    if rx <= 0 and ry <= 0:
        return [("M", x, y), ("L", x + w, y), ("L", x + w, y + h), ("L", x, y + h), ("Z",)]
    rx = min(rx or ry, w / 2)
    ry = min(ry or rx, h / 2)
    d = (f"M{x + rx} {y}H{x + w - rx}A{rx} {ry} 0 0 1 {x + w} {y + ry}V{y + h - ry}"
         f"A{rx} {ry} 0 0 1 {x + w - rx} {y + h}H{x + rx}A{rx} {ry} 0 0 1 {x} {y + h - ry}"
         f"V{y + ry}A{rx} {ry} 0 0 1 {x + rx} {y}Z")
    return normalize(d)


ELEMENT = re.compile(r'\[\s*"(\w+)"\s*,\s*\{(.*?)\}\s*\]', re.S)
ATTR = re.compile(r'(\w+):\s*"([^"]*)"')


def icon_commands(js: str):
    node = js[js.index("__iconNode"):]
    ops = []
    for tag, attrs in ELEMENT.findall(node):
        a = {k: v for k, v in ATTR.findall(attrs)}
        f = lambda k, default=0.0: float(a.get(k, default))
        if tag == "path":
            ops += normalize(a["d"])
        elif tag == "circle":
            ops += ellipse(f("cx"), f("cy"), f("r"), f("r"))
        elif tag == "ellipse":
            ops += ellipse(f("cx"), f("cy"), f("rx"), f("ry"))
        elif tag == "rect":
            ops += rect(f("x"), f("y"), f("width"), f("height"), f("rx"), f("ry", a.get("rx", 0)))
        elif tag == "line":
            ops += [("M", f("x1"), f("y1")), ("L", f("x2"), f("y2"))]
        elif tag in ("polyline", "polygon"):
            pts = [float(n) for n in NUM.findall(a["points"])]
            pairs = list(zip(pts[0::2], pts[1::2]))
            ops += [("M", *pairs[0])] + [("L", *pt) for pt in pairs[1:]]
            if tag == "polygon":
                ops.append(("Z",))
        else:
            raise ValueError(f"unsupported element {tag}")
    return " ".join(op[0] + (" " + " ".join(fmt(v) for v in op[1:]) if len(op) > 1 else "") for op in ops)


def main():
    package, output = Path(sys.argv[1]), Path(sys.argv[2])
    icons_dir = package / "dist" / "esm" / "icons"
    version = re.search(r'"version":\s*"([^"]+)"', (package / "package.json").read_text()).group(1)
    lines = []
    missing = []
    for name in ICONS:
        f = icons_dir / f"{name}.js"
        if not f.exists():
            missing.append(name)
            continue
        text = f.read_text()
        # Renamed icons are re-exports: `export { default } from './circle-gauge.js';`
        alias = re.search(r"export \{ default \} from '\./([\w-]+)\.js'", text)
        if alias:
            text = (icons_dir / f"{alias.group(1)}.js").read_text()
        lines.append(f'        "{name}": "{icon_commands(text)}",')
    if missing:
        sys.exit(f"Missing icons in lucide {version}: {', '.join(missing)}")

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(
        "// Generated by scripts/gen-lucide.py from lucide-react " + version + ". Do not edit.\n"
        "// Lucide icons © Lucide Contributors, ISC License (see THIRD-PARTY-NOTICES.md).\n"
        "// Each value is absolute M/L/C/Z path commands on a 24×24 grid, drawn as 2-unit strokes.\n\n"
        "enum LucideData {\n"
        "    static let icons: [String: String] = [\n"
        + "\n".join(lines) + "\n"
        "    ]\n"
        "}\n")
    print(f"Wrote {len(lines)} icons from lucide {version} to {output}")


if __name__ == "__main__":
    main()
