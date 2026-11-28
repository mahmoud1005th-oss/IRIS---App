#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""يولّد أيقونات وسبلاش عالية الجودة لآيرس من assets/logo.png (الماستر 1024px).

المخرجات:
  assets/icon/icon_2048.png   ماستر 2048 لأيقونة اللانشر (داون سامبل نظيف)
  assets/icon/adaptive_fg.png مقدمة الأيقونة التكيفية: اللوجو شفاف الخلفية داخل منطقة الأمان
  assets/icon/splash.png      سبلاش نيتيف: اللوجو متمركز على خلفية سوداء
  assets/icon/splash_fg.png   سبلاش أندرويد 12+: لوجو شفاف متمركز
"""
import os
from PIL import Image, ImageFilter, ImageDraw, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets', 'logo.png')
OUT = os.path.join(ROOT, 'assets', 'icon')
BLACK = (0, 0, 0)
ACCENT = (157, 185, 206)   # #9DB9CE
BG_TOP = (14, 22, 31)
BG_EDGE = (3, 6, 9)


def load_logo_art():
    """يرجع اللوجو RGBA: خطوط بيضاء وألفا من الإضاءة، مقصوص على المحتوى ومربع."""
    im = Image.open(SRC).convert('L')
    bbox = im.point(lambda v: 255 if v > 24 else 0).getbbox()
    if bbox:
        im = im.crop(bbox)
    # خليها مربعة بالتوسيع من المركز عشان الريسايز ما يبوظش النسبة
    w, h = im.size
    side = max(w, h)
    sq = Image.new('L', (side, side), 0)
    sq.paste(im, ((side - w) // 2, (side - h) // 2))
    art = Image.new('RGBA', (side, side), (255, 255, 255, 0))
    art.putalpha(sq)
    return art


def upscale(art, size):
    a = art.resize((size, size), Image.LANCZOS)
    return a.filter(ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))


def place(art, size, fill_ratio, bg):
    canvas = Image.new('RGBA', (size, size), bg)
    target = int(size * fill_ratio)
    a = upscale(art, target)
    off = (size - target) // 2
    canvas.paste(a, (off, off), a)
    return canvas


def tint(art, color):
    """يلوّن اللوجو الأبيض باللون المطلوب مع الحفاظ على الألفا."""
    r = Image.new('RGBA', art.size, color + (255,))
    r.putalpha(art.getchannel('A'))
    return r


def radial_bg(size):
    """خلفية داكنة بتدرج دائري: مركز أفتح بدرجة زرقاء وأطراف شبه سودا."""
    small = 256
    bg = Image.new('RGB', (small, small))
    px = bg.load()
    c = (small - 1) / 2.0
    for y in range(small):
        for x in range(small):
            d = (((x - c) ** 2 + (y - c) ** 2) ** 0.5) / (c * 1.25)
            d = min(1.0, d)
            t = d * d
            px[x, y] = tuple(int(BG_TOP[i] * (1 - t) + BG_EDGE[i] * t) for i in range(3))
    return bg.resize((size, size), Image.BICUBIC).convert('RGBA')


def glow_logo(art, size, fill_ratio, with_bg):
    """لوجو بلون الأكسنت مع هالة ناعمة وحلقة رفيعة حواليه."""
    canvas = radial_bg(size) if with_bg else Image.new('RGBA', (size, size), (0, 0, 0, 0))
    target = int(size * fill_ratio)
    a = tint(upscale(art, target), ACCENT)
    off = (size - target) // 2
    # هالة
    halo = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    halo.paste(a, (off, off), a)
    blur = halo.filter(ImageFilter.GaussianBlur(size * 0.03))
    blur.putalpha(blur.getchannel('A').point(lambda v: int(v * 0.55)))
    canvas = Image.alpha_composite(canvas, blur)
    canvas.paste(a, (off, off), a)
    if with_bg:
        # حلقة رفيعة خافتة
        ring = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        d = ImageDraw.Draw(ring)
        m = int(size * 0.035)
        d.ellipse([m, m, size - m, size - m], outline=ACCENT + (46,), width=max(2, size // 220))
        canvas = Image.alpha_composite(canvas, ring)
    return canvas


def main():
    os.makedirs(OUT, exist_ok=True)
    art = load_logo_art()
    print('logo art square size:', art.size)
    glow_logo(art, 2048, 0.74, True).convert('RGB').save(
        os.path.join(OUT, 'icon_2048.png'))
    glow_logo(art, 1024, 0.52, False).save(
        os.path.join(OUT, 'adaptive_fg.png'))
    place(art, 1152, 0.62, BLACK + (255,)).convert('RGB').save(
        os.path.join(OUT, 'splash.png'))
    place(art, 1024, 0.62, (0, 0, 0, 0)).save(
        os.path.join(OUT, 'splash_fg.png'))
    # فن اللوجو (ألفا) + خطوط الحدود الرفيعة لأنيميشن الرسم في أول فتح
    a = art.resize((768, 768), Image.LANCZOS)
    a.save(os.path.join(OUT, 'art.png'))
    al = a.getchannel('A').point(lambda v: 255 if v > 90 else 0)
    inner = al.filter(ImageFilter.MinFilter(5))
    edge = ImageChops.subtract(al, inner).filter(ImageFilter.MaxFilter(3))
    lines = Image.new('RGBA', a.size, (255, 255, 255, 0))
    lines.putalpha(edge)
    lines.save(os.path.join(OUT, 'lines.png'))
    print('icons written to', OUT)


if __name__ == '__main__':
    main()
