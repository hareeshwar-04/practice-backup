#!/usr/bin/env python3

"""
SystemVerilog Practice Directory Generator
Author: Hareesh

Run:
    python3 setup_sv_practice.py

Creates a complete SystemVerilog learning workspace using
src/build separation.
"""

from pathlib import Path
import stat

ROOT = Path.cwd()

LEVELS = {
    "01_Core_SystemVerilog": [
        "01_Functions_Tasks",
        "02_Arrays",
        "03_Structs_Unions_Enums",
    ],

    "02_Object_Oriented_Programming": [
        "01_Classes_Methods",
        "02_Inheritance",
        "03_Polymorphism",
    ],

    "03_Randomization_Constraints": [
        "01_Randomization",
        "02_Inline_Constraints",
        "03_Constraint_Blocks",
        "04_Pre_Post_Randomize",
    ],

    "04_Synchronization": [
        "01_Events",
        "02_Mailboxes",
        "03_Semaphores",
    ],

    "05_Interfaces": [
        "01_Basic_Interface",
        "02_Modports",
        "03_Clocking_Blocks",
    ],

    "06_Assertions_SVA": [
        "01_Immediate_Assertions",
        "02_Concurrent_Assertions",
        "03_Properties",
        "04_Sequences",
    ],

    "07_Functional_Coverage": [
        "01_Covergroups",
        "02_Coverpoints",
        "03_Cross_Coverage",
    ],

    "08_Verification_Projects": [
        "01_Adder",
        "02_Counter",
        "03_FIFO",
        "04_UART",
        "05_SPI",
        "06_APB",
    ],

    "09_Resume_Level_Projects": [
        "01_UART_Verification",
        "02_SPI_Verification",
        "03_APB_Verification",
        "04_FIFO_Verification",
        "05_Mini_UVM_Like_Environment",
    ]
}


TEST_SV = """module test;

initial begin

    $display("==================================");
    $display("SystemVerilog Practice");
    $display("==================================");

    $finish;
end

endmodule
"""

README = """# Topic

Notes:

- Concept
- Observations
- Important syntax
- Interview questions
"""

RUN_SH = """#!/bin/bash

mkdir -p build
cd build || exit

rm -rf xsim.dir *.jou *.log *.pb

echo
echo "========== Compiling =========="

xvlog -sv ../src/test.sv || exit

echo
echo "========== Elaborating =========="

xelab test -s sim || exit

echo
echo "========== Running =========="

xsim sim -runall

echo
echo "========== Finished =========="
"""

ROOT_README = """# SystemVerilog Practice

Directory Structure

01_Core_SystemVerilog
02_Object_Oriented_Programming
03_Randomization_Constraints
04_Synchronization
05_Interfaces
06_Assertions_SVA
07_Functional_Coverage
08_Verification_Projects
09_Resume_Level_Projects

Each topic contains

src/
build/
README.md
run.sh
"""

GITIGNORE = """build/
xsim.dir/
*.jou
*.log
*.pb
"""


def make_executable(path: Path):
    mode = path.stat().st_mode
    path.chmod(mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


print("\nCreating SystemVerilog Practice Workspace...\n")

for level, topics in LEVELS.items():

    level_path = ROOT / level
    level_path.mkdir(exist_ok=True)

    for topic in topics:

        topic_path = level_path / topic

        src = topic_path / "src"
        build = topic_path / "build"

        src.mkdir(parents=True, exist_ok=True)
        build.mkdir(exist_ok=True)

        (topic_path / "README.md").write_text(README)

        (src / "test.sv").write_text(TEST_SV)

        run = topic_path / "run.sh"
        run.write_text(RUN_SH)
        make_executable(run)

(ROOT / "README.md").write_text(ROOT_README)
(ROOT / ".gitignore").write_text(GITIGNORE)

print("Done!\n")
print("Workspace created successfully.")
print(f"\nLocation:\n{ROOT}")