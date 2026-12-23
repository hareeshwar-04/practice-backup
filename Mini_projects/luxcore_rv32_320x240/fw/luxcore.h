#ifndef LUXCORE_H
#define LUXCORE_H

#include <stdint.h>

// Memory-Mapped Base Addresses (320x240 Option 1 Edition)
#define VGA_FB      ((volatile uint8_t  *)0x10000000u) // 320x240 bytes (76,800 B)
#define VGA_CLUT    ((volatile uint32_t *)0x10020000u) // 256 x 12-bit word entries
#define VGA_HUD     ((volatile uint8_t  *)0x10030000u) // 80x4 ASCII chars

#define RAY_GRID    ((volatile uint8_t  *)0x20000000u) // 40x30 bytes (bits [1:0])
#define RAY_CFG     (*(volatile uint32_t *)0x20000800u) // [7:0]=WALL_PENALTY, [16:8]=MAX_STEPS

#define IO_SW       (*(volatile uint32_t *)0x30000000u)
#define IO_BTN      (*(volatile uint32_t *)0x30000004u) // [0]=U,[1]=D,[2]=L,[3]=R,[4]=C
#define IO_LED      (*(volatile uint32_t *)0x30000008u)
#define IO_SEG7     (*(volatile uint32_t *)0x3000000Cu)
#define IO_CYCLES   (*(volatile uint32_t *)0x30000010u)
#define IO_UART_DAT (*(volatile uint32_t *)0x30000014u)
#define IO_UART_STS (*(volatile uint32_t *)0x30000018u)
#define IO_VBLANK   (*(volatile uint32_t *)0x3000001Cu)
#define IO_FB_CTRL  (*(volatile uint32_t *)0x30000020u)

#define BTN_U 0x01u
#define BTN_D 0x02u
#define BTN_L 0x04u
#define BTN_R 0x08u
#define BTN_C 0x10u

#define MAT_AIR      0u
#define MAT_DRYWALL  1u
#define MAT_CONCRETE 2u
#define MAT_MIRROR   3u

#define FB_W   320
#define FB_H   240
#define GRID_W 40
#define GRID_H 30

// Custom-0 R-type instructions (opcode = 7'b0001011 = 0x0B, funct7 = 0)
// 9-bit coordinate packing for 320x240: {14'b0, y[8:0], x[8:0]}
static inline uint32_t hw_ray_atten(uint32_t x1, uint32_t y1, uint32_t x2, uint32_t y2) {
    uint32_t a = ((y1 & 0x1FFu) << 9) | (x1 & 0x1FFu);
    uint32_t b = ((y2 & 0x1FFu) << 9) | (x2 & 0x1FFu);
    uint32_t res;
    __asm__ volatile (".insn r 0x0B, 0x0, 0x0, %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline uint32_t hw_ray_dist(uint32_t x1, uint32_t y1, int32_t dx, int32_t dy) {
    uint32_t a = ((y1 & 0x1FFu) << 9) | (x1 & 0x1FFu);
    uint32_t b = (((uint32_t)dy & 0xFFu) << 8) | ((uint32_t)dx & 0xFFu);
    uint32_t res;
    __asm__ volatile (".insn r 0x0B, 0x1, 0x0, %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline uint8_t hw_rgb_add(uint8_t a, uint8_t b) {
    uint32_t res;
    __asm__ volatile (".insn r 0x0B, 0x2, 0x0, %0, %1, %2" : "=r"(res) : "r"((uint32_t)a), "r"((uint32_t)b));
    return (uint8_t)res;
}

#endif // LUXCORE_H
