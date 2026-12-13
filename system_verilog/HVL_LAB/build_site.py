#!/usr/bin/env python3
"""
Generator for the HVL_LAB clean, lightweight, cross-browser SystemVerilog website.
Reads all experiment RTL & TB files from /home/hareeshwar/practice/system_verilog/HVL_LAB
and outputs a self-contained, zero-dependency index.html.
"""

import json
import os
import re

BASE_DIR = "/home/hareeshwar/practice/system_verilog/HVL_LAB"

EXPERIMENTS = [
    {
        "id": "exp-01",
        "code": "EXP 01",
        "title": "4-Bit Priority Encoder",
        "category": "Combinational Logic",
        "folder": "priority_encoder",
        "rtl_path": "priority_encoder/rtl/top.sv",
        "tb_path": "priority_encoder/tb/tb_top.sv",
        "sir_tb_path": "TB_SIR_GIVEN/Exp1_STB.sv",
        "desc": "4-to-2 priority encoder with valid indicator and layered SystemVerilog verification environment."
    },
    {
        "id": "exp-02",
        "code": "EXP 02",
        "title": "8-Bit ALU",
        "category": "Arithmetic & Logic",
        "folder": "ALU",
        "rtl_path": "ALU/rtl/top.sv",
        "tb_path": "ALU/tb/tb_top.sv",
        "sir_tb_path": "TB_SIR_GIVEN/Exp2_STB.sv",
        "desc": "8-bit Arithmetic Logic Unit supporting ADD, SUB, AND, OR, XOR, NAND, NOR, and XNOR operations."
    },
    {
        "id": "exp-03",
        "code": "EXP 03",
        "title": "Synchronous FIFO",
        "category": "Sequential / Buffers",
        "folder": "FIFO",
        "rtl_path": "FIFO/rtl/top.sv",
        "tb_path": "FIFO/tb/tb_top.sv",
        "sir_tb_path": "TB_SIR_GIVEN/Exp3_STB.sv",
        "desc": "Parameterized synchronous FIFO queue with full/empty flags and scoreboard queue modeling."
    },
    {
        "id": "exp-04",
        "code": "EXP 04",
        "title": "Universal Shift Register",
        "category": "Sequential Logic",
        "folder": "Universal_shift_register",
        "rtl_path": "Universal_shift_register/rtl/top.sv",
        "tb_path": "Universal_shift_register/tb/tb_top.sv",
        "sir_tb_path": "TB_SIR_GIVEN/Exp4_STB.sv",
        "desc": "4-bit universal shift register supporting hold, shift right, shift left, and parallel load."
    },
    {
        "id": "exp-05",
        "code": "EXP 05",
        "title": "Single Port RAM",
        "category": "Memory Design",
        "folder": "single_port_ram",
        "rtl_path": "single_port_ram/rtl/top.sv",
        "tb_path": "single_port_ram/tb/tb_top.sv",
        "sir_tb_path": "TB_SIR_GIVEN/Exp5_STB.sv",
        "desc": "16x8 synchronous single-port RAM with write-enable control and associative reference check."
    },
    {
        "id": "exp-06a",
        "code": "EXP 06A",
        "title": "1-Way Traffic Light Controller",
        "category": "FSM / Control",
        "folder": "Traffic_Light_Controller/1_Way_Traffic_Light_Controller",
        "rtl_path": "Traffic_Light_Controller/1_Way_Traffic_Light_Controller/rtl/top.sv",
        "tb_path": "Traffic_Light_Controller/1_Way_Traffic_Light_Controller/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "Single-road traffic controller cycling RED (10 cyc), GREEN (10 cyc), and YELLOW (3 cyc)."
    },
    {
        "id": "exp-06b",
        "code": "EXP 06B",
        "title": "2-Way Traffic Light Controller",
        "category": "FSM / Control",
        "folder": "Traffic_Light_Controller/2_Way_Traffic_Light_Controller",
        "rtl_path": "Traffic_Light_Controller/2_Way_Traffic_Light_Controller/rtl/top.sv",
        "tb_path": "Traffic_Light_Controller/2_Way_Traffic_Light_Controller/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "North-South & East-West intersection traffic controller with mutually exclusive green/yellow phases."
    },
    {
        "id": "exp-07",
        "code": "EXP 07",
        "title": "UART (Functional Simulation)",
        "category": "Serial Communication",
        "folder": "UART",
        "rtl_path": "UART/rtl/top.sv",
        "tb_path": "UART/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "Full-duplex UART transmitter & receiver with configurable baud rate divisor and loopback testbench."
    },
    {
        "id": "exp-08",
        "code": "EXP 08",
        "title": "Finite State Machine (FSM)",
        "category": "FSM / Control",
        "folder": "FSM",
        "rtl_path": "FSM/rtl/top.sv",
        "tb_path": "FSM/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "3-state Moore/Mealy FSM (IDLE, LOAD, DONE) verified with randomized stimulus and state reference model."
    },
    {
        "id": "exp-09",
        "code": "EXP 09",
        "title": "4-Request Priority Arbiter",
        "category": "Bus Arbitration",
        "folder": "Arbiter",
        "rtl_path": "Arbiter/rtl/top.sv",
        "tb_path": "Arbiter/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "Synchronous 4-request fixed-priority bus arbiter producing one-hot grant outputs."
    },
    {
        "id": "exp-10",
        "code": "EXP 10",
        "title": "AXI4-Lite Slave & Master TB",
        "category": "Bus Protocol",
        "folder": "AXI4-Lite",
        "rtl_path": "AXI4-Lite/rtl/top.sv",
        "tb_path": "AXI4-Lite/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "5-channel AXI4-Lite slave register interface verified with a layered AXI4-Lite master testbench."
    },
    {
        "id": "exp-11",
        "code": "EXP 11",
        "title": "Dual Port Memory",
        "category": "Memory Design",
        "folder": "dual_port_memory",
        "rtl_path": "dual_port_memory/rtl/top.sv",
        "tb_path": "dual_port_memory/tb/tb_top.sv",
        "sir_tb_path": None,
        "desc": "16x8 synchronous true dual-port RAM (Port A & Port B) with concurrent read/write verification."
    },
]


def read_sv(rel_path):
    if not rel_path:
        return None
    full_path = os.path.join(BASE_DIR, rel_path)
    if not os.path.exists(full_path):
        raise FileNotFoundError(f"Missing file: {full_path}")
    with open(full_path, "r", encoding="utf-8", errors="replace") as f:
        content = f.read()
    # Normalize CRLF to LF and strip trailing whitespace at end of file
    content = content.replace("\r\n", "\n").replace("\r", "\n").rstrip() + "\n"
    return content


def extract_module_name(sv_text):
    m = re.search(r"^\s*module\s+([a-zA-Z_][a-zA-Z0-9_$]*)", sv_text, re.MULTILINE)
    return m.group(1) if m else "top"


def build_data():
    items = []
    for exp in EXPERIMENTS:
        rtl_code = read_sv(exp["rtl_path"])
        tb_code = read_sv(exp["tb_path"])
        tb_no_sb_path = f"{exp['folder']}/tb/tb_no_sb.sv"
        tb_no_sb_code = read_sv(tb_no_sb_path)
        sir_tb_code = read_sv(exp["sir_tb_path"]) if exp.get("sir_tb_path") else None

        rtl_lines = rtl_code.count("\n")
        tb_lines = tb_code.count("\n")
        tb_no_sb_lines = tb_no_sb_code.count("\n") if tb_no_sb_code else 0
        dut_mod = extract_module_name(rtl_code)
        tb_mod = extract_module_name(tb_code)

        items.append({
            "id": exp["id"],
            "code": exp["code"],
            "title": exp["title"],
            "category": exp["category"],
            "folder": exp["folder"],
            "desc": exp["desc"],
            "rtlPath": exp["rtl_path"],
            "tbPath": exp["tb_path"],
            "tbNoSbPath": tb_no_sb_path,
            "sirTbPath": exp["sir_tb_path"],
            "dutModule": dut_mod,
            "tbModule": tb_mod,
            "rtlLines": rtl_lines,
            "tbLines": tb_lines,
            "tbNoSbLines": tb_no_sb_lines,
            "rtl": rtl_code,
            "tb": tb_code,
            "tbNoSb": tb_no_sb_code,
            "sirTb": sir_tb_code,
        })
    return items


HTML_TEMPLATE = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta http-equiv="X-UA-Compatible" content="IE=edge">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>HVL Lab — SystemVerilog Experiments (RTL &amp; TB)</title>
<style>
  :root {
    --bg: #0b0f17;
    --bg-elev: #111824;
    --bg-card: #151e2d;
    --bg-card-hover: #1b273a;
    --bg-code: #080c12;
    --bg-code-hdr: #101722;
    --border: #243247;
    --border-subtle: #192434;
    --text: #e6edf3;
    --text-muted: #8b9bb4;
    --text-dim: #56667f;
    --accent: #3b82f6;
    --accent-hover: #2563eb;
    --accent-soft: rgba(59, 130, 246, 0.14);
    --green: #10b981;
    --green-soft: rgba(16, 185, 129, 0.15);
    --amber: #f59e0b;
    --amber-soft: rgba(245, 158, 11, 0.15);
    --purple: #a855f7;
    --purple-soft: rgba(168, 85, 247, 0.15);
    --code-font-size: 13px;
    --kw: #ff7b72;
    --ty: #79c0ff;
    --nu: #d2a8ff;
    --st: #a5d6ff;
    --sy: #ffa657;
    --cm: #6e7f96;
  }

  body.light-theme {
    --bg: #f4f6fb;
    --bg-elev: #ffffff;
    --bg-card: #ffffff;
    --bg-card-hover: #f8faff;
    --bg-code: #ffffff;
    --bg-code-hdr: #f1f5f9;
    --border: #d8e0ec;
    --border-subtle: #e8eef6;
    --text: #0f172a;
    --text-muted: #475569;
    --text-dim: #94a3b8;
    --accent: #2563eb;
    --accent-hover: #1d4ed8;
    --accent-soft: rgba(37, 99, 235, 0.10);
    --green: #059669;
    --green-soft: rgba(5, 150, 105, 0.12);
    --amber: #d97706;
    --amber-soft: rgba(217, 119, 6, 0.12);
    --purple: #7c3aed;
    --purple-soft: rgba(124, 58, 237, 0.12);
    --kw: #cf222e;
    --ty: #0550ae;
    --nu: #8250df;
    --st: #0a3069;
    --sy: #953800;
    --cm: #6e7781;
  }

  * {
    box-sizing: border-box;
    -webkit-tap-highlight-color: transparent;
  }

  html, body {
    margin: 0;
    padding: 0;
    background-color: var(--bg);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Ubuntu, "Helvetica Neue", Arial, sans-serif;
    line-height: 1.5;
    min-height: 100vh;
  }

  button, select, input {
    font-family: inherit;
  }

  /* Top Navigation Bar */
  .navbar {
    position: sticky;
    top: 0;
    z-index: 200;
    background-color: var(--bg-elev);
    border-bottom: 1px solid var(--border);
    padding: 10px 18px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: 10px;
  }

  .brand-group {
    display: flex;
    align-items: center;
    gap: 12px;
    min-width: 0;
  }

  .brand-logo {
    background: var(--accent);
    color: #ffffff;
    font-weight: 800;
    font-size: 12px;
    letter-spacing: 0.6px;
    padding: 5px 9px;
    border-radius: 6px;
    cursor: pointer;
    user-select: none;
    white-space: nowrap;
  }

  .brand-title {
    font-size: 15px;
    font-weight: 700;
    color: var(--text);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .brand-path {
    font-family: "JetBrains Mono", "Fira Code", Consolas, "Courier New", monospace;
    font-size: 11.5px;
    color: var(--text-muted);
    background: var(--bg-card);
    border: 1px solid var(--border);
    padding: 2px 8px;
    border-radius: 4px;
    white-space: nowrap;
  }

  .nav-controls {
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }

  .btn {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    background: var(--bg-card);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 6px 12px;
    font-size: 12.5px;
    font-weight: 600;
    cursor: pointer;
    transition: background-color 0.12s ease, border-color 0.12s ease, transform 0.06s ease;
    white-space: nowrap;
    text-decoration: none;
    user-select: none;
  }

  .btn:hover {
    background: var(--bg-card-hover);
    border-color: var(--accent);
  }

  .btn:active {
    transform: translateY(1px);
  }

  .btn-primary {
    background: var(--accent);
    border-color: var(--accent);
    color: #ffffff;
  }

  .btn-primary:hover {
    background: var(--accent-hover);
    border-color: var(--accent-hover);
  }

  .btn-copy-whole {
    background: var(--accent);
    border: 1px solid var(--accent);
    color: #ffffff;
    padding: 6px 14px;
    font-size: 12.5px;
    font-weight: 700;
    border-radius: 6px;
    cursor: pointer;
    box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2);
  }

  .btn-copy-whole:hover {
    background: var(--accent-hover);
    border-color: var(--accent-hover);
  }

  .btn-copy-whole.copied {
    background: var(--green) !important;
    border-color: var(--green) !important;
    color: #ffffff !important;
  }

  .btn-sm {
    padding: 4px 9px;
    font-size: 11.5px;
  }

  /* ================== STARTING SCREEN (HOME VIEW) ================== */
  #homeView {
    max-width: 1320px;
    margin: 0 auto;
    padding: 28px 20px 64px 20px;
  }

  .hero-box {
    background: var(--bg-elev);
    border: 1px solid var(--border);
    border-radius: 12px;
    padding: 24px 26px;
    margin-bottom: 24px;
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 18px;
  }

  .hero-left h1 {
    margin: 0 0 6px 0;
    font-size: 22px;
    font-weight: 800;
    letter-spacing: -0.3px;
  }

  .hero-left p {
    margin: 0;
    font-size: 13.5px;
    color: var(--text-muted);
  }

  .hero-search-wrap {
    display: flex;
    align-items: center;
    gap: 10px;
    flex: 1;
    max-width: 440px;
    min-width: 250px;
  }

  .search-input {
    width: 100%;
    background: var(--bg-code);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 10px 14px;
    font-size: 13.5px;
    outline: none;
  }

  .search-input:focus {
    border-color: var(--accent);
    box-shadow: 0 0 0 2px var(--accent-soft);
  }

  .exp-grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(340px, 1fr));
    gap: 16px;
  }

  .exp-card {
    background: var(--bg-card);
    border: 1px solid var(--border);
    border-radius: 10px;
    padding: 18px;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    cursor: pointer;
    transition: border-color 0.14s ease, background-color 0.14s ease, transform 0.12s ease;
    position: relative;
  }

  .exp-card:hover {
    background: var(--bg-card-hover);
    border-color: var(--accent);
    transform: translateY(-2px);
  }

  .card-top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    margin-bottom: 10px;
  }

  .exp-badge {
    background: var(--accent-soft);
    color: var(--accent);
    border: 1px solid rgba(59, 130, 246, 0.35);
    font-weight: 800;
    font-size: 11px;
    padding: 3px 9px;
    border-radius: 999px;
    letter-spacing: 0.4px;
  }

  .exp-cat {
    font-size: 11.5px;
    color: var(--text-muted);
    font-weight: 500;
  }

  .card-title {
    margin: 0 0 6px 0;
    font-size: 16.5px;
    font-weight: 700;
    color: var(--text);
  }

  .card-tb-choice {
    display: flex;
    align-items: center;
    gap: 6px;
    margin: 6px 0 10px 0;
    flex-wrap: wrap;
  }

  .choice-btn {
    font: inherit;
    font-size: 11px;
    font-weight: 600;
    padding: 3px 9px;
    border-radius: 5px;
    cursor: pointer;
    transition: all .14s ease;
    white-space: nowrap;
    border: 1px solid transparent;
  }

  .choice-btn.full {
    background: rgba(59, 130, 246, 0.15);
    color: #60a5fa;
    border-color: rgba(59, 130, 246, 0.35);
  }

  .choice-btn.full:hover {
    background: #2563eb;
    color: #ffffff;
    border-color: #2563eb;
  }

  .choice-btn.compact {
    background: rgba(16, 185, 129, 0.15);
    color: #34d399;
    border-color: rgba(16, 185, 129, 0.35);
  }

  .choice-btn.compact:hover {
    background: #059669;
    color: #ffffff;
    border-color: #059669;
  }

  .card-folder {
    font-family: "JetBrains Mono", "Fira Code", Consolas, "Courier New", monospace;
    font-size: 11.5px;
    color: var(--text-muted);
    margin-bottom: 10px;
    word-break: break-all;
  }

  .card-desc {
    margin: 0 0 16px 0;
    font-size: 12.8px;
    color: var(--text-muted);
    line-height: 1.45;
  }

  .card-footer {
    border-top: 1px solid var(--border-subtle);
    padding-top: 12px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    flex-wrap: wrap;
  }

  .meta-pills {
    display: flex;
    align-items: center;
    gap: 6px;
    flex-wrap: wrap;
  }

  .meta-pill {
    font-family: "JetBrains Mono", "Fira Code", Consolas, monospace;
    font-size: 11px;
    padding: 2px 7px;
    border-radius: 4px;
    font-weight: 600;
  }

  .meta-rtl {
    background: var(--green-soft);
    color: var(--green);
  }

  .meta-tb {
    background: var(--purple-soft);
    color: var(--purple);
  }

  .card-actions {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  /* ================== EXPERIMENT VIEW (SIDE BY SIDE) ================== */
  #expView {
    display: none;
    flex-direction: column;
    height: calc(100vh - 53px);
  }

  .exp-toolbar {
    background: var(--bg-elev);
    border-bottom: 1px solid var(--border);
    padding: 8px 18px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: 10px;
  }

  .exp-toolbar-left {
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }

  .exp-select {
    background: var(--bg-card);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 6px 10px;
    font-size: 13px;
    font-weight: 600;
    outline: none;
    cursor: pointer;
  }

  .exp-select:focus {
    border-color: var(--accent);
  }

  .tlc-switch {
    display: none;
    align-items: center;
    background: var(--bg-code);
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 2px;
    gap: 2px;
  }

  .tlc-btn {
    border: none;
    background: transparent;
    color: var(--text-muted);
    font-size: 11.5px;
    font-weight: 700;
    padding: 4px 10px;
    border-radius: 4px;
    cursor: pointer;
  }

  .tlc-btn.active {
    background: var(--accent);
    color: #ffffff;
  }

  .exp-toolbar-right {
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }

  .code-search-input {
    background: var(--bg-code);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 5px 10px;
    font-size: 12.5px;
    width: 190px;
    outline: none;
  }

  .code-search-input:focus {
    border-color: var(--accent);
  }

  /* Side-by-Side Split Container */
  .split-container {
    flex: 1;
    display: grid;
    grid-template-columns: 44fr 56fr;
    gap: 12px;
    padding: 12px 16px;
    min-height: 0;
    overflow: hidden;
  }

  .split-container.equal-split {
    grid-template-columns: 1fr 1fr;
  }

  .split-container.stacked-split {
    grid-template-columns: 1fr;
    overflow-y: auto;
  }

  .code-panel {
    background: var(--bg-code);
    border: 1px solid var(--border);
    border-radius: 10px;
    display: flex;
    flex-direction: column;
    min-width: 0;
    min-height: 0;
    overflow: hidden;
  }

  .split-container.stacked-split .code-panel {
    min-height: 440px;
    max-height: 680px;
  }

  .panel-header {
    background: var(--bg-code-hdr);
    border-bottom: 1px solid var(--border);
    padding: 9px 14px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 10px;
    flex-wrap: wrap;
  }

  .panel-title-group {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
    flex-wrap: wrap;
  }

  .role-badge {
    font-size: 11px;
    font-weight: 800;
    padding: 3px 8px;
    border-radius: 4px;
    letter-spacing: 0.5px;
    text-transform: uppercase;
  }

  .role-rtl {
    background: var(--green-soft);
    color: var(--green);
    border: 1px solid rgba(16, 185, 129, 0.35);
  }

  .role-tb {
    background: var(--purple-soft);
    color: var(--purple);
    border: 1px solid rgba(168, 85, 247, 0.35);
  }

  .file-path-label {
    font-family: "JetBrains Mono", "Fira Code", Consolas, "Courier New", monospace;
    font-size: 12.5px;
    font-weight: 600;
    color: var(--text);
    word-break: break-all;
  }

  .line-count-badge {
    font-family: "JetBrains Mono", "Fira Code", Consolas, monospace;
    font-size: 11px;
    color: var(--text-muted);
    background: var(--bg-card);
    border: 1px solid var(--border);
    padding: 1px 7px;
    border-radius: 999px;
  }

  .panel-actions {
    display: flex;
    align-items: center;
    gap: 6px;
    flex-wrap: wrap;
  }

  .tb-source-switch {
    display: none;
    align-items: center;
    background: var(--bg-card);
    border: 1px solid var(--border);
    border-radius: 5px;
    padding: 2px;
    gap: 2px;
  }

  .tb-src-btn {
    border: none;
    background: transparent;
    color: var(--text-muted);
    font-size: 11px;
    font-weight: 600;
    padding: 3px 8px;
    border-radius: 4px;
    cursor: pointer;
  }

  .tb-src-btn.active {
    background: var(--accent);
    color: #ffffff;
  }

  .code-scroll {
    flex: 1;
    overflow: auto;
    padding: 10px 0;
    font-family: "JetBrains Mono", "Fira Code", Consolas, "Liberation Mono", "Courier New", monospace;
    font-size: var(--code-font-size);
    line-height: 1.48;
    tab-size: 4;
  }

  .code-table {
    width: 100%;
    border-collapse: collapse;
    border-spacing: 0;
  }

  .code-row:hover {
    background-color: rgba(125, 145, 175, 0.07);
  }

  .code-row.hl-match {
    background-color: rgba(245, 158, 11, 0.22);
  }

  .ln-cell {
    width: 44px;
    min-width: 44px;
    padding: 0 10px 0 8px;
    text-align: right;
    color: var(--text-dim);
    user-select: none;
    -webkit-user-select: none;
    -moz-user-select: none;
    border-right: 1px solid var(--border-subtle);
    vertical-align: top;
    font-size: 0.92em;
  }

  .lc-cell {
    padding: 0 16px 0 12px;
    white-space: pre;
    color: var(--text);
    vertical-align: top;
  }

  body.wrap-lines .lc-cell {
    white-space: pre-wrap;
    word-break: break-word;
  }

  /* Syntax Highlighting Tokens */
  .kw { color: var(--kw); font-weight: 600; }
  .ty { color: var(--ty); }
  .nu { color: var(--nu); }
  .st { color: var(--st); }
  .sy { color: var(--sy); }
  .cm { color: var(--cm); font-style: italic; }

  /* Toast Notification */
  .toast {
    position: fixed;
    bottom: 22px;
    right: 22px;
    background: var(--green);
    color: #ffffff;
    font-weight: 700;
    font-size: 13px;
    padding: 10px 18px;
    border-radius: 8px;
    box-shadow: 0 6px 20px rgba(0, 0, 0, 0.35);
    opacity: 0;
    transform: translateY(10px);
    pointer-events: none;
    transition: opacity 0.18s ease, transform 0.18s ease;
    z-index: 9999;
  }

  .toast.show {
    opacity: 1;
    transform: translateY(0);
  }

  /* Responsive adjustments for smaller screens */
  @media (max-width: 960px) {
    #expView {
      height: auto;
    }
    .split-container {
      grid-template-columns: 1fr !important;
      overflow-y: visible;
    }
    .code-panel {
      max-height: 70vh;
    }
  }
</style>
</head>
<body>

  <!-- Top Navigation Header -->
  <header class="navbar">
    <div class="brand-group">
      <span class="brand-logo" onclick="showHome()" title="Go to Starting Screen">HVL LAB</span>
      <span class="brand-title">SystemVerilog RTL &amp; Testbench Viewer</span>
      <span class="brand-path">practice/system_verilog/HVL_LAB</span>
    </div>
    <div class="nav-controls">
      <button class="btn btn-sm" id="homeNavBtn" onclick="showHome()" style="display:none;">&#8592; Starting Screen</button>
      <button class="btn btn-sm" onclick="toggleWrap()" id="wrapBtn" title="Toggle Line Wrap">Wrap: Off</button>
      <button class="btn btn-sm" onclick="changeFont(-1)" title="Decrease Font Size">A-</button>
      <button class="btn btn-sm" onclick="changeFont(1)" title="Increase Font Size">A+</button>
      <button class="btn btn-sm" onclick="toggleTheme()" id="themeBtn" title="Switch Dark / Light Theme">Light Mode</button>
    </div>
  </header>

  <!-- ================= STARTING SCREEN (EXPERIMENT SELECTOR) ================= -->
  <main id="homeView">
    <div class="hero-box">
      <div class="hero-left">
        <h1>Select an Experiment</h1>
        <p>Click any experiment below to view its <b>RTL (top.sv)</b> and <b>Testbench (tb_top.sv)</b> side by side with 1-click <b>Copy Whole</b> buttons.</p>
      </div>
      <div class="hero-search-wrap">
        <input type="search" id="expFilterInput" class="search-input" placeholder="Filter by experiment name, number, or folder..." oninput="renderExperimentGrid()">
      </div>
    </div>

    <div id="expGrid" class="exp-grid"></div>
  </main>

  <!-- ================= EXPERIMENT SIDE-BY-SIDE VIEW ================= -->
  <section id="expView">
    <div class="exp-toolbar">
      <div class="exp-toolbar-left">
        <button class="btn btn-primary" onclick="showHome()">&#8592; All Experiments</button>
        <button class="btn btn-sm" onclick="stepExperiment(-1)" title="Previous Experiment">&#9664; Prev</button>
        <select id="expDropdown" class="exp-select" onchange="openExperiment(this.value)"></select>
        <button class="btn btn-sm" onclick="stepExperiment(1)" title="Next Experiment">Next &#9654;</button>

        <!-- Shown when viewing Traffic Light Controller (Exp 06A / 06B) -->
        <div id="tlcSwitch" class="tlc-switch">
          <button class="tlc-btn" id="tlc1Btn" onclick="openExperiment('exp-06a')">1-Way TLC</button>
          <button class="tlc-btn" id="tlc2Btn" onclick="openExperiment('exp-06b')">2-Way TLC</button>
        </div>
      </div>

      <div class="exp-toolbar-right">
        <input type="search" id="codeSearchInput" class="code-search-input" placeholder="Search in RTL &amp; TB..." oninput="applyCodeSearch()">
        <select id="layoutSelect" class="exp-select" style="font-size:12px;padding:5px 8px;" onchange="changeSplitLayout(this.value)" title="Panel Layout">
          <option value="default">Side-by-Side (44% / 56%)</option>
          <option value="equal">Side-by-Side (50% / 50%)</option>
          <option value="stacked">Stacked (Top / Bottom)</option>
        </select>
        <button class="btn btn-sm" onclick="copyCombined(this)" title="Copy both RTL and TB together">Copy Both (RTL+TB)</button>
      </div>
    </div>

    <!-- Side-by-Side Panels -->
    <div id="splitContainer" class="split-container">
      <!-- LEFT: RTL Panel -->
      <div class="code-panel">
        <div class="panel-header">
          <div class="panel-title-group">
            <span class="role-badge role-rtl">RTL</span>
            <span id="rtlPathLabel" class="file-path-label">rtl/top.sv</span>
            <span id="rtlLinesBadge" class="line-count-badge">0 lines</span>
          </div>
          <div class="panel-actions">
            <button class="btn btn-sm" onclick="downloadCurrent('rtl')" title="Download top.sv">&#8681; .sv</button>
            <button class="btn-copy-whole" id="copyRtlBtn" onclick="copyWhole('rtl', this)">&#128203; Copy Whole RTL</button>
          </div>
        </div>
        <div id="rtlViewport" class="code-scroll"></div>
      </div>

      <!-- RIGHT: Testbench Panel -->
      <div class="code-panel">
        <div class="panel-header">
          <div class="panel-title-group">
            <span class="role-badge role-tb">TB</span>
            <span id="tbPathLabel" class="file-path-label">tb/tb_top.sv</span>
            <span id="tbLinesBadge" class="line-count-badge">0 lines</span>
          </div>
          <div class="panel-actions">
            <div id="tbSourceSwitch" class="tb-source-switch" title="Switch Testbench Variant">
              <button class="tb-src-btn active" id="tbLabBtn" onclick="setTbVariant('lab')">Full (Scoreboard)</button>
              <button class="tb-src-btn" id="tbNoSbBtn" onclick="setTbVariant('nosb')">No Scoreboard (Compact)</button>
              <button class="tb-src-btn" id="tbSirBtn" onclick="setTbVariant('sir')" style="display:none;">Sir Given TB</button>
            </div>
            <button class="btn btn-sm" onclick="downloadCurrent('tb')" title="Download tb_top.sv">&#8681; .sv</button>
            <button class="btn-copy-whole" id="copyTbBtn" onclick="copyWhole('tb', this)">&#128203; Copy Whole TB</button>
          </div>
        </div>
        <div id="tbViewport" class="code-scroll"></div>
      </div>
    </div>
  </section>

  <div id="toast" class="toast">Copied to clipboard!</div>

<script>
const EXPERIMENTS = __EXPERIMENTS_JSON__;

let currentExpId = null;
let currentTbVariant = 'lab'; // 'lab' or 'sir'
let fontSize = 13;

// SystemVerilog Syntax Highlighter (fast single-pass regex tokenizer)
const SV_KEYWORDS = new Set([
  "module","endmodule","interface","endinterface","class","endclass","package","endpackage",
  "function","endfunction","task","endtask","begin","end","fork","join","join_any","join_none",
  "always","always_comb","always_ff","always_latch","initial","final","assign","deassign",
  "if","else","case","casex","casez","endcase","default","for","foreach","while","repeat",
  "forever","do","break","continue","return","posedge","negedge","or","and","not","xor",
  "nand","nor","xnor","iff","new","this","super","null","local","protected","virtual",
  "pure","extern","static","automatic","rand","randc","constraint","solve","before","dist",
  "inside","with","covergroup","endgroup","coverpoint","cross","bins","illegal_bins","ignore_bins",
  "property","endproperty","sequence","endsequence","assert","assume","cover","expect",
  "clocking","endclocking","modport","import","export","typedef","enum","struct","union",
  "packed","generate","endgenerate","genvar","parameter","localparam","defparam","timeunit","timeprecision"
]);

const SV_TYPES = new Set([
  "logic","bit","reg","wire","byte","shortint","int","longint","integer","time","real",
  "shortreal","realtime","string","event","void","signed","unsigned","input","output","inout",
  "ref","mailbox","semaphore","process"
]);

const TOKEN_REGEX = /(\\/\\*[\\s\\S]*?\\*\\/|\\/\\/.*$)|("(?:\\\\.|[^"\\\\])*")|(`[a-zA-Z_][a-zA-Z0-9_]*)|(\\$[a-zA-Z_][a-zA-Z0-9_]*)|(\\b\\d+'[bBhHdDoO][0-9a-fA-F_xXzZ?]+\\b|\\b\\d+\\.\\d+\\b|\\b\\d+\\b)|(\\b[a-zA-Z_][a-zA-Z0-9_$]*\\b)/gm;

function escapeHtml(str) {
  return str
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function highlightSVLine(line) {
  let result = "";
  let lastIdx = 0;
  TOKEN_REGEX.lastIndex = 0;
  let match;
  while ((match = TOKEN_REGEX.exec(line)) !== null) {
    if (match.index > lastIdx) {
      result += escapeHtml(line.slice(lastIdx, match.index));
    }
    const tok = match[0];
    if (match[1]) {
      result += '<span class="cm">' + escapeHtml(tok) + '</span>';
    } else if (match[2]) {
      result += '<span class="st">' + escapeHtml(tok) + '</span>';
    } else if (match[3] || match[4]) {
      result += '<span class="sy">' + escapeHtml(tok) + '</span>';
    } else if (match[5]) {
      result += '<span class="nu">' + escapeHtml(tok) + '</span>';
    } else if (match[6]) {
      if (SV_KEYWORDS.has(tok)) {
        result += '<span class="kw">' + escapeHtml(tok) + '</span>';
      } else if (SV_TYPES.has(tok)) {
        result += '<span class="ty">' + escapeHtml(tok) + '</span>';
      } else {
        result += escapeHtml(tok);
      }
    }
    lastIdx = TOKEN_REGEX.lastIndex;
  }
  if (lastIdx < line.length) {
    result += escapeHtml(line.slice(lastIdx));
  }
  return result;
}

function renderCodeTable(rawCode, searchQuery) {
  const lines = rawCode.replace(/\\n$/, "").split("\\n");
  const q = (searchQuery || "").trim().toLowerCase();
  let html = '<table class="code-table"><tbody>';
  for (let i = 0; i < lines.length; i++) {
    const ln = i + 1;
    const lineText = lines[i];
    const isMatch = q && lineText.toLowerCase().indexOf(q) !== -1;
    const rowClass = isMatch ? 'code-row hl-match' : 'code-row';
    html += '<tr class="' + rowClass + '">' +
      '<td class="ln-cell">' + ln + '</td>' +
      '<td class="lc-cell">' + (lineText.length ? highlightSVLine(lineText) : ' ') + '</td>' +
      '</tr>';
  }
  html += '</tbody></table>';
  return html;
}

// Universal Cross-Browser Clipboard Copy (works on file://, http://, https://, and all browsers)
function copyTextToClipboard(text, onSuccess) {
  if (navigator.clipboard && window.isSecureContext) {
    navigator.clipboard.writeText(text).then(onSuccess).catch(function() {
      fallbackCopyText(text, onSuccess);
    });
  } else {
    fallbackCopyText(text, onSuccess);
  }
}

function fallbackCopyText(text, onSuccess) {
  const ta = document.createElement("textarea");
  ta.value = text;
  ta.setAttribute("readonly", "");
  ta.style.position = "fixed";
  ta.style.top = "-9999px";
  ta.style.left = "-9999px";
  ta.style.opacity = "0";
  document.body.appendChild(ta);
  ta.focus();
  ta.select();
  ta.setSelectionRange(0, ta.value.length);
  try {
    document.execCommand("copy");
    if (onSuccess) onSuccess();
  } catch (err) {
    window.prompt("Copy to clipboard: Ctrl+C, Enter", text);
  }
  document.body.removeChild(ta);
}

let toastTimer = null;
function showToast(msg) {
  const t = document.getElementById("toast");
  t.textContent = msg;
  t.classList.add("show");
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(function() {
    t.classList.remove("show");
  }, 2000);
}

function flashButton(btn, tempLabel) {
  if (!btn) return;
  const orig = btn.getAttribute("data-orig") || btn.innerHTML;
  btn.setAttribute("data-orig", orig);
  btn.classList.add("copied");
  btn.innerHTML = tempLabel;
  setTimeout(function() {
    btn.classList.remove("copied");
    btn.innerHTML = orig;
  }, 1600);
}

function findExp(expId) {
  for (let i = 0; i < EXPERIMENTS.length; i++) {
    if (EXPERIMENTS[i].id === expId) return EXPERIMENTS[i];
  }
  return null;
}

function renderExperimentGrid() {
  const grid = document.getElementById("expGrid");
  const q = (document.getElementById("expFilterInput").value || "").trim().toLowerCase();
  let html = "";

  for (let i = 0; i < EXPERIMENTS.length; i++) {
    const exp = EXPERIMENTS[i];
    const hay = (exp.code + " " + exp.title + " " + exp.folder + " " + exp.category + " " + exp.dutModule + " " + exp.desc).toLowerCase();
    if (q && hay.indexOf(q) === -1) continue;

    html += '<div class="exp-card" onclick="openExperiment(\\'' + exp.id + '\\')">' +
      '<div>' +
        '<div class="card-top">' +
          '<span class="exp-badge">' + escapeHtml(exp.code) + '</span>' +
          '<span class="exp-cat">' + escapeHtml(exp.category) + '</span>' +
        '</div>' +
        '<h2 class="card-title">' + escapeHtml(exp.title) + '</h2>' +
        '<div class="card-tb-choice" onclick="event.stopPropagation()">' +
          '<button class="choice-btn full" onclick="openExperimentWithVariant(event, \\'' + exp.id + '\\', \\'lab\\')" title="Open with Scoreboard">With Scoreboard</button>' +
          '<button class="choice-btn compact" onclick="openExperimentWithVariant(event, \\'' + exp.id + '\\', \\'nosb\\')" title="Open without Scoreboard (Compact)">Without Scoreboard</button>' +
        '</div>' +
        '<div class="card-folder">' + escapeHtml(exp.folder) + '/</div>' +
        '<p class="card-desc">' + escapeHtml(exp.desc) + '</p>' +
      '</div>' +
      '<div class="card-footer">' +
        '<div class="meta-pills">' +
          '<span class="meta-pill meta-rtl">RTL: ' + exp.rtlLines + 'L</span>' +
          '<span class="meta-pill meta-tb">TB: ' + exp.tbLines + 'L</span>' +
        '</div>' +
        '<div class="card-actions">' +
          '<button class="btn btn-sm" onclick="quickCardCopy(event, \\'' + exp.id + '\\', \\'rtl\\', this)" title="Copy Whole RTL">Copy RTL</button>' +
          '<button class="btn btn-sm" onclick="quickCardCopy(event, \\'' + exp.id + '\\', \\'tb\\', this)" title="Copy Whole TB">Copy TB</button>' +
          '<button class="btn btn-sm btn-primary" onclick="event.stopPropagation(); openExperiment(\\'' + exp.id + '\\')">Open &#8594;</button>' +
        '</div>' +
      '</div>' +
    '</div>';
  }

  if (!html) {
    html = '<div style="grid-column:1/-1;text-align:center;padding:40px;color:var(--text-muted);">No matching experiments found.</div>';
  }
  grid.innerHTML = html;
}

function quickCardCopy( evt, expId, role, btn ) {
  evt.stopPropagation();
  const exp = findExp(expId);
  if (!exp) return;
  const code = role === 'rtl' ? exp.rtl : exp.tb;
  const label = role === 'rtl' ? 'RTL' : 'TB';
  copyTextToClipboard(code, function() {
    flashButton(btn, "&#10003; Copied");
    showToast("Copied whole " + exp.title + " " + label + "!");
  });
}

function populateDropdown() {
  const sel = document.getElementById("expDropdown");
  let html = "";
  for (let i = 0; i < EXPERIMENTS.length; i++) {
    const exp = EXPERIMENTS[i];
    html += '<option value="' + exp.id + '">' + escapeHtml(exp.code + " — " + exp.title) + '</option>';
  }
  sel.innerHTML = html;
}

function openExperiment(expId, skipHash) {
  const exp = findExp(expId);
  if (!exp) return;
  currentExpId = exp.id;
  currentTbVariant = 'lab';

  document.getElementById("homeView").style.display = "none";
  document.getElementById("expView").style.display = "flex";
  document.getElementById("homeNavBtn").style.display = "inline-flex";
  document.getElementById("expDropdown").value = exp.id;

  // Show 1-Way / 2-Way Traffic Light Controller quick switch when in Exp 06A or 06B
  const tlcSwitch = document.getElementById("tlcSwitch");
  if (exp.id === "exp-06a" || exp.id === "exp-06b") {
    tlcSwitch.style.display = "inline-flex";
    document.getElementById("tlc1Btn").className = "tlc-btn" + (exp.id === "exp-06a" ? " active" : "");
    document.getElementById("tlc2Btn").className = "tlc-btn" + (exp.id === "exp-06b" ? " active" : "");
  } else {
    tlcSwitch.style.display = "none";
  }

  // Show TB variant switch
  const tbSwitch = document.getElementById("tbSourceSwitch");
  tbSwitch.style.display = "inline-flex";
  if (currentTbVariant === 'sir' && !exp.sirTb) {
    currentTbVariant = 'lab';
  }
  document.getElementById("tbLabBtn").className = "tb-src-btn" + (currentTbVariant === 'lab' ? " active" : "");
  document.getElementById("tbNoSbBtn").className = "tb-src-btn" + (currentTbVariant === 'nosb' ? " active" : "");
  document.getElementById("tbSirBtn").style.display = exp.sirTb ? "inline-block" : "none";
  document.getElementById("tbSirBtn").className = "tb-src-btn" + (currentTbVariant === 'sir' ? " active" : "");

  renderActiveExperimentPanes();
  document.getElementById("rtlViewport").scrollTop = 0;
  document.getElementById("tbViewport").scrollTop = 0;

  if (!skipHash) {
    try { history.replaceState(null, "", "#" + exp.id); } catch (e) {}
  }
}

function setTbVariant(variant) {
  currentTbVariant = variant;
  document.getElementById("tbLabBtn").className = "tb-src-btn" + (variant === 'lab' ? " active" : "");
  document.getElementById("tbNoSbBtn").className = "tb-src-btn" + (variant === 'nosb' ? " active" : "");
  document.getElementById("tbSirBtn").className = "tb-src-btn" + (variant === 'sir' ? " active" : "");
  renderActiveExperimentPanes();
}

function openExperimentWithVariant(evt, expId, variant) {
  if (evt) evt.stopPropagation();
  currentTbVariant = variant;
  openExperiment(expId);
}

function getActiveTbCode(exp) {
  if (currentTbVariant === 'sir' && exp.sirTb) {
    return exp.sirTb;
  }
  if (currentTbVariant === 'nosb' && exp.tbNoSb) {
    return exp.tbNoSb;
  }
  return exp.tb;
}

function getActiveTbPath(exp) {
  if (currentTbVariant === 'sir' && exp.sirTbPath) {
    return exp.sirTbPath;
  }
  if (currentTbVariant === 'nosb' && exp.tbNoSbPath) {
    return exp.tbNoSbPath;
  }
  return exp.tbPath;
}

function renderActiveExperimentPanes() {
  const exp = findExp(currentExpId);
  if (!exp) return;

  const q = document.getElementById("codeSearchInput").value || "";
  const tbCode = getActiveTbCode(exp);
  const tbPath = getActiveTbPath(exp);
  const tbLineCount = tbCode.replace(/\\n$/, "").split("\\n").length;

  document.getElementById("rtlPathLabel").textContent = exp.rtlPath;
  document.getElementById("rtlLinesBadge").textContent = exp.rtlLines + " lines";
  document.getElementById("rtlViewport").innerHTML = renderCodeTable(exp.rtl, q);

  document.getElementById("tbPathLabel").textContent = tbPath;
  document.getElementById("tbLinesBadge").textContent = tbLineCount + " lines";
  document.getElementById("tbViewport").innerHTML = renderCodeTable(tbCode, q);
}

function applyCodeSearch() {
  renderActiveExperimentPanes();
  const q = (document.getElementById("codeSearchInput").value || "").trim();
  if (q) {
    const firstRtl = document.querySelector("#rtlViewport .hl-match");
    if (firstRtl) firstRtl.scrollIntoView({ behavior: "smooth", block: "center" });
    const firstTb = document.querySelector("#tbViewport .hl-match");
    if (firstTb) firstTb.scrollIntoView({ behavior: "smooth", block: "center" });
  }
}

function showHome(skipHash) {
  currentExpId = null;
  document.getElementById("expView").style.display = "none";
  document.getElementById("homeView").style.display = "block";
  document.getElementById("homeNavBtn").style.display = "none";
  if (!skipHash) {
    try { history.replaceState(null, "", window.location.pathname); } catch (e) {}
  }
  window.scrollTo(0, 0);
}

function stepExperiment(dir) {
  if (!currentExpId) return;
  let idx = 0;
  for (let i = 0; i < EXPERIMENTS.length; i++) {
    if (EXPERIMENTS[i].id === currentExpId) {
      idx = i;
      break;
    }
  }
  const nextIdx = (idx + dir + EXPERIMENTS.length) % EXPERIMENTS.length;
  openExperiment(EXPERIMENTS[nextIdx].id);
}

function copyWhole(role, btn) {
  const exp = findExp(currentExpId);
  if (!exp) return;
  const text = role === 'rtl' ? exp.rtl : getActiveTbCode(exp);
  const label = role === 'rtl' ? "Whole RTL" : "Whole TB";
  copyTextToClipboard(text, function() {
    flashButton(btn, "&#10003; Copied " + label + "!");
    showToast("Copied " + exp.title + " — " + label + " to clipboard!");
  });
}

function copyCombined(btn) {
  const exp = findExp(currentExpId);
  if (!exp) return;
  const tbCode = getActiveTbCode(exp);
  const tbPath = getActiveTbPath(exp);
  const combined = "// ==========================================\\n" +
    "// " + exp.code + ": " + exp.title + "\\n" +
    "// RTL: " + exp.rtlPath + "\\n" +
    "// ==========================================\\n\\n" +
    exp.rtl + "\\n" +
    "// ==========================================\\n" +
    "// TB: " + tbPath + "\\n" +
    "// ==========================================\\n\\n" +
    tbCode;
  copyTextToClipboard(combined, function() {
    flashButton(btn, "&#10003; Copied Both!");
    showToast("Copied combined RTL + TB for " + exp.title + "!");
  });
}

function downloadCurrent(role) {
  const exp = findExp(currentExpId);
  if (!exp) return;
  const text = role === 'rtl' ? exp.rtl : getActiveTbCode(exp);
  const filename = exp.folder.replace(/\\//g, "_") + (role === 'rtl' ? "_top.sv" : "_tb_top.sv");
  const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);
}

function changeSplitLayout(mode) {
  const c = document.getElementById("splitContainer");
  c.classList.remove("equal-split", "stacked-split");
  if (mode === "equal") c.classList.add("equal-split");
  if (mode === "stacked") c.classList.add("stacked-split");
}

function changeFont(delta) {
  fontSize = Math.min(22, Math.max(10, fontSize + delta));
  document.documentElement.style.setProperty("--code-font-size", fontSize + "px");
}

function toggleWrap() {
  document.body.classList.toggle("wrap-lines");
  const on = document.body.classList.contains("wrap-lines");
  document.getElementById("wrapBtn").textContent = "Wrap: " + (on ? "On" : "Off");
}

function toggleTheme() {
  document.body.classList.toggle("light-theme");
  const isLight = document.body.classList.contains("light-theme");
  document.getElementById("themeBtn").textContent = isLight ? "Dark Mode" : "Light Mode";
}

// Keyboard shortcuts: Esc goes back to Starting Screen
document.addEventListener("keydown", function(e) {
  if (e.key === "Escape" && currentExpId && document.activeElement.tagName !== "INPUT") {
    showHome();
  }
});

// Initialize
populateDropdown();
renderExperimentGrid();
if (window.location.hash) {
  const hid = window.location.hash.slice(1);
  if (findExp(hid)) {
    openExperiment(hid, true);
  }
}
</script>
</body>
</html>
"""


def main():
    data = build_data()
    json_str = json.dumps(data, ensure_ascii=False)
    html_out = HTML_TEMPLATE.replace("__EXPERIMENTS_JSON__", json_str)

    out_paths = [
        os.path.join(BASE_DIR, "index.html"),
        os.path.join(BASE_DIR, "HVL_LAB_Website.html"),
    ]
    vmshare_dir = "/home/hareeshwar/VMShare/HVL_LAB"
    if os.path.isdir(vmshare_dir):
        out_paths.append(os.path.join(vmshare_dir, "index.html"))
        out_paths.append(os.path.join(vmshare_dir, "HVL_LAB_Website.html"))

    for path in out_paths:
        with open(path, "w", encoding="utf-8") as f:
            f.write(html_out)
        print(f"Wrote {path} ({os.path.getsize(path) / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
