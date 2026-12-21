#!/usr/bin/env python3
"""Create a jaw-dropping non-technical presentation poster (luxcore_showcase.png)."""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAP  = os.path.join(ROOT, "build", "captures")

def load_font(size, bold=False):
    for p in [
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/TTF/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]:
        if os.path.exists(p): return ImageFont.truetype(p, size)
    return ImageFont.load_default()

CARDS = [
    ("mode4_3d_mirror.png",  "1. 3D Mirror + Live Ray-Fan",   "Real 1-bounce reflections, orbiting light & live scope!"),
    ("mode3_slam.png",       "2. Autonomous Fog-of-War SLAM", "Robot maps unknown room live; AI swarm tracks it."),
    ("mode0_hw_sw_race.png", "3. Live FPGA vs CPU Race",      "Left = real-time HW rays; Right = slow SW scanline."),
    ("mode0_lighting.png",   "4. Dynamic 2D RGB Lighting",    "Orbiting lights mix R/G/B with 1px sharp shadows."),
    ("mode1_wifi.png",       "5. Wi-Fi Signal Heatmap",       "Smooth wall loss (no stripes), zero dead-zone leaks."),
    ("mode2_cctv.png",       "6. Security Camera Coverage",   "Cyan=Cam A, Amber=Cam B, Green=Both, Dark=Blind."),
]

def main():
    W_CARD, H_IMG, PAD, HEAD_H, LABEL_H = 520, 390, 28, 108, 72
    COLS, ROWS = 3, 2
    img = Image.new("RGB", (PAD + COLS * (W_CARD + PAD), HEAD_H + ROWS * (H_IMG + LABEL_H + PAD) + PAD), (12, 16, 24))
    draw = ImageDraw.Draw(img)
    f_t, f_s = load_font(36, True), load_font(18)
    f_ct, f_cd = load_font(21, True), load_font(14)

    draw.text((PAD, 20), "LuxCore-RV32  —  Custom Ray-Tracing RISC-V Processor on Basys 3 FPGA", fill=(248, 250, 255), font=f_t)
    draw.text((PAD, 66), "32-bit RV32I + custom hardware ray instructions  |  Zero DDR, zero FPU, 0 DSPs  |  Live 640×480 @ 60 Hz VGA  |  UVM 1.2 (100% cov)", fill=(130, 185, 235), font=f_s)

    for idx, (fname, title, desc) in enumerate(CARDS):
        c, r = idx % COLS, idx // COLS
        x, y = PAD + c * (W_CARD + PAD), HEAD_H + r * (H_IMG + LABEL_H + PAD)
        outline = (56, 189, 248) if idx == 0 else (58, 72, 98)
        draw.rounded_rectangle([x - 4, y - 4, x + W_CARD + 4, y + H_IMG + LABEL_H], radius=12, fill=(22, 28, 40), outline=outline, width=3 if idx == 0 else 2)
        src = Image.open(os.path.join(CAP, fname)).resize((W_CARD, H_IMG), Image.NEAREST)
        img.paste(src, (x, y))
        draw.text((x + 12, y + H_IMG + 11), title, fill=(110, 231, 255) if idx == 0 else (255, 216, 102), font=f_ct)
        draw.text((x + 12, y + H_IMG + 40), desc, fill=(205, 216, 232), font=f_cd)

    out_path = os.path.join(CAP, "luxcore_showcase.png")
    img.save(out_path)
    print(f"Saved showcase gallery: {out_path} ({img.size[0]}x{img.size[1]})")

if __name__ == "__main__":
    main()
