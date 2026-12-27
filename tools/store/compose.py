#!/usr/bin/env python3
"""App Store shots: raw device frames (branch store-raw: <dev>/<lang>/<shot>.png) -> captioned shots
store/screens/<asc-locale>/<APP_IPHONE_67|APP_IPAD_PRO_3GEN_129>/NN.png at the same pixel size.
Usage: compose.py RAW_DIR OUT_DIR FONTS_DIR"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW, OUT, FONTS = sys.argv[1], sys.argv[2], sys.argv[3]
HERE = os.path.dirname(os.path.abspath(__file__))
caps = json.load(open(os.path.join(HERE, "captions.json")))
order = caps.pop("order"); TAG = caps.pop("tag"); SUB = caps.pop("sub")
GAME = {"en-US": "en", "en-GB": "en", "de-DE": "de", "fr-FR": "fr", "es-ES": "es", "nl-NL": "nl", "no": "nb", "pt-BR": "pt"}
DEV = {"phone": "APP_IPHONE_67", "pad": "APP_IPAD_PRO_3GEN_129"}
ONLY = sys.argv[4].split(",") if len(sys.argv) > 4 else None   # locales, for a quick look
GOLD, INK = (246, 205, 120), (14, 9, 22)

def font_for(loc, size):
    f = {"ja": "NotoSerifCJK-Bold.ttc", "ko": "NotoSerifCJK-Bold.ttc", "zh-Hans": "NotoSerifCJK-Bold.ttc",
         "zh-Hant": "NotoSerifCJK-Bold.ttc", "th": "NotoSerifThai-Bold.ttf", "vi": "NotoSerif-Bold.ttf"}.get(loc, "CormorantSC-Bold.ttf")
    idx = {"ja": 0, "ko": 1, "zh-Hans": 2, "zh-Hant": 3}.get(loc, 0)
    path = os.path.join(FONTS, f)
    return ImageFont.truetype(path, size, index=idx if f.endswith(".ttc") else 0)

def runs(text, loc, size):
    """Thai: the Thai face has no digits or colon (they came out as empty boxes), those are set in the Latin serif."""
    if loc != "th": return [(text, font_for(loc, size))]
    out = []
    for ch in text:
        latin = ch.isascii() and not ch.isspace()
        if out and out[-1][2] == latin: out[-1][0] += ch
        else: out.append([ch, None, latin])
    return [(t, font_for("vi" if latin else "th", size)) for t, _, latin in out]

def width(d, text, loc, size):
    return sum(d.textlength(t, font=f) for t, f in runs(text, loc, size))

def centred(d, cx, cy, text, loc, size, fill):
    x = cx - width(d, text, loc, size) / 2
    for t, f in runs(text, loc, size):
        d.text((x, cy), t, font=f, fill=fill, anchor="lm", stroke_width=max(2, size // 14), stroke_fill=INK)
        x += d.textlength(t, font=f)

def compose(src, text, loc, tag=None, sub=None):
    shot = Image.open(src).convert("RGB")
    W, H = shot.size
    bg = shot.resize((W // 8, H // 8)).filter(ImageFilter.GaussianBlur(6)).resize((W, H))
    bg = Image.blend(bg, Image.new("RGB", (W, H), INK), 0.55)
    band = int(H * 0.17)
    k = (H - band - int(H * 0.035)) / H
    sw, sh = int(W * k), int(H * k)
    small = shot.resize((sw, sh), Image.LANCZOS)
    x, y = (W - sw) // 2, band
    r = int(H * 0.02)
    mask = Image.new("L", (sw, sh), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), r, fill=255)
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).rounded_rectangle((x - 10, y - 10, x + sw + 10, y + sh + 10), r + 8, fill=(246, 190, 90, 110))
    bg = Image.alpha_composite(bg.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(18)))
    bg.paste(small, (x, y), mask)
    d = ImageDraw.Draw(bg)
    d.rounded_rectangle((x - 3, y - 3, x + sw + 3, y + sh + 3), r + 3, outline=GOLD, width=max(3, H // 400))
    # A second line (what the purchase adds) sits under the headline, both inside the band.
    size = int(band * (0.36 if sub or tag else 0.46))
    while size > 20:
        if width(d, text, loc, size) <= W * 0.9: break
        size -= 2
    centred(d, W / 2, band * (0.34 if sub or tag else 0.52), text, loc, size, GOLD)
    if sub:
        s2 = int(band * 0.26)
        while s2 > 16:
            if width(d, sub, loc, s2) <= W * 0.9: break
            s2 -= 2
        centred(d, W / 2, band * 0.76, sub, loc, s2, (232, 222, 200))
    if tag:
        # Guideline 2.3.2: content that needs the purchase is marked with the purchase's own name (no price words).
        # In the caption band under the headline (R16: at the shot's corner it covered the Strike label in five languages).
        ts = int(band * 0.2); ft = font_for(loc, ts)
        tw = d.textlength(tag, font=ft); ph, pw = int(ts * 1.6), int(tw + ts * 1.8)
        px, py = (W - pw) // 2, int(band * 0.76 - ph / 2)
        d.rounded_rectangle((px, py, px + pw, py + ph), ph // 2, fill=INK, outline=GOLD, width=max(3, H // 400))
        d.text((px + pw / 2, py + ph / 2), tag, font=ft, fill=GOLD, anchor="mm")
    return bg.convert("RGB")

def sheet(pics, width, cols):
    """Small JPEG contact sheet: the way to look over 300 full-size shots without downloading them."""
    a = [p.resize((width, p.size[1] * width // p.size[0])) for p in pics]
    h = max(x.size[1] for x in a); rows = (len(a) + cols - 1) // cols
    s = Image.new("RGB", (width * cols, h * rows))
    for k, x in enumerate(a): s.paste(x, ((k % cols) * width, (k // cols) * h))
    return s

n = 0
for dev, kind in DEV.items():
    strips = []
    for loc, lines in caps.items():
        if ONLY and loc not in ONLY: continue
        lang = GAME.get(loc, loc)
        src_dir = os.path.join(RAW, dev, lang)
        if not os.path.isdir(src_dir): continue
        out = os.path.join(OUT, loc, kind); os.makedirs(out, exist_ok=True)
        i = 0; made = []
        for o, text in zip(order, lines):
            shot = o["shot"]
            src = os.path.join(src_dir, shot + ".png")
            if not os.path.exists(src) or os.path.getsize(src) == 0:
                # A capture that came out empty (a simulator race): the English frame of the same scene stands in.
                alt = os.path.join(RAW, dev, "en", shot + ".png")
                print("missing", src, "-> en" if os.path.exists(alt) else "")
                if not os.path.exists(alt): continue
                src = alt
            i += 1; n += 1
            pic = compose(src, text, loc, TAG[loc] if o.get("tag") else None, SUB[loc] if o.get("sub") else None)
            pic.save(os.path.join(out, f"{i:02d}.png")); made.append(pic)
        if made:
            sd = os.path.join(OUT, "_sheets", kind); os.makedirs(sd, exist_ok=True)
            sheet(made, 640, 4).save(os.path.join(sd, loc + ".jpg"), quality=80)
            strips.append(sheet(made, 300, 7))
    for k in range(0, len(strips), 8):   # every locale of a device on three pages
        page = Image.new("RGB", (2100, sum(x.size[1] for x in strips[k:k + 8])))
        y = 0
        for x in strips[k:k + 8]: page.paste(x, (0, y)); y += x.size[1]
        page.save(os.path.join(OUT, "_sheets", f"{kind}_all_{k // 8 + 1}.jpg"), quality=78)
print("composed", n)
