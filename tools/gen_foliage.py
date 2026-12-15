#!/usr/bin/env python3
"""Генерирует текстуры-карточки листвы (RGBA PNG) для процедурных деревьев.

Цвет берётся из настоящей фотографии листвы Poly Haven (island_tree_02_leaves_diff),
форма листьев и хвоинок рисуется здесь. Результат: assets/source/foliage/*.png
Запуск: python3 tools/fetch_assets.py && python3 tools/gen_foliage.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/external/models/island_tree_02/textures/island_tree_02_leaves_diff_1k.jpg"
OUT = ROOT / "assets/source/foliage"
N = 1024


def leaf_shape(draw, cx, cy, length, width, angle, fill):
    pts = []
    for k in range(24):
        t = k / 23
        # контур листа: заострённый эллипс
        x = (t - 0.5) * length
        w = width * math.sin(math.pi * t) ** 0.8 * 0.5
        pts.append((x, w))
    pts += [(x, -w) for x, w in reversed(pts)]
    ca, sa = math.cos(angle), math.sin(angle)
    draw.polygon([(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts], fill=fill)


def palette(src: Image.Image, dark: float = 1.0) -> list:
    """Оттенки листвы с фотографии: только яркие зелёные пиксели (без тёмных просветов)."""
    small = src.convert("RGB").resize((128, 128))
    cols = []
    for r, g, b in small.getdata():
        lum = 0.3 * r + 0.59 * g + 0.11 * b
        if lum > 55 and g >= r * 0.9 and g >= b:
            cols.append((int(r * dark), int(g * dark), int(b * dark)))
    return cols


def broadleaf(src: Image.Image, rnd: random.Random) -> Image.Image:
    pal = palette(src)
    out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    # Ветка-«кисть»: листья растут от центра к краям, гуще в центре
    for _ in range(420):
        r = rnd.random() ** 0.6 * N * 0.46
        a = rnd.random() * math.tau
        cx = N / 2 + math.cos(a) * r
        cy = N / 2 + math.sin(a) * r * 0.85
        length = rnd.uniform(70, 120)
        c = rnd.choice(pal)
        # глубже в кроне — темнее (самозатенение)
        k = 0.65 + 0.45 * (r / (N * 0.46))
        leaf_shape(d, cx, cy, length, length * rnd.uniform(0.38, 0.5), a + rnd.uniform(-0.6, 0.6),
                   (min(255, int(c[0] * k)), min(255, int(c[1] * k)), min(255, int(c[2] * k)), 255))
    return out.filter(ImageFilter.GaussianBlur(0.5))


def needles(src: Image.Image, rnd: random.Random) -> Image.Image:
    pal = [(int(r * 0.55), int(g * 0.62), int(b * 0.5)) for r, g, b in palette(src)]  # хвоя темнее и холоднее
    out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    twig = (70, 52, 34, 255)
    # Еловая лапа: центральная веточка вниз по диагонали, от неё хвоинки
    for branch in range(7):
        x0 = N * 0.5 + rnd.uniform(-60, 60)
        y0 = N * 0.06 + branch * N * 0.13
        ang = math.pi / 2 + rnd.uniform(-0.25, 0.25)
        seg = N * 0.5
        x1, y1 = x0 + math.cos(ang) * seg * 0.2, y0 + math.sin(ang) * seg * 0.2
        for side in (-1, 1):
            bx = x0
            by = y0
            sa = ang + side * rnd.uniform(0.9, 1.25)
            blen = rnd.uniform(0.3, 0.46) * N
            d.line([(bx, by), (bx + math.cos(sa) * blen, by + math.sin(sa) * blen)], fill=twig, width=6)
            for k in range(60):
                t = k / 59
                px = bx + math.cos(sa) * blen * t
                py = by + math.sin(sa) * blen * t
                for s2 in (-1, 1):
                    na = sa + s2 * rnd.uniform(0.6, 1.1)
                    nl = rnd.uniform(26, 48) * (1.0 - t * 0.5)
                    c = rnd.choice(pal)
                    d.line([(px, py), (px + math.cos(na) * nl, py + math.sin(na) * nl)], fill=c + (255,), width=3)
        d.line([(x0, y0), (x1, y1)], fill=twig, width=7)
    return out.filter(ImageFilter.GaussianBlur(0.4))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    src = Image.open(SRC)
    rnd = random.Random(42)
    broadleaf(src, rnd).save(OUT / "leaf_card.png", optimize=True)
    needles(src, rnd).save(OUT / "needle_card.png", optimize=True)
    for f in sorted(OUT.glob("*.png")):
        print(f.relative_to(ROOT), f.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
