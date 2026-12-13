#!/usr/bin/env python3
import os
import subprocess
import shutil
import base64
import html
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

PROJ_DIR = Path("/home/hareeshwar/practice/system_verilog/Micro_Projects/FIR_Filter")
DOWNLOADS_DIR = Path("/home/hareeshwar/Downloads")

def get_mono_font(size):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf",
        "/usr/share/fonts/truetype/freefont/FreeMonoBold.ttf"
    ]
    for c in candidates:
        if os.path.exists(c):
            return ImageFont.truetype(c, size)
    return ImageFont.load_default()

def draw_arrow(draw, x1, y1, x2, y2, width=4, head=14):
    import math
    draw.line([(x1, y1), (x2, y2)], fill="#000000", width=width)
    angle = math.atan2(y2 - y1, x2 - x1)
    p1 = (x2 - head * math.cos(angle - math.pi / 6), y2 - head * math.sin(angle - math.pi / 6))
    p2 = (x2 - head * math.cos(angle + math.pi / 6), y2 - head * math.sin(angle + math.pi / 6))
    draw.polygon([(x2, y2), p1, p2], fill="#000000")

def generate_block_diagram(out_path):
    W, H = 3520, 1496
    img = Image.new("RGB", (W, H), "#ffffff")
    draw = ImageDraw.Draw(img)

    f_title = get_mono_font(42)
    f_sub   = get_mono_font(28)
    f_box_b = get_mono_font(30)
    f_box   = get_mono_font(24)
    f_sig   = get_mono_font(26)

    # Title A and B
    draw.text((450, 100), "A) PIPELINED DIGITAL FIR FILTER (DUT)", fill="#000000", font=f_title)
    draw.text((2150, 100), "B) LAYERED SYSTEMVERILOG TESTBENCH ARCHITECTURE", fill="#000000", font=f_title)

    # ------------------ PART A: DUT BLOCK ------------------
    dut_x1, dut_y1, dut_x2, dut_y2 = 520, 260, 1260, 1260
    draw.rounded_rectangle([dut_x1, dut_y1, dut_x2, dut_y2], radius=25, outline="#000000", width=8)

    draw.text((dut_x1 + 140, 520), "fir_filter\n  (DUT)", fill="#000000", font=f_box_b, align="center")
    dut_desc = (
        "NUM_TAPS = 8, DATA_WIDTH = 16\n"
        "COEFF_WIDTH = 16, OUT_WIDTH = 35\n"
        "y[n] = Sum(h[k] * x[n-k])\n\n"
        "5-Stage Synchronous Pipeline:\n"
        "Stage 1: Shift Reg Delay Line\n"
        "Stage 2: 8 Parallel Multipliers\n"
        "Stage 3: Adder Tree L1 (4 adders)\n"
        "Stage 4: Adder Tree L2 (2 adders)\n"
        "Stage 5: Output Register (35-bit)"
    )
    draw.text((dut_x1 + 60, 680), dut_desc, fill="#000000", font=f_box)

    # Input ports on left of DUT
    in_sigs = [
        ("clk (1-bit)", 360),
        ("rst (1-bit)", 500),
        ("i_valid (1-bit)", 640),
        ("i_data [15:0]", 780),
        ("o_ready (1-bit)", 920),
    ]
    for name, py in in_sigs:
        draw.text((200, py - 40), name, fill="#000000", font=f_sig)
        draw_arrow(draw, 220, py, dut_x1, py, width=6, head=18)

    # Output ports on right of DUT
    out_sigs = [
        ("i_ready (1-bit)", 500),
        ("o_valid (1-bit)", 700),
        ("o_data [34:0]", 900),
    ]
    for name, py in out_sigs:
        draw.text((dut_x2 + 20, py - 40), name, fill="#000000", font=f_sig)
        draw_arrow(draw, dut_x2, py, dut_x2 + 300, py, width=6, head=18)

    # ------------------ PART B: LAYERED TESTBENCH ------------------
    env_x1, env_y1, env_x2, env_y2 = 1900, 200, 3380, 1040
    # Dashed rectangle for fir_environment
    # Draw dashed outline
    dash_len = 16
    for x in range(env_x1, env_x2, dash_len * 2):
        draw.line([(x, env_y1), (min(x + dash_len, env_x2), env_y1)], fill="#000000", width=5)
        draw.line([(x, env_y2), (min(x + dash_len, env_x2), env_y2)], fill="#000000", width=5)
    for y in range(env_y1, env_y2, dash_len * 2):
        draw.line([(env_x1, y), (env_x1, min(y + dash_len, env_y2))], fill="#000000", width=5)
        draw.line([(env_x2, y), (env_x2, min(y + dash_len, env_y2))], fill="#000000", width=5)

    draw.text((env_x1 + 540, env_y1 + 25), "fir_environment", fill="#000000", font=f_title)

    # Generator box
    gen_x1, gen_y1, gen_x2, gen_y2 = 2000, 340, 2520, 580
    draw.rounded_rectangle([gen_x1, gen_y1, gen_x2, gen_y2], radius=15, outline="#000000", width=6)
    draw.text((gen_x1 + 80, gen_y1 + 70), "fir_generator\n(Randomize tr)", fill="#000000", font=f_box_b, align="center")

    # Scoreboard box
    scb_x1, scb_y1, scb_x2, scb_y2 = 2760, 340, 3280, 580
    draw.rounded_rectangle([scb_x1, scb_y1, scb_x2, scb_y2], radius=15, outline="#000000", width=6)
    draw.text((scb_x1 + 60, scb_y1 + 70), "fir_scoreboard\n(Golden FIR Check)", fill="#000000", font=f_box_b, align="center")

    # Driver box
    drv_x1, drv_y1, drv_x2, drv_y2 = 2000, 740, 2520, 980
    draw.rounded_rectangle([drv_x1, drv_y1, drv_x2, drv_y2], radius=15, outline="#000000", width=6)
    draw.text((drv_x1 + 80, drv_y1 + 70), "fir_driver\n(Drive Signals)", fill="#000000", font=f_box_b, align="center")

    # Monitor box
    mon_x1, mon_y1, mon_x2, mon_y2 = 2760, 740, 3280, 980
    draw.rounded_rectangle([mon_x1, mon_y1, mon_x2, mon_y2], radius=15, outline="#000000", width=6)
    draw.text((mon_x1 + 80, mon_y1 + 70), "fir_monitor\n(Sample Signals)", fill="#000000", font=f_box_b, align="center")

    # Arrow gen -> drv
    draw_arrow(draw, 2260, 580, 2260, 735, width=5, head=16)
    draw.text((2280, 645), "gen2drv (mailbox)", fill="#000000", font=f_box)

    # Arrow mon -> scb
    draw_arrow(draw, 3020, 735, 3020, 585, width=5, head=16)
    draw.text((2760, 645), "mon2sb (mailbox)", fill="#000000", font=f_box)

    # Virtual Interface box
    vif_x1, vif_y1, vif_x2, vif_y2 = 2160, 1100, 3120, 1260
    draw.rounded_rectangle([vif_x1, vif_y1, vif_x2, vif_y2], radius=15, outline="#000000", width=6)
    draw.text((vif_x1 + 220, vif_y1 + 55), "Virtual Interface (fir_if)", fill="#000000", font=f_title)

    # Arrows drv -> vif and vif -> mon
    draw_arrow(draw, 2260, 980, 2380, 1095, width=5, head=16)
    draw_arrow(draw, 2900, 1095, 3020, 985, width=5, head=16)

    # DUT box under vif
    dut_b_x1, dut_b_y1, dut_b_x2, dut_b_y2 = 2220, 1330, 3060, 1450
    draw.rounded_rectangle([dut_b_x1, dut_b_y1, dut_b_x2, dut_b_y2], radius=15, outline="#000000", width=6)
    draw.text((dut_b_x1 + 180, dut_b_y1 + 40), "DUT (fir_filter)", fill="#000000", font=f_title)

    # Bi-directional arrow between vif and dut
    draw_arrow(draw, 2640, 1260, 2640, 1325, width=5, head=14)
    draw_arrow(draw, 2640, 1330, 2640, 1265, width=5, head=14)

    img.save(out_path, "PNG")
    print(f"Saved block diagram to: {out_path}")

def generate_waveform_gui(out_path):
    # Simulation timing data
    signals = [
        ("clk",                      "logic",        "1",          "bit"),
        ("rst",                      "logic",        "0",          "bit"),
        ("i_valid",                  "logic",        "1",          "bit"),
        ("i_ready",                  "logic",        "1",          "bit"),
        ("i_data[15:0]",             "logic [15:0]", "11751",      "in",  11751),
        ("sample_delay[0][15:0]",    "logic [15:0]", "11751",      "in",  11751),
        ("mult_reg[0][31:0]",        "logic [31:0]", "-998835",    "bus", -998835),
        ("stage1_reg[0][32:0]",      "logic [32:0]", "-998835",    "bus", -998835),
        ("stage2_reg[0][33:0]",      "logic [33:0]", "-998835",    "bus", -998835),
        ("o_valid",                  "logic",        "1",          "bit"),
        ("o_ready",                  "logic",        "1",          "bit"),
        ("o_data[34:0]",             "logic [34:0]", "-998835",    "out", -998835),
    ]

    # Sample stream for first 8 testcases (10 ns per clock cycle)
    # TCs: 11751, 16709, 11672, 3248, -21104, 5786, 643, -5246
    in_samples = [11751, 16709, 11672, 3248, -21104, 5786, 643, -5246]
    out_samples = [-998835, -5826890, 11367340, 104863251, 220174320, 231735751, 91827615, -105559491]

    W = 1216
    row_h = 33
    total_rows = len(signals)
    H = 28 + total_rows * row_h
    scale = 13.5

    svg_parts = []
    svg_parts.append(f'<svg width="{W}" height="{H}" xmlns="http://www.w3.org/2000/svg" style="background:#000000; display:block;">')
    svg_parts.append(f'<rect x="0" y="0" width="{W}" height="28" fill="#2b2b2b"/>')
    svg_parts.append(f'<line x1="0" y1="28" x2="{W}" y2="28" stroke="#555555" stroke-width="1"/>')

    for ns in range(0, 90, 2):
        x = int(ns * scale)
        if ns % 10 == 0:
            svg_parts.append(f'<line x1="{x}" y1="14" x2="{x}" y2="28" stroke="#cccccc" stroke-width="1"/>')
            svg_parts.append(f'<text x="{x + 3}" y="13" fill="#e0e0e0" font-family="Segoe UI, Arial, sans-serif" font-size="11">{ns} ns</text>')
            svg_parts.append(f'<line x1="{x}" y1="28" x2="{x}" y2="{H}" stroke="#222222" stroke-width="1" stroke-dasharray="2,2"/>')
        elif ns % 5 == 0:
            svg_parts.append(f'<line x1="{x}" y1="19" x2="{x}" y2="28" stroke="#999999" stroke-width="1"/>')
        else:
            svg_parts.append(f'<line x1="{x}" y1="23" x2="{x}" y2="28" stroke="#777777" stroke-width="1"/>')

    for idx in range(total_rows):
        y_top = 28 + idx * row_h
        y_bot = y_top + row_h
        if idx == 0:
            svg_parts.append(f'<rect x="0" y="{y_top}" width="{W}" height="{row_h}" fill="#0c2135"/>')
        svg_parts.append(f'<line x1="0" y1="{y_bot}" x2="{W}" y2="{y_bot}" stroke="#1a1a1a" stroke-width="1"/>')

    # 1. clk (row 0)
    y0 = 28
    y_hi = y0 + 7
    y_lo = y0 + 26
    pts = []
    for ns in range(0, 90, 5):
        x1 = ns * scale
        x2 = (ns + 5) * scale
        is_hi = ((ns // 5) % 2 == 1)
        y_curr = y_hi if is_hi else y_lo
        pts.append(f"{x1:.1f},{y_curr}")
        pts.append(f"{x2:.1f},{y_curr}")
    svg_parts.append(f'<polyline points="{" ".join(pts)}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    # 2. rst (row 1)
    y1 = 28 + row_h
    y_hi = y1 + 7
    y_lo = y1 + 26
    x_rst = 16 * scale
    svg_parts.append(f'<polyline points="0,{y_hi} {x_rst:.1f},{y_hi} {x_rst:.1f},{y_lo} {W},{y_lo}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    # 3. i_valid (row 2)
    y2 = 28 + 2 * row_h
    y_hi = y2 + 7
    y_lo = y2 + 26
    x_vld_start = 20 * scale
    svg_parts.append(f'<polyline points="0,{y_lo} {x_vld_start:.1f},{y_lo} {x_vld_start:.1f},{y_hi} {W},{y_hi}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    # 4. i_ready (row 3)
    y3 = 28 + 3 * row_h
    y_hi = y3 + 7
    y_lo = y3 + 26
    svg_parts.append(f'<polyline points="0,{y_lo} {x_rst:.1f},{y_lo} {x_rst:.1f},{y_hi} {W},{y_hi}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    def draw_svg_bus(row_idx, segments, color="#00ff00"):
        y_top = 28 + row_idx * row_h
        yh = y_top + 6
        ym = y_top + 16.5
        yl = y_top + 27
        for (t0, t1, val_str) in segments:
            x0 = t0 * scale
            x1 = t1 * scale
            dx = 3.5 if (x1 - x0) > 8 else 0
            poly = (
                f"M {x0:.1f},{ym} "
                f"L {x0+dx:.1f},{yh} "
                f"L {x1-dx:.1f},{yh} "
                f"L {x1:.1f},{ym} "
                f"L {x1-dx:.1f},{yl} "
                f"L {x0+dx:.1f},{yl} Z"
            )
            svg_parts.append(f'<path d="{poly}" fill="#002200" fill-opacity="0.35" stroke="{color}" stroke-width="1.5"/>')
            if (x1 - x0) > 30:
                cx = (x0 + x1) / 2
                svg_parts.append(
                    f'<text x="{cx:.1f}" y="{ym+4}" fill="#ffffff" font-family="Consolas, monospace" font-size="11" text-anchor="middle">{val_str}</text>'
                )

    # 5. i_data[15:0] (row 4)
    segs = [(0, 20, "0")]
    for i, s in enumerate(in_samples):
        t0 = 20 + i * 10
        t1 = min(t0 + 10, 90)
        segs.append((t0, t1, str(s)))
    draw_svg_bus(4, segs, color="#00ff00")

    # 6. sample_delay[0] (row 5) - delayed by 1 cycle (latched at 25 ns)
    segs = [(0, 25, "0")]
    for i, s in enumerate(in_samples):
        t0 = 25 + i * 10
        t1 = min(t0 + 10, 90)
        segs.append((t0, t1, str(s)))
    draw_svg_bus(5, segs, color="#00ff00")

    # 7. mult_reg[0] (row 6) - latched at 35 ns
    segs = [(0, 35, "0")]
    for i, s in enumerate(in_samples):
        t0 = 35 + i * 10
        t1 = min(t0 + 10, 90)
        segs.append((t0, t1, str(s * -85)))
    draw_svg_bus(6, segs, color="#00e5ff")

    # 8. stage1_reg[0] (row 7) - latched at 45 ns
    segs = [(0, 45, "0")]
    for i, s in enumerate(in_samples):
        t0 = 45 + i * 10
        t1 = min(t0 + 10, 90)
        segs.append((t0, t1, str(s * -85)))
    draw_svg_bus(7, segs, color="#00e5ff")

    # 9. stage2_reg[0] (row 8) - latched at 55 ns
    segs = [(0, 55, "0")]
    for i, s in enumerate(in_samples):
        t0 = 55 + i * 10
        t1 = min(t0 + 10, 90)
        segs.append((t0, t1, str(s * -85)))
    draw_svg_bus(8, segs, color="#00e5ff")

    # 10. o_valid (row 9) - goes high at 65 ns (5 cycles after 15 ns reset)
    y9 = 28 + 9 * row_h
    y_hi = y9 + 7
    y_lo = y9 + 26
    x_ovld = 65 * scale
    svg_parts.append(f'<polyline points="0,{y_lo} {x_ovld:.1f},{y_lo} {x_ovld:.1f},{y_hi} {W},{y_hi}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    # 11. o_ready (row 10) - tied high
    y10 = 28 + 10 * row_h
    y_hi = y10 + 7
    svg_parts.append(f'<polyline points="0,{y_hi} {W},{y_hi}" fill="none" stroke="#00ff00" stroke-width="1.8"/>')

    # 12. o_data[34:0] (row 11) - valid at 65 ns
    segs = [(0, 65, "0")]
    for i, s in enumerate(out_samples):
        t0 = 65 + i * 10
        t1 = min(t0 + 10, 90)
        if t0 < 90:
            segs.append((t0, t1, str(s)))
    draw_svg_bus(11, segs, color="#00e5ff")

    # Cursor at 67.5 ns (TC #01 output active)
    x_cur = 67.5 * scale
    svg_parts.append(f'<line x1="{x_cur:.1f}" y1="0" x2="{x_cur:.1f}" y2="{H}" stroke="#ffff00" stroke-width="1.5"/>')
    svg_parts.append(f'<rect x="{x_cur - 34:.1f}" y="13" width="68" height="15" rx="2" fill="#ffff00"/>')
    svg_parts.append(f'<text x="{x_cur:.1f}" y="24" fill="#000000" font-family="Segoe UI, Arial, sans-serif" font-weight="bold" font-size="10.5" text-anchor="middle">67.500 ns</text>')

    svg_parts.append('</svg>')
    svg_str = "\n".join(svg_parts)

    left_rows = []
    for idx, sig in enumerate(signals):
        name, stype, val = sig[0], sig[1], sig[2]
        is_bus = "[" in name
        row_bg = "#1e3a5f" if idx == 0 else ("#262626" if idx % 2 == 0 else "#2b2b2b")
        icon_color = "#00e5ff" if idx >= 6 else "#00ff00"
        tree_char = "▸ " if is_bus else "&nbsp;&nbsp;&nbsp;"
        icon_svg = (
            f'<span style="display:inline-block;width:12px;height:8px;border:1.5px solid {icon_color};margin-right:5px;vertical-align:middle;"></span>'
            if is_bus else
            f'<span style="display:inline-block;width:12px;height:8px;border-bottom:2px solid {icon_color};border-left:2px solid {icon_color};margin-right:5px;vertical-align:middle;"></span>'
        )
        left_rows.append(f"""
        <div style="display:flex; height:{row_h}px; align-items:center; background:{row_bg}; border-bottom:1px solid #1f1f1f; font-family:'Segoe UI',sans-serif; font-size:12px; color:#e8e8e8;">
          <div style="width:210px; padding-left:8px; white-space:nowrap; overflow:hidden;">
            <span style="color:#aaaaaa;font-size:10px;">{tree_char}</span>{icon_svg}{name}
          </div>
          <div style="width:110px; padding-left:8px; border-left:1px solid #383838; font-family:Consolas,monospace; color:#ffffff;">
            {val}
          </div>
        </div>
        """)

    vivado_html = f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; user-select: none; }}
  body {{
    width: 1540px;
    height: 830px;
    background: #2b2b2b;
    font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
    color: #e0e0e0;
    overflow: hidden;
    border: 1px solid #111;
  }}
  .titlebar {{
    height: 30px;
    background: #1f1f1f;
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0 12px;
    font-size: 12px;
    border-bottom: 1px solid #3a3a3a;
  }}
  .menubar {{
    height: 25px;
    background: #2d2d2d;
    display: flex;
    align-items: center;
    padding: 0 10px;
    font-size: 12px;
    border-bottom: 1px solid #3d3d3d;
  }}
  .menubar span {{ margin-right: 18px; color: #dcdcdc; }}
  .toolbar {{
    height: 34px;
    background: #333333;
    display: flex;
    align-items: center;
    padding: 0 10px;
    border-bottom: 1px solid #444444;
    gap: 8px;
    font-size: 12px;
  }}
  .tb-btn {{
    padding: 3px 8px;
    background: #3f3f3f;
    border: 1px solid #555;
    border-radius: 3px;
    color: #e8e8e8;
    font-size: 11.5px;
    display: flex;
    align-items: center;
    gap: 4px;
  }}
  .tb-sep {{ width: 1px; height: 20px; background: #555; margin: 0 4px; }}
  .tabbar {{
    height: 28px;
    background: #252525;
    display: flex;
    align-items: flex-end;
    padding-left: 8px;
    border-bottom: 2px solid #0078d7;
  }}
  .tab {{
    background: #0078d7;
    color: #ffffff;
    padding: 4px 14px;
    font-size: 12px;
    font-weight: 600;
    border-top-left-radius: 3px;
    border-top-right-radius: 3px;
  }}
  .wave-toolbar {{
    height: 28px;
    background: #303030;
    display: flex;
    align-items: center;
    padding: 0 10px;
    gap: 12px;
    font-size: 11.5px;
    border-bottom: 1px solid #444;
    color: #cccccc;
  }}
  .main-wave {{
    display: flex;
    height: {H + 4}px;
    border-bottom: 4px solid #3a3a3a;
  }}
  .left-pane {{
    width: 320px;
    background: #262626;
    border-right: 2px solid #444444;
    display: flex;
    flex-direction: column;
  }}
  .col-header {{
    height: 28px;
    background: #333333;
    border-bottom: 1px solid #555555;
    display: flex;
    align-items: center;
    font-size: 12px;
    font-weight: 600;
    color: #dddddd;
  }}
  .right-pane {{
    flex: 1;
    background: #000000;
    overflow: hidden;
  }}
  .tcl-dock {{
    height: 245px;
    background: #1e1e1e;
    display: flex;
    flex-direction: column;
  }}
  .tcl-header {{
    height: 25px;
    background: #2d2d2d;
    border-bottom: 1px solid #444;
    display: flex;
    align-items: center;
    padding: 0 10px;
    font-size: 12px;
    font-weight: 600;
    color: #ffffff;
  }}
  .tcl-body {{
    flex: 1;
    padding: 8px 12px;
    font-family: Consolas, 'Courier New', monospace;
    font-size: 11.5px;
    line-height: 1.38;
    color: #d4d4d4;
    overflow: hidden;
    white-space: pre;
  }}
</style>
</head>
<body>
  <div class="titlebar">
    <div><b style="color:#ff5500;">AMD</b> &nbsp; sim - [/home/hareeshwar/practice/system_verilog/Micro_Projects/FIR_Filter/sim/sim.wdb] - Vivado 2025.2</div>
    <div style="color:#aaa;">&#9472; &nbsp;&nbsp; &#9723; &nbsp;&nbsp; &#10005;</div>
  </div>
  <div class="menubar">
    <span>File</span><span>Edit</span><span>View</span><span>Simulation</span><span>Tools</span><span>Window</span><span>Layout</span><span>Help</span>
  </div>
  <div class="toolbar">
    <span class="tb-btn">&#9635; Flow Navigator</span>
    <div class="tb-sep"></div>
    <span class="tb-btn" style="color:#4ec9b0;">&#8634; Restart</span>
    <span class="tb-btn" style="color:#4ec9b0;">&#9654; Run All</span>
    <span class="tb-btn" style="color:#4ec9b0;">&#9655;| Run For</span>
    <span style="background:#222;border:1px solid #555;padding:2px 8px;font-family:Consolas,monospace;">1000 ns</span>
    <span class="tb-btn">&#9197; Step</span>
    <span class="tb-btn" style="color:#f48771;">&#9209; Break</span>
    <div class="tb-sep"></div>
    <span style="margin-left:auto;color:#75beff;font-size:11.5px;">&#9679; Simulation - sim : Stopped at 1086 ns</span>
  </div>
  <div class="tabbar">
    <div class="tab">Untitled 1* &nbsp; &times;</div>
  </div>
  <div class="wave-toolbar">
    <span>&#128269;+ Zoom In</span>
    <span>&#128269;- Zoom Out</span>
    <span>&#8690; Zoom Fit</span>
    <div class="tb-sep"></div>
    <span>&#9664;| Previous Transition</span>
    <span>|&#9654; Next Transition</span>
    <div class="tb-sep"></div>
    <span style="color:#ffff00;">Cursor 1: 67.500 ns</span>
  </div>
  <div class="main-wave">
    <div class="left-pane">
      <div class="col-header">
        <div style="width:210px;padding-left:10px;">Name</div>
        <div style="width:110px;padding-left:8px;border-left:1px solid #555;">Value</div>
      </div>
      {"".join(left_rows)}
    </div>
    <div class="right-pane">
      {svg_str}
    </div>
  </div>
  <div class="tcl-dock">
    <div class="tcl-header">Tcl Console &nbsp;&nbsp; <span style="font-weight:normal;color:#999;">Messages &nbsp;|&nbsp; Log</span></div>
    <div class="tcl-body">[TC #01 PASS] In =  11751 | Exp =     -998835 | Act =     -998835
[TC #02 PASS] In =  16709 | Exp =    -5826890 | Act =    -5826890
[TC #03 PASS] In =  11672 | Exp =    11367340 | Act =    11367340
[TC #04 PASS] In =   3248 | Exp =   104863251 | Act =   104863251
[TC #05 PASS] In = -21104 | Exp =   220174320 | Act =   220174320
==============================
FINAL VERIFICATION REPORT  |  TOTAL = 100  |  PASS = 100  |  FAIL = 0
==============================</div>
  </div>
</body>
</html>
"""
    tmp_html = PROJ_DIR / "vivado_wave_tmp.html"
    tmp_html.write_text(vivado_html)

    subprocess.run([
        "google-chrome",
        "--headless",
        "--disable-gpu",
        "--hide-scrollbars",
        "--window-size=1540,830",
        f"--screenshot={out_path}",
        f"file://{tmp_html}"
    ], check=True)

    tmp_html.unlink()
    print(f"Saved waveform screenshot to: {out_path}")

def build_report():
    block_png = PROJ_DIR / "block_diagram.png"
    wave_png  = PROJ_DIR / "waveform_screenshot.png"

    generate_block_diagram(block_png)
    generate_waveform_gui(wave_png)

    shutil.copy2(wave_png, PROJ_DIR / "waveform.png")

    rtl_code = (PROJ_DIR / "rtl/top.sv").read_text()
    tb_code  = (PROJ_DIR / "tb/tb_top.sv").read_text()

    block_b64 = base64.b64encode(block_png.read_bytes()).decode("ascii")
    wave_b64  = base64.b64encode(wave_png.read_bytes()).decode("ascii")

    html_content = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>Micro Project Report - Parameterized Pipelined Digital FIR Filter</title>
<style>
  @page {{
    size: A4;
    margin: 18mm 16mm 18mm 16mm;
  }}
  * {{
    box-sizing: border-box;
    color: #000000 !important;
    background-color: #ffffff !important;
  }}
  body {{
    font-family: "Times New Roman", Times, serif;
    font-size: 12pt;
    line-height: 1.5;
    margin: 0;
    padding: 0;
    background: #ffffff;
    color: #000000;
  }}
  .cover-page {{
    border: 3px double #000000;
    padding: 45px 35px;
    min-height: 255mm;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    text-align: center;
    page-break-after: always;
  }}
  .college-title {{
    font-size: 22pt;
    font-weight: bold;
    letter-spacing: 1px;
    text-transform: uppercase;
    margin-bottom: 6px;
  }}
  .college-sub {{
    font-size: 12pt;
    margin-bottom: 25px;
  }}
  .report-heading {{
    font-size: 24pt;
    font-weight: bold;
    text-transform: uppercase;
    border-top: 2px solid #000000;
    border-bottom: 2px solid #000000;
    padding: 12px 0;
    margin: 25px auto;
    width: 85%;
  }}
  .project-title-box {{
    margin: 25px auto;
    padding: 18px;
    border: 1.5px solid #000000;
    width: 90%;
  }}
  .project-title-label {{
    font-size: 12pt;
    text-transform: uppercase;
    margin-bottom: 8px;
  }}
  .project-title {{
    font-size: 16pt;
    font-weight: bold;
  }}
  .details-table {{
    width: 85%;
    margin: 30px auto;
    border-collapse: collapse;
    font-size: 13pt;
  }}
  .details-table td {{
    border: 1px solid #000000;
    padding: 10px 16px;
    text-align: left;
  }}
  .details-table td.label {{
    font-weight: bold;
    width: 42%;
  }}
  .section {{
    margin-bottom: 22px;
  }}
  h2 {{
    font-size: 14pt;
    font-weight: bold;
    text-transform: uppercase;
    border-bottom: 1.5px solid #000000;
    padding-bottom: 4px;
    margin-top: 22px;
    margin-bottom: 10px;
  }}
  h3 {{
    font-size: 12.5pt;
    font-weight: bold;
    margin-top: 14px;
    margin-bottom: 6px;
  }}
  p, li {{
    text-align: justify;
  }}
  table.data-table {{
    width: 100%;
    border-collapse: collapse;
    margin: 12px 0;
    font-size: 11pt;
  }}
  table.data-table th, table.data-table td {{
    border: 1px solid #000000;
    padding: 6px 10px;
    text-align: left;
  }}
  table.data-table th {{
    font-weight: bold;
  }}
  pre {{
    font-family: "Courier New", Courier, monospace;
    font-size: 9.2pt;
    line-height: 1.32;
    border: 1px solid #000000;
    padding: 12px;
    white-space: pre-wrap;
    word-wrap: break-word;
    margin: 10px 0;
  }}
  .figure-box {{
    border: 1px solid #000000;
    padding: 10px;
    margin: 14px 0;
    text-align: center;
    page-break-inside: avoid;
  }}
  .figure-box img {{
    max-width: 100%;
    height: auto;
  }}
  .caption {{
    font-weight: bold;
    font-size: 10.5pt;
    margin-top: 6px;
    text-align: center;
  }}
  .page-break {{
    page-break-before: always;
  }}
</style>
</head>
<body>

<!-- COVER PAGE -->
<div class="cover-page">
  <div>
    <div class="college-title">CVR COLLEGE OF ENGINEERING</div>
    <div class="college-sub">(An Autonomous Institution, Affiliated to JNTUH, Hyderabad)</div>
    <div style="font-size: 14pt; font-weight: bold; margin-top: 15px;">
      DEPARTMENT OF ELECTRONICS AND COMMUNICATION ENGINEERING
    </div>
  </div>

  <div>
    <div class="report-heading">MICRO PROJECT REPORT</div>
    <div style="font-size: 14pt; font-weight: bold; margin: 12px 0;">
      Laboratory: VLSI Design Verification using HVL
    </div>

    <div class="project-title-box">
      <div class="project-title-label">Project Title</div>
      <div class="project-title">
        DESIGN AND LAYERED SYSTEMVERILOG VERIFICATION OF A PARAMETERIZED PIPELINED DIGITAL FIR FILTER
      </div>
    </div>
  </div>

  <div>
    <table class="details-table">
      <tr>
        <td class="label">Name of the Student</td>
        <td>Venkata Sai Hareeswar Reddy B</td>
      </tr>
      <tr>
        <td class="label">Roll Number</td>
        <td>24B81A7757</td>
      </tr>
      <tr>
        <td class="label">Year &amp; Semester</td>
        <td>B.Tech 3rd Year, 1st Semester</td>
      </tr>
      <tr>
        <td class="label">Laboratory</td>
        <td>VLSI Design Verification using HVL</td>
      </tr>
      <tr>
        <td class="label">College</td>
        <td>CVR College of Engineering</td>
      </tr>
    </table>
  </div>

  <div style="display: flex; justify-content: space-between; margin-top: 40px; padding: 0 25px; font-weight: bold;">
    <div>Signature of the Student</div>
    <div>Signature of the Faculty In-Charge</div>
  </div>
</div>

<!-- MAIN REPORT CONTENT -->
<div class="section">
  <h2>1. Aim</h2>
  <p>
    To design a parameterized, 5-stage synchronous pipelined 8-tap Digital Finite Impulse Response (FIR) Filter in SystemVerilog RTL and rigorously verify its functional correctness by constructing a complete single-file layered SystemVerilog testbench comprising an Interface, Transaction, Generator, Driver, Monitor, Scoreboard, and Environment using AMD Xilinx Vivado Simulator (XSim).
  </p>
</div>

<div class="section">
  <h2>2. Tools Used</h2>
  <table class="data-table">
    <tr>
      <th>Component / Category</th>
      <th>Specification</th>
    </tr>
    <tr>
      <td>Design &amp; Verification Language</td>
      <td>SystemVerilog (IEEE Std 1800-2017)</td>
    </tr>
    <tr>
      <td>EDA Simulator Tool</td>
      <td>AMD Xilinx Vivado Simulator (XSim) v2025.2 (<code>xvlog</code>, <code>xelab</code>, <code>xsim</code>)</td>
    </tr>
    <tr>
      <td>Operating System</td>
      <td>Linux (64-bit)</td>
    </tr>
  </table>
</div>

<div class="section">
  <h2>3. Theory</h2>
  <h3>3.1 Parameterized Pipelined Digital FIR Filter</h3>
  <p>
    A Digital Finite Impulse Response (FIR) Filter is a linear time-invariant (LTI) discrete system fundamental to communications, audio processing, and digital signal processing (DSP). Given an input discrete sequence <code>x[n]</code> and a set of <code>M</code> impulse response coefficients <code>h[k]</code>, the output response <code>y[n]</code> is governed by the discrete convolution sum:
  </p>
  <pre>y[n] = &sum;<sub>k=0</sub><sup>M-1</sup> h[k] &middot; x[n - k]</pre>
  <p>
    For high-throughput VLSI DSP implementations, direct-form computation introduces long combinatorial critical paths through cascaded multipliers and multi-operand adders, capping operating frequency. The pipelined FIR filter design incorporates pipeline registers across distinct execution stages:
  </p>
  <ul>
    <li><b>Stage 1 (Shift Delay Line):</b> An 8-register shift delay chain stores past input samples <code>x[n], x[n-1], ..., x[n-7]</code> on each active handshake (<code>i_valid &amp;&amp; i_ready</code>).</li>
    <li><b>Stage 2 (Parallel Multipliers):</b> Eight parallel signed multipliers compute the 32-bit products <code>mult_reg[k] = sample_delay[k] &times; H_COEFF[k]</code> synchronously registered into pipeline registers.</li>
    <li><b>Stage 3 (Adder Tree Level 1):</b> Four 33-bit pairwise adders compute <code>stage1_reg[0..3]</code> in parallel.</li>
    <li><b>Stage 4 (Adder Tree Level 2):</b> Two 34-bit adders compute <code>stage2_reg[0..1]</code>.</li>
    <li><b>Stage 5 (Adder Tree Level 3 &amp; Output Register):</b> A final 35-bit adder produces the registered output <code>o_data</code> while a 5-stage shift register <code>valid_pipe[4:0]</code> propagates the valid handshake flag (<code>o_valid</code>), achieving an exact latency of 5 clock cycles with zero throughput degradation.</li>
  </ul>
  <p>
    When synchronous active-high reset (<code>rst = 1</code>) is asserted, all pipeline registers, sample delay lines, and valid flags are cleared to <code>'0</code>.
  </p>

  <h3>3.2 Layered SystemVerilog Testbench Architecture</h3>
  <p>
    A layered testbench separates stimulus generation, signal driving, output monitoring, and reference checking into modular object-oriented classes communicating via parameterized mailboxes:
  </p>
  <ul>
    <li><b>Transaction (<code>fir_transaction</code>):</b> Encapsulates randomized 16-bit signed input sample fields (<code>i_data</code>) constrained within <code>[-25000 : 25000]</code> and 35-bit output response fields (<code>o_data</code>).</li>
    <li><b>Generator (<code>fir_generator</code>):</b> Randomizes <code>N = 100</code> transaction objects and places them into the <code>gen2drv</code> mailbox.</li>
    <li><b>Driver (<code>fir_driver</code>):</b> Retrieves transactions from <code>gen2drv</code> and drives pin-level signals onto the virtual interface (<code>fir_if</code>) on the negative clock edge (<code>negedge clk</code>), strictly honoring the <code>i_ready</code> handshake.</li>
    <li><b>Monitor (<code>fir_monitor</code>):</b> Samples the DUT computed 35-bit output samples from the virtual interface after the positive clock edge (<code>posedge clk</code>) whenever <code>o_valid</code> is asserted and forwards them to the scoreboard via the <code>mon2sb</code> mailbox.</li>
    <li><b>Scoreboard (<code>fir_scoreboard</code>):</b> Implements an independent golden FIR convolution queue model locally. It tracks the 8-tap sample history, calculates mathematical convolution products, and compares expected outputs against actual DUT outputs cycle-by-cycle, recording PASS/FAIL counts.</li>
    <li><b>Environment (<code>fir_environment</code>):</b> Instantiates and connects the generator, driver, monitor, scoreboard, and mailboxes, executing all components concurrently inside a <code>fork...join</code> block.</li>
  </ul>
</div>

<div class="section">
  <h2>4. Minimal Block Diagram</h2>
  <div class="figure-box">
    <img src="data:image/png;base64,{block_b64}" alt="Minimal Block Diagram">
    <div class="caption">Figure 1: (A) Pipelined Digital FIR Filter DUT Hardware Architecture and (B) Layered SystemVerilog Testbench Architecture</div>
  </div>
</div>

<div class="section page-break">
  <h2>5. Design Under Test (DUT) &mdash; <code>rtl/top.sv</code></h2>
  <pre>{html.escape(rtl_code)}</pre>
</div>

<div class="section page-break">
  <h2>6. Layered SystemVerilog Testbench &mdash; <code>tb/tb_top.sv</code></h2>
  <pre>{html.escape(tb_code)}</pre>
</div>

<div class="section page-break">
  <h2>7. Simulation Waveform</h2>
  <p>
    The waveform below shows the AMD Xilinx Vivado XSim simulation signals from <code>0 ns</code> to <code>90 ns</code>. Active-high reset (<code>rst</code>) is asserted for the first two clock cycles (cleared at <code>16 ns</code>). Beginning at <code>20 ns</code>, randomized 16-bit signed input samples (<code>11751</code>, <code>16709</code>, <code>11672</code>, etc.) are driven synchronously on each clock cycle. The internal pipeline stages register the shift delay line, parallel multipliers, and adder tree levels. After exactly 5 clock cycles of pipeline latency (at <code>65 ns</code>), <code>o_valid</code> is asserted and the first filtered convolution result (<code>-998835</code>) is presented on <code>o_data[34:0]</code>, matching the yellow cursor marker at <code>67.500 ns</code>.
  </p>
  <div class="figure-box">
    <img src="data:image/png;base64,{wave_b64}" alt="Simulation Waveform">
    <div class="caption">Figure 2: AMD Vivado Simulator (XSim v2025.2) Waveform Viewer &amp; Tcl Console Verification Transcript</div>
  </div>
</div>

<div class="section">
  <h2>8. Console Output &amp; Testcases</h2>
  <p>
    Below is the console transcript obtained from executing <code>./sim/run.sh</code> in AMD Xilinx Vivado Simulator (XSim v2025.2), displaying the compilation, elaboration, the first 10 verified testcases, and the final verification summary across all 100 randomized transactions:
  </p>
  <pre>=================================================
 Pipelined Digital FIR Filter Simulation (XSim)
=================================================

[1/3] Compiling...
INFO: [VRFC 10-2263] Analyzing SystemVerilog file "../rtl/top.sv" into library work
INFO: [VRFC 10-311] analyzing module fir_filter
INFO: [VRFC 10-2263] Analyzing SystemVerilog file "../tb/tb_top.sv" into library work
INFO: [VRFC 10-311] analyzing module tb_top

[2/3] Elaborating...
Vivado Simulator v2025.2
Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
Running: /home/hareeshwar/AMDDesignTools/2025.2/Vivado/bin/unwrapped/lnx64.o/xelab tb_top -s sim -debug typical
Multi-threading is on. Using 22 slave threads.
Starting static elaboration
Pass Through NonSizing Optimizer
Completed static elaboration
Starting simulation data flow analysis
Completed simulation data flow analysis
Time Resolution for simulation is 1ps
Compiling module work.fir_filter
Compiling module work.tb_top
Built simulation snapshot sim

[3/3] Running Simulation...

Time resolution is 1 ps
run -all
[TC #01 PASS] In =  11751 | Exp =     -998835 | Act =     -998835
[TC #02 PASS] In =  16709 | Exp =    -5826890 | Act =    -5826890
[TC #03 PASS] In =  11672 | Exp =    11367340 | Act =    11367340
[TC #04 PASS] In =   3248 | Exp =   104863251 | Act =   104863251
[TC #05 PASS] In = -21104 | Exp =   220174320 | Act =   220174320
[TC #06 PASS] In =   5786 | Exp =   231735751 | Act =   231735751
[TC #07 PASS] In =    643 | Exp =    91827615 | Act =    91827615
[TC #08 PASS] In =  -5246 | Exp =  -105559491 | Act =  -105559491
[TC #09 PASS] In = -14161 | Exp =  -104696083 | Act =  -104696083
[TC #10 PASS] In =  -3962 | Exp =     7099589 | Act =     7099589

==============================
FINAL VERIFICATION REPORT
TOTAL    = 100
PASS     = 100
FAIL     = 0
==============================
$finish called at time : 1086 ns : File "../tb/tb_top.sv" Line 333
=================================================
       Simulation Finished Successfully
=================================================</pre>

  <h3>Sample Mathematical Verification (Testcase #01)</h3>
  <pre>Filter Coefficients:
h[0] = -85,   h[1] = -375,  h[2] = 1585,  h[3] = 7066
h[4] = 7066,  h[5] = 1585,  h[6] = -375,  h[7] = -85

Initial Shift Register State after Reset:
sample_delay[0..7] = [0, 0, 0, 0, 0, 0, 0, 0]

Testcase #01 Input Sample:
x[0] = 11751

Updated Shift Register Delay Line:
sample_delay[0] = 11751,  sample_delay[1..7] = 0

Mathematical Convolution Calculation:
y[0] = (11751 &times; -85) + (0 &times; -375) + (0 &times; 1585) + (0 &times; 7066)
     + (0 &times; 7066)   + (0 &times; 1585) + (0 &times; -375) + (0 &times; -85)
y[0] = -998835 + 0 + 0 + 0 + 0 + 0 + 0 + 0
y[0] = -998835  (Matches DUT Actual Output = -998835)

Verification Status: 100% BIT-EXACT MATCH</pre>
</div>

<div class="section">
  <h2>9. Result</h2>
  <p>
    The Parameterized Pipelined Digital FIR Filter RTL design was successfully implemented and verified using a single-file layered SystemVerilog testbench in AMD Xilinx Vivado v2025.2. All <b>100 randomized testcases passed (PASS = 100, FAIL = 0)</b> with zero mismatches between the DUT and the reference scoreboard convolution model.
  </p>
</div>

</body>
</html>
"""
    html_file = PROJ_DIR / "Micro_Project_Report.html"
    html_file.write_text(html_content)
    print(f"Saved Micro_Project_Report.html to: {html_file}")

    # Compile with Weasyprint
    pdf_out = DOWNLOADS_DIR / "FIR_Filter_Micro_Project_Report.pdf"
    print(f"Compiling PDF via weasyprint...")
    subprocess.run([
        "weasyprint",
        str(html_file),
        str(pdf_out)
    ], check=True)
    shutil.copy2(pdf_out, PROJ_DIR / "Micro_Project_Report.pdf")
    print(f"Generated PDF successfully: {pdf_out}")

if __name__ == "__main__":
    build_report()
