#!/usr/bin/env python3
"""Copy Igor's cut Gemini art into the app bundle, sized for iPhone.

    python3 tools/pack_art.py [SRC]

SRC defaults to /mnt/project-files/reelborn/art/sprites (the shared art folder).
Output: Reelborn/Resources/Art/<name>.png|jpg, one flat folder (names are unique).
Opaque pictures (backgrounds, black-background effects) become JPEG; everything with
alpha stays PNG. Also slices the machine frame into a border and one empty slot so the
reel can grow from 5x3 up to 6x4 without stretching the drawn slots.
"""
import os, sys, glob
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else "/mnt/project-files/reelborn/art/sprites"
OUT = os.path.join(os.path.dirname(__file__), "..", "Reelborn", "Resources", "Art")
os.makedirs(OUT, exist_ok=True)

# longest side in pixels, per folder
SIZE = {"symbols": 256, "enemies": 560, "hero": 560, "allies": 420, "arcana": 520, "ui": 512,
        "ult": 512, "machine": 1100, "vfx": 512, "bg": 1600, "events": 1024, "ui2": 900, "story": 1600}
PER_NAME = {"machine_gear_big": 420, "machine_gear_small": 300, "spin_button_idle": 360, "spin_button_ready": 360,
            "hold_lock": 200, "nudge_up": 160, "nudge_down": 160, "vfx_coin": 128, "vfx_coin_side": 128,
            "ult_button_knight": 300, "tile_highlight": 384, "vfx_spark": 256, "vfx_ember": 256,
            "chest_open": 420, "chest_closed": 420, "ult_meter_frame": 600, "ult_meter_fill": 600,
            "count_badge": 160, "intent_bubble": 200, "hpbar_enemy_frame": 600, "hpbar_fill_red": 600, "hpbar_fill_shield": 600,
            "vfx_thread_snap_1": 1024, "vfx_thread_snap_2": 1024, "vfx_thread_snap_3": 1024,
            "vfx_mega_impact_1": 768, "vfx_mega_impact_2": 768, "vfx_mega_impact_3": 768, "vfx_mega_impact_4": 768,
            "ui_pointer": 240, "badge_record": 360, "vfx_overkill_flame": 1024, "ui_cutin_starborn": 1240,
            "map_act1_wide": 2400, "map_act2_wide": 2400, "map_act3_wide": 2400}
UI_SMALL = ("icon_", "node_", "intent_", "status_", "map_", "talent_")

def despill(im):
    """Remove the magenta key fringe: near transparent edges pull min(R,B) down to G.
    Fully transparent pixels get black RGB so texture filtering never bleeds pink."""
    import numpy as np
    from scipy.ndimage import binary_dilation
    a = np.asarray(im).astype(np.int16).copy()
    alpha = a[..., 3]
    edge = binary_dilation(alpha < 160, iterations=3) & (alpha > 0)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    excess = np.clip(np.minimum(r, b) - g, 0, None) * edge
    a[..., 0] = r - excess; a[..., 2] = b - excess
    a[alpha == 0, :3] = 0
    return Image.fromarray(a.astype(np.uint8), "RGBA")

def save(im, name, maxside):
    if im.mode == "RGBA": im = despill(im)
    w, h = im.size
    k = min(1.0, maxside / max(w, h))
    if k < 1: im = im.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    if im.mode == "RGB":
        im.save(os.path.join(OUT, name + ".jpg"), quality=86, optimize=True)
    else:
        im.save(os.path.join(OUT, name + ".png"), optimize=True)

count = 0
for path in sorted(glob.glob(os.path.join(SRC, "*", "*.png"))):
    folder = os.path.basename(os.path.dirname(path))
    name = os.path.splitext(os.path.basename(path))[0]
    im = Image.open(path)
    im = im.convert("RGBA") if im.mode in ("RGBA", "LA", "P") else im.convert("RGB")
    side = SIZE.get(folder, 1024)
    if folder == "ui" and name.startswith(UI_SMALL): side = 192
    if folder == "ult" and name.startswith("talent_"): side = 192
    side = PER_NAME.get(name, side)
    save(im, name, side)
    count += 1

# Machine frame -> border (window cut out) + one empty slot.
frame = Image.open(os.path.join(SRC, "machine", "machine_frame.png")).convert("RGBA")
WIN = (110, 137, 965, 606)          # inner window of the 1094x697 frame
border = frame.copy()
border.paste((0, 0, 0, 0), WIN)
border = despill(border)
border.save(os.path.join(OUT, "machine_border.png"), optimize=True)
cw = (WIN[2] - WIN[0]) / 5; ch = (WIN[3] - WIN[1]) / 3
slot = frame.crop((WIN[0] + int(cw * 2), WIN[1] + int(ch), WIN[0] + int(cw * 3), WIN[1] + int(ch * 2)))
slot.save(os.path.join(OUT, "machine_slot.png"), optimize=True)
# Top bar -> caps, centre crest and one plain segment (rebuilt at any width by TopBarNode).
tb_path = os.path.join(SRC, "ui2", "ui_topbar.png")
if os.path.exists(tb_path):
    tb = despill(Image.open(tb_path).convert("RGBA"))
    W, H = tb.size
    for nm, (a, b) in {"topbar_l": (0, 0.12), "topbar_c": (0.42, 0.58), "topbar_r": (0.88, 1.0), "topbar_seg": (0.26, 0.36)}.items():
        part = tb.crop((int(W * a), 0, int(W * b), H))
        k = 320 / H
        part.resize((max(1, round(part.width * k)), 320), Image.LANCZOS).save(os.path.join(OUT, nm + ".png"), optimize=True)
logo = Image.open(os.path.join(SRC, "..", "brand", "logo.png")).convert("RGBA")
save(logo, "logo", 1024)
print(f"packed {count} sprites + machine_border/slot into {os.path.normpath(OUT)}")
