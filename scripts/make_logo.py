"""Draws the LIGHTFORGE logo and app icon: crimson bevelled metal, chrome blades and spikes, matching the APZX CORE mark.
Needs numpy, scipy, pillow and the Metal Mania font (OFL, from Google Fonts).
Usage: python scripts/make_logo.py MetalMania-Regular.ttf"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage as nd
OUT = Path(__file__).resolve().parent.parent / "android-game"
rng = np.random.default_rng(7)

def noise(h, w, sx, sy):
    n = nd.gaussian_filter(rng.standard_normal((h, w), np.float32), (sy, sx)); return n / (np.abs(n).max() + 1e-6)
def ramp(v, stops):
    p = [s[0] for s in stops]; return np.stack([np.interp(v, p, [s[1][c] for s in stops]) for c in range(3)], -1)
BLOOD = [(0, (22, 0, 2)), (0.3, (92, 4, 10)), (0.55, (176, 14, 22)), (0.75, (226, 44, 44)), (0.9, (255, 140, 124)), (1, (255, 236, 228))]
CHROME = [(0, (8, 8, 10)), (0.3, (52, 52, 58)), (0.5, (118, 118, 126)), (0.7, (188, 188, 196)), (1, (255, 255, 255))]

def metal(mask, stops, deep, grain):
    """Lights a flat mask as if it were cut with a sharp ridge down its middle."""
    a = np.asarray(mask, float) / 255; d = nd.distance_transform_edt(a > 0.5); hgt = deep * (1 - np.exp(-d / deep)); hgt = nd.gaussian_filter(hgt, 1.2)
    gy, gx = np.gradient(hgt + grain * noise(*a.shape, 1.6, 22)); n = np.stack([-gx, -gy, np.full_like(gx, 0.62)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    l1 = np.clip(n @ (np.array([-0.45, -0.72, 0.53])), 0, 1); half = np.array([-0.25, -0.42, 0.87]); half /= np.linalg.norm(half); spec = np.clip(n @ half, 0, 1) ** 26; rim = np.clip(n @ np.array([0.6, 0.6, 0.5]), 0, 1) ** 3
    v = np.clip(0.1 + 0.62 * l1 + 0.42 * spec + 0.12 * rim, 0, 1); return np.dstack([ramp(v, stops), a * 255]).astype(np.uint8)

def spike(d, a, b, w, bend=0.0):
    """Curved thorn from base a to point b."""
    a, b = np.array(a, float), np.array(b, float); t = b - a; side = np.array([-t[1], t[0]]) / np.hypot(*t); mid = (a + b) / 2 + side * bend; L, R = [], []
    for s in np.linspace(0, 1, 24):
        p = (1 - s) ** 2 * a + 2 * s * (1 - s) * mid + s * s * b; k = w * (1 - s) ** 0.85 / 2; L.append(tuple(p + side * k)); R.append(tuple(p - side * k))
    d.polygon(L + R[::-1], fill=255)
def blade(d, x, top, foot, w):
    h = foot - top; d.polygon([(x, top), (x + w * 0.5, top + h * 0.62), (x + w * 0.22, foot), (x - w * 0.22, foot), (x - w * 0.5, top + h * 0.62)], fill=255)
    for y, s in [(top + h * 0.64, 1.0), (top + h * 0.78, 0.7)]:
        for q in (-1, 1): spike(d, (x, y + 8), (x + q * w * 1.7 * s, y - h * 0.13 * s), w * 0.42 * s, q * w * 0.4)

def glow(size, layers, r, c, k):
    m = Image.new("L", size); [m.paste(255, (0, 0), l.getchannel("A")) for l in layers]; g = np.asarray(m.filter(ImageFilter.GaussianBlur(r)), float) * k
    return Image.fromarray(np.dstack([np.full(g.shape, c[0]), np.full(g.shape, c[1]), np.full(g.shape, c[2]), np.clip(g, 0, 255)]).astype(np.uint8))

def logo(font):
    W, H, base = 2150, 960, 610; text = "LIGHTFORGE"; mask = Image.new("L", (W, H)); d = ImageDraw.Draw(mask)
    sizes = [430] + [318] * 8 + [430]; gap = -4; fs = [ImageFont.truetype(font, s) for s in sizes]; box = [fs[i].getbbox(c) for i, c in enumerate(text)]; tot = sum(b[2] - b[0] for b in box) + gap * 9; x = (W - tot) / 2; at = []
    for i, c in enumerate(text):
        b = box[i]; y = base - b[3] + (46 if i in (0, 9) else 0); d.text((x - b[0], y), c, font=fs[i], fill=255); at.append((x, x + b[2] - b[0])); x += b[2] - b[0] + gap
    l, r = at[0][0], at[-1][1]; top = base - (box[1][3] - box[1][1])
    # Thorns sweeping off both ends, as on the APZX mark.
    for q, e in ((-1, l + 34), (1, r - 34)):
        spike(d, (e, base + 18), (e + q * 190, base + 26), 46, q * 26); spike(d, (e, base + 26), (e + q * 60, base + 215), 56, q * -44); spike(d, (e, top - 40), (e + q * 170, top - 92), 46, q * 30); spike(d, (e, top - 30), (e - q * 4, top - 205), 48, q * -34); spike(d, (e, (base + top) / 2), (e + q * 120, (base + top) / 2 - 14), 32, q * 16)
    mid = W / 2; steel = Image.new("L", (W, H)); ds = ImageDraw.Draw(steel); drip = Image.new("L", (W, H)); dd = ImageDraw.Draw(drip)
    for off, t, w in [(0, 14, 62), (-205, 70, 50), (205, 70, 50), (-104, 170, 30), (104, 170, 30), (-360, 190, 32), (360, 190, 32)]: blade(ds, mid + off, t, top + 90, w)
    # Spikes hang from behind the letters, so none of them floats.
    for off, t, w in [(0, 940, 44), (-205, 860, 36), (205, 860, 36), (-104, 770, 24), (104, 770, 24), (-360, 770, 26), (360, 770, 26), (-520, 720, 22), (520, 720, 22)]: spike(dd, (mid + off, base - 120), (mid + off, t), w)
    for q in (-1, 1): spike(dd, (mid, base + 130), (mid + q * 92, base + 34), 20, q * -26)
    names = Image.fromarray(metal(mask, BLOOD, 13, 1.1)); steel = Image.fromarray(metal(steel, CHROME, 12, 0.5)); drip = Image.fromarray(metal(drip, BLOOD, 9, 0.7))
    # Steel darkens to red where it enters the letters.
    s = np.asarray(steel).copy().astype(float); k = np.clip((np.arange(H) - (top - 110)) / 150, 0, 1)[:, None, None]; s[..., :3] = s[..., :3] * (1 - k) + s[..., :3] * np.array([0.75, 0.08, 0.1]) * k; steel = Image.fromarray(s.astype(np.uint8))
    out = Image.new("RGBA", (W, H)); out.alpha_composite(glow((W, H), [names], 42, (150, 0, 12), 0.55)); out.alpha_composite(steel); out.alpha_composite(drip); out.alpha_composite(glow((W, H), [names], 7, (6, 0, 1), 1.9)); out.alpha_composite(names); return out

def icon(font):
    n = 1024; m = Image.new("L", (n, n)); d = ImageDraw.Draw(m); steel = Image.new("L", (n, n)); ds = ImageDraw.Draw(steel); f = ImageFont.truetype(font, 640); x = 190
    for c, up in (("L", 0), ("F", 0)): b = f.getbbox(c); d.text((x - b[0], 790 - b[3]), c, font=f, fill=255); x += b[2] - b[0] - 26
    e = x + 26; spike(d, (225, 770), (90, 800), 50, -20); spike(d, (225, 770), (180, 960), 54, 34); spike(d, (e - 40, 360), (e + 120, 300), 50, 20); spike(d, (590, 740), (600, 985), 56); spike(d, (420, 770), (425, 900), 36)
    for q, t, w in [(512, 50, 84), (330, 150, 60), (694, 150, 60)]: blade(ds, q, t, 560, w)
    y, x = np.mgrid[0:n, 0:n]; r = np.hypot(x - 512, y - 560) / 640; bg = np.dstack([np.clip(78 * (1 - r), 6, 255), np.clip(4 * (1 - r), 1, 9), np.clip(9 * (1 - r), 3, 9), np.full((n, n), 255)]).astype(np.uint8); out = Image.fromarray(bg)
    out.alpha_composite(Image.fromarray(metal(steel, CHROME, 15, 0.5))); red = Image.fromarray(metal(m, BLOOD, 18, 1.1)); out.alpha_composite(glow((n, n), [red], 12, (4, 0, 1), 1.9)); out.alpha_composite(red); return out

g = logo(sys.argv[1]); g = g.crop(g.getbbox()); (OUT / "assets/brand").mkdir(exist_ok=True); g.thumbnail((1400, 900), Image.LANCZOS); g.save(OUT / "assets/brand/lightforge.png", optimize=True)
icon(sys.argv[1]).resize((512, 512), Image.LANCZOS).convert("RGB").save(OUT / "icon.png", optimize=True); print(g.size)
