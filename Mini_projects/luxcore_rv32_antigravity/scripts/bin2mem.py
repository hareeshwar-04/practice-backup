#!/usr/bin/env python3
"""Convert raw little-endian binary to 32-bit word-addressed hex .mem file for Vivado $readmemh."""
import struct
import sys

def main():
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <input.bin> <output.mem> [depth_words=4096]", file=sys.stderr)
        return 1
    in_bin = sys.argv[1]
    out_mem = sys.argv[2]
    depth = int(sys.argv[3]) if len(sys.argv) > 3 else 4096

    with open(in_bin, "rb") as f:
        data = f.read()

    if len(data) > depth * 4:
        print(f"ERROR: Binary ({len(data)} bytes) exceeds IMEM capacity ({depth * 4} bytes)!", file=sys.stderr)
        return 1

    # Pad to 4-byte boundary
    rem = len(data) % 4
    if rem:
        data += b"\x00" * (4 - rem)

    words = [struct.unpack_from("<I", data, i)[0] for i in range(0, len(data), 4)]
    with open(out_mem, "w") as f:
        for w in words:
            f.write(f"{w:08x}\n")
        # Pad remaining entries with NOP (0x00000013) or 0 so Vivado BRAM init has no X
        for _ in range(depth - len(words)):
            f.write("00000000\n")

    print(f"Wrote {out_mem}: {len(words)} code/rodata words ({len(data)} / {depth*4} bytes, {100.0*len(data)/(depth*4):.1f}% full)")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
