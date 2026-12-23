/* LuxCore-RV32 Linker Script: 16 KB IMEM @ 0x0000_0000, 16 KB DMEM @ 0x0001_0000 */
ENTRY(_start)

MEMORY {
    IMEM (rx)  : ORIGIN = 0x00000000, LENGTH = 32K
    DMEM (rwx) : ORIGIN = 0x00010000, LENGTH = 16K
}

SECTIONS {
    .text : {
        KEEP(*(.text.start))
        *(.text*)
    } > IMEM

    .rodata : ALIGN(4) {
        *(.rodata*)
        *(.srodata*)
    } > IMEM

    . = ALIGN(4);
    _sidata = .;

    .data : ALIGN(4) {
        _sdata = .;
        *(.data*)
        *(.sdata*)
        . = ALIGN(4);
        _edata = .;
    } > DMEM AT > IMEM

    .bss (NOLOAD) : ALIGN(4) {
        _sbss = .;
        *(.bss*)
        *(.sbss*)
        *(COMMON)
        . = ALIGN(4);
        _ebss = .;
    } > DMEM

    _stack_top = 0x00013FFC;
}
