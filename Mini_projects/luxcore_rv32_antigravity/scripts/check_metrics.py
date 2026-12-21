#!/usr/bin/env python3
"""Parse Vivado post-route utilization & timing reports and compare against LuxCore-RV32 targets."""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIV_DIR = os.path.join(ROOT, "build", "vivado")

def read(name):
    p = os.path.join(VIV_DIR, name)
    if not os.path.exists(p):
        print(f"Missing {p}")
        return ""
    with open(p) as f:
        return f.read()

util = read("post_route_util.rpt")
tim  = read("post_route_timing.rpt")

for label, pat in [
    ("Slice LUTs",      r"\|\s*Slice LUTs\s*\|\s*(\d+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
    ("Slice Registers", r"\|\s*Slice Registers\s*\|\s*(\d+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
    ("Block RAM Tile",  r"\|\s*Block RAM Tile\s*\|\s*([\d.]+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
    ("DSPs",            r"\|\s*DSPs\s*\|\s*(\d+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
    ("Bonded IOB",      r"\|\s*Bonded IOB\s*\|\s*(\d+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
    ("MMCME2_ADV",      r"\|\s*MMCME2_ADV\s*\|\s*(\d+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)"),
]:
    m = re.search(pat, util)
    if m:
        print(f"{label:18s}: {m.group(1):>6s} / {m.group(2):<6s} ({m.group(3)}%)")

m_wns = re.search(r"^\s*([-+]?\d+\.\d+)\s+([-+]?\d+\.\d+)\s+(\d+)\s+(\d+)\s+([-+]?\d+\.\d+)", tim, re.M)
if m_wns:
    print(f"WNS / TNS         : {m_wns.group(1)} ns / {m_wns.group(2)} ns (failing endpoints: {m_wns.group(3)} / {m_wns.group(4)})")
    print(f"WHS               : {m_wns.group(5)} ns")
else:
    for line in tim.splitlines():
        if "Design Timing Summary" in line or "WNS(ns)" in line or "All user specified timing" in line:
            print(line)
