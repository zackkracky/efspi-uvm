#!/usr/bin/env python3
"""waveform.py IN.vcd OUT.png --window FROM:TO --signal PATH[=LABEL] ... [--note TIME=TEXT ...] [--title TEXT]

Draw part of a VCD as one annotated picture. OUT may also be .svg.

  waveform.py run.vcd docs/img/x.png --window 1.2us:1.6us --signal tb.u_dut.sclk=SCK \\
      --note "1250ns=MISO changes here" --title "..."

Times take fs, ps, ns, us or ms. Notes are numbered on the picture and explained below it.
Drawing goes through libcairo (Debian package libcairo2), no Python package needed.
"""
import argparse
import ctypes
import pathlib
import re
import sys

FS = {"fs": 1, "ps": 10**3, "ns": 10**6, "us": 10**9, "ms": 10**12, "s": 10**15}
INK, INK_2, GRID, WAVE, BAD, PAPER = "191919", "666666", "e7e7e7", "257de0", "dc3c3d", "ffffff"
WIDTH, MARGIN, ROW, WAVE_H = 1100, 20, 34, 18           # layout in points; the PNG has twice as many pixels


# VCD

def femtoseconds(text):
    number, unit = re.fullmatch(r"\s*([\d.]+)\s*([fpnum]?s)\s*", text).groups()
    return round(float(number) * FS[unit])


def read_vcd(path, wanted, end):
    """{signal: [(time in fs, bits)]} up to end."""
    ids, scope, scale, now, header = {}, [], None, 0, ""
    changes = {name: [] for name in wanted}
    with open(path) as f:
        for line in f:
            if line.startswith("$enddefinitions"):
                break
            header += line
        for word, body in re.findall(r"\$(\w+)\s+(.*?)\s*\$end", header, re.S):
            if word == "timescale":
                scale = femtoseconds(body)
            elif word == "scope":
                scope.append(body.split()[1])
            elif word == "upscope":
                scope.pop()
            elif word == "var":
                _, width, key, name, *_ = body.split()
                name = ".".join([*scope, re.sub(r"\[\d+:\d+\]$", "", name)])
                if name in changes:
                    ids.setdefault(key, []).append((name, int(width)))
        found = {name for names in ids.values() for name, _ in names}
        if unknown := [name for name in wanted if name not in found]:
            sys.exit(f"waveform: not in {path}: {', '.join(unknown)}")
        for line in f:
            if line[0] == "#":
                now = int(line[1:]) * scale
                if now > end:
                    break
            elif line[0] in "01xXzZbB":
                bits, key = line[1:].split() if line[0] in "bB" else (line[0], line[1:].strip())
                for name, width in ids.get(key, []):        # a VCD leaves out leading zeros
                    fill = "0" if bits[0] in "01" else bits[0].lower()
                    changes[name].append((now, bits.lower().rjust(width, fill)))
    return changes


def spans(changes, start, end):
    """[(from, to, bits)] covering the window; x before the first change."""
    value, at, out = "x", start, []
    for time, bits in changes:
        if time >= end:
            break
        if time > start and bits != value:
            if time > at:
                out.append((at, time, value))
            at = time
        value = bits
    return [*out, (at, end, value)]


# Drawing

class Canvas:
    """The few cairo calls needed here; sizes in points."""

    def __init__(self, path, width, height):
        self.lib, self.path = ctypes.CDLL("libcairo.so.2"), path
        for name in ("image_surface_create", "svg_surface_create", "create"):
            getattr(self.lib, f"cairo_{name}").restype = ctypes.c_void_p
        if path.suffix == ".svg":
            size = map(ctypes.c_double, (width, height))
            self.surface = self.lib.cairo_svg_surface_create(str(path).encode(), *size)
        else:
            self.surface = self.lib.cairo_image_surface_create(1, 2 * width, 2 * height)      # 1: RGB24
        self.surface = ctypes.c_void_p(self.surface)
        self.cr = ctypes.c_void_p(self.lib.cairo_create(self.surface))
        if path.suffix != ".svg":
            self.call("scale", 2, 2)
        self.shape([(0, 0), (width, 0), (width, height), (0, height)], PAPER)

    def call(self, name, *numbers):
        getattr(self.lib, f"cairo_{name}")(self.cr, *map(ctypes.c_double, numbers))

    def colour(self, rgb):
        self.call("set_source_rgb", *(int(rgb[i:i + 2], 16) / 255 for i in (0, 2, 4)))

    def path_to(self, points):
        for i, point in enumerate(points):
            self.call("line_to" if i else "move_to", *point)

    def line(self, points, rgb, width=1.0, dash=()):
        self.colour(rgb)
        self.call("set_line_width", width)
        self.lib.cairo_set_dash(self.cr, (ctypes.c_double * 2)(*dash), len(dash), ctypes.c_double(0))
        self.path_to(points)
        self.call("stroke")

    def shape(self, points, rgb):
        self.colour(rgb)
        self.path_to(points)
        self.call("fill")

    def dot(self, x, y, radius, rgb):
        self.colour(rgb)
        self.call("arc", x, y, radius, 0, 6.2832)
        self.call("fill")

    def text(self, x, y, string, rgb=INK, size=13, anchor=0.0, bold=False, mono=False):
        """anchor 0, 0.5 or 1: x is the left end, the middle or the right end. Returns the width."""
        self.lib.cairo_select_font_face(self.cr, b"monospace" if mono else b"sans-serif", 0, int(bold))
        self.call("set_font_size", size)
        extents = (ctypes.c_double * 6)()               # x/y bearing, width, height, x/y advance
        self.lib.cairo_text_extents(self.cr, string.encode(), extents)
        if rgb:
            self.colour(rgb)
            self.call("move_to", x - anchor * extents[4], y)
            self.lib.cairo_show_text(self.cr, string.encode())
        return extents[4]

    def save(self):
        if self.path.suffix != ".svg":
            self.lib.cairo_surface_write_to_png(self.surface, str(self.path).encode())
        self.lib.cairo_surface_finish(self.surface)
        if status := self.lib.cairo_status(self.cr):
            sys.exit(f"waveform: cairo status {status}")


def tick_step(window):
    """1, 2 or 5 times a power of ten, at most ten ticks."""
    return next(m * 10**e for e in range(18) for m in (1, 2, 5) if window / (m * 10**e) <= 10)


def show_time(fs, step):
    unit = next(u for u in ("ms", "us", "ns", "ps", "fs") if step >= FS[u] or u == "fs")
    return f"{fs / FS[unit]:g} {unit}"


def value(bits):
    """Hex for a bus, None when a bit is unknown."""
    return None if set(bits) - set("01") else f"{int(bits, 2):0{(len(bits) + 3) // 4}x}"


def draw(path, title, signals, traces, start, end, notes):
    height = MARGIN * 2 + 30 * bool(title) + 40 + ROW * len(signals) + 24 * len(notes) + 10
    c = Canvas(path, WIDTH, height)
    left = MARGIN + 16 + max(c.text(0, 0, label, None, mono=True) for _, label in signals)
    right, top = WIDTH - MARGIN, MARGIN + 30 * bool(title) + 40
    bottom = top + ROW * len(signals)

    def x(time):
        return left + (right - left) * (time - start) / (end - start)

    c.text(MARGIN, MARGIN + 14, title, size=16, bold=True)
    step = tick_step(end - start)
    for time in range(-(-start // step) * step, end + 1, step):
        c.line([(x(time), top - 4), (x(time), bottom)], GRID)
        anchor = 0.5 if left + 20 < x(time) < right - 20 else float(x(time) > left + 20)
        c.text(x(time), top - 24, show_time(time, step), INK_2, 11, anchor)

    for time, _ in notes:                               # before the traces, so the values stay readable
        c.line([(x(time), top - 6), (x(time), bottom)], INK_2, 1.5, (6, 4))

    for row, (name, label) in enumerate(signals):
        low = top + ROW * row + (ROW + WAVE_H) / 2
        high, middle, last = low - WAVE_H, low - WAVE_H / 2, None
        c.text(MARGIN, middle + 5, label, mono=True)
        for begin, finish, bits in spans(traces[name], start, end):
            a, b = x(begin), x(finish)
            if len(bits) == 1 and bits in "01":
                level = high if bits == "1" else low
                c.line([(a, level if last is None else last), (a, level), (b, level)], WAVE, 2)
                last = level
            elif set(bits) == {"z"}:
                c.line([(a, middle), (b, middle)], INK_2, 2)
                last = middle
            else:
                slope = min(3, (b - a) / 2)
                shape, known = [(a, middle), (a + slope, high), (b - slope, high), (b, middle),
                                (b - slope, low), (a + slope, low), (a, middle)], value(bits)
                c.line(shape, WAVE if known else BAD, 1.5)
                if c.text(0, 0, known or "x", None, 12, mono=True) + 8 < b - a:
                    c.text((a + b) / 2, middle + 4, known or "x", INK, 12, 0.5, mono=True)
                last = None

    for number, (time, note) in enumerate(notes, 1):
        y = bottom + 24 * number
        for cx, cy in ((x(time), top - 12), (MARGIN + 9, y - 5)):
            c.dot(cx, cy, 9, INK)
            c.text(cx, cy + 4, str(number), PAPER, 11, 0.5, bold=True)
        c.text(MARGIN + 26, y, f"{note} ({show_time(time, step)})")
    c.save()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("vcd", type=pathlib.Path)
    ap.add_argument("out", type=pathlib.Path)
    ap.add_argument("--window", required=True, metavar="FROM:TO")
    ap.add_argument("--signal", action="append", required=True, metavar="PATH[=LABEL]")
    ap.add_argument("--note", action="append", default=[], metavar="TIME=TEXT")
    ap.add_argument("--title", default="")
    args = ap.parse_args()

    start, end = map(femtoseconds, args.window.split(":"))
    signals = [(path, label or path.rsplit(".", 1)[-1])
               for path, _, label in (s.partition("=") for s in args.signal)]
    notes = [(femtoseconds(time), note) for time, _, note in (n.partition("=") for n in args.note)]
    if start >= end or any(not start <= time <= end for time, _ in notes):
        sys.exit("waveform: empty window, or a note outside it")
    draw(args.out, args.title, signals, read_vcd(args.vcd, [path for path, _ in signals], end), start, end, notes)
    print(f"waveform: {args.out} ({args.out.stat().st_size // 1024} kB)")


if __name__ == "__main__":
    main()
