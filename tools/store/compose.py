#!/usr/bin/env python3
"""App Store shots: raw device frames (branch store-raw: <dev>/<lang>/<shot>.png) -> captioned shots
store/screens/<asc-locale>/<APP_IPHONE_67|APP_IPAD_PRO_3GEN_129>/NN.png at the same pixel size.
Usage: compose.py RAW_DIR OUT_DIR FONTS_DIR"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW, OUT, FONTS = sys.argv[1], sys.argv[2], sys.argv[3]
HERE = os.path.dirname(os.path.abspath(__file__))
caps = json.load(open(os.path.join(HERE, "captions.json")))
order = caps.pop("order")
GAME = {"en-US": "en", "en-GB": "en", "de-DE": "de", "fr-FR": "fr", "es-ES": "es", "nl-NL": "nl", "no": "nb", "pt-BR": "pt"}
DEV = {"phone": "APP_IPHONE_67", "pad": "APP_IPAD_PRO_3GEN_129"}
GOLD, INK = (246, 205, 120), (14, 9, 22)

def font_for(loc, size):
    f = {"ja": "NotoSerifCJK-Bold.ttc", "ko": "NotoSerifCJK-Bold.ttc", "zh-Hans": "NotoSerifCJK-Bold.ttc",
         "zh-Hant": "NotoSerifCJK-Bold.ttc", "th": "NotoSerifThai-Bold.ttf", "vi": "NotoSerif-Bold.ttf"}.get(loc, "CormorantSC-Bold.ttf")
    idx = {"ja": 0, "ko": 1, "zh-Hans": 2, "zh-Hant": 3}.get(loc, 0)
    path = os.path.join(FONTS, f)
    return ImageFont.truetype(path, size, index=idx if f.endswith(".ttc") else 0)

def compose(src, text, loc):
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
    size = int(band * 0.46)
    while size > 20:
        f = font_for(loc, size)
        if d.textlength(text, font=f) <= W * 0.9: break
        size -= 2
    d.text((W / 2, band * 0.52), text, font=f, fill=GOLD, anchor="mm", stroke_width=max(2, size // 14), stroke_fill=INK)
    return bg.convert("RGB")

n = 0
for dev, kind in DEV.items():
    for loc, lines in caps.items():
        lang = GAME.get(loc, loc)
        src_dir = os.path.join(RAW, dev, lang)
        if not os.path.isdir(src_dir): continue
        out = os.path.join(OUT, loc, kind); os.makedirs(out, exist_ok=True)
        i = 0
        for shot, text in zip(order, lines):
            src = os.path.join(src_dir, shot + ".png")
            if not os.path.exists(src) or os.path.getsize(src) == 0:
                # A capture that came out empty (a simulator race): the English frame of the same scene stands in.
                alt = os.path.join(RAW, dev, "en", shot + ".png")
                print("missing", src, "-> en" if os.path.exists(alt) else "")
                if not os.path.exists(alt): continue
                src = alt
            i += 1; n += 1
            compose(src, text, loc).save(os.path.join(out, f"{i:02d}.png"), optimize=True)
print("composed", n)
