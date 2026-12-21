// LuxCore-RV32 Unified 5-Mode Firmware — Showstopper Edition
//   000: Dynamic 2D RGB Lighting (auto-orbiting beacon) + Split-Screen HW vs SW Race (SW0=0)
//   001: Indoor Wi-Fi / 5G RF Signal Heatmap (per-pixel WALL_PENALTY >> 2)
//   010: CCTV Blind-Spot Viewshed (Cyan A / Amber B / Green Overlap / Dark Blind Spot)
//   011: Autonomous Fog-of-War SLAM + 24-beam LiDAR + Kidnapped Robot AMCL Swarm
//   100: Split-View 3D Mirror-Reflecting Dynamically Lit Raycaster + Live 2D Ray-Fan + Oscilloscope
// Pure integer RV32I + custom-0 (RAY.ATTEN / RAY.DIST / RGB.ADD) — zero FPU, zero DDR!

#include "luxcore.h"
#include "inv_d2_lut.h"
#include "floorplan_packed.h"
#include "ray3d_luts.h"

#ifndef GRID_SZ
#define GRID_SZ (GRID_W * GRID_H)
#endif

static uint8_t g_map[GRID_SZ];
static uint8_t g_slam_vis[GRID_SZ]; // 0 = fog of war, 1 = discovered!
static uint8_t g_wall_penalty = 40;
static uint8_t g_max_steps = 160;

// 64-entry sin/cos LUT (Q7: -127..+127)
static const int8_t SIN64[64] = {
       0,   12,   25,   37,   49,   60,   71,   81,
      90,   98,  106,  112,  117,  122,  125,  126,
     127,  126,  125,  122,  117,  112,  106,   98,
      90,   81,   71,   60,   49,   37,   25,   12,
       0,  -12,  -25,  -37,  -49,  -60,  -71,  -81,
     -90,  -98, -106, -112, -117, -122, -125, -126,
    -127, -126, -125, -122, -117, -112, -106,  -98,
     -90,  -81,  -71,  -60,  -49,  -37,  -25,  -12
};

static inline int8_t cos64(uint32_t a) { return SIN64[(a + 16u) & 63u]; }
static inline int8_t sin64(uint32_t a) { return SIN64[a & 63u]; }
static inline int8_t cos256(uint32_t a) { return SIN256_Q7[(a + 64u) & 255u]; }
static inline int8_t sin256(uint32_t a) { return SIN256_Q7[a & 255u]; }

static int32_t imul(int32_t a, int32_t b) {
    int32_t neg = 0;
    if (a < 0) { a = -a; neg ^= 1; }
    if (b < 0) { b = -b; neg ^= 1; }
    uint32_t ua = (uint32_t)a, ub = (uint32_t)b, r = 0;
    while (ub) { if (ub & 1u) r += ua; ua <<= 1; ub >>= 1; }
    return neg ? -(int32_t)r : (int32_t)r;
}

static uint32_t udiv(uint32_t n, uint32_t d) {
    if (d == 0) return 0;
    uint32_t q = 0, r = 0;
    for (int i = 31; i >= 0; i--) {
        r = (r << 1) | ((n >> i) & 1u);
        if (r >= d) { r -= d; q |= (1u << i); }
    }
    return q;
}

static inline uint32_t umod(uint32_t n, uint32_t d) {
    return n - (uint32_t)imul((int32_t)udiv(n, d), (int32_t)d);
}

static inline uint32_t tile_offset(int32_t tx, int32_t ty) {
    return (uint32_t)((ty << 5) + (ty << 3) + tx);
}

static inline uint32_t fb_offset(int32_t x, int32_t y) {
    return (uint32_t)((y << 7) + (y << 5) + x);
}

static inline uint8_t map_at_px(int32_t x, int32_t y) {
    if (x < 0 || x >= FB_W || y < 0 || y >= FB_H) return MAT_CONCRETE;
    return g_map[tile_offset(x >> 2, y >> 2)];
}

static inline uint8_t is_wall_border(int x, int y, uint8_t m) {
    uint8_t xl = (x > 0) ? map_at_px(x - 1, y) : m;
    uint8_t xr = (x < FB_W - 1) ? map_at_px(x + 1, y) : m;
    uint8_t yu = (y > 0) ? map_at_px(x, y - 1) : m;
    uint8_t yd = (y < FB_H - 1) ? map_at_px(x, y + 1) : m;
    return (xl != m || xr != m || yu != m || yd != m) ? 1u : 0u;
}

static inline uint8_t is_tl_bevel(int x, int y, uint8_t m) {
    int tx = x >> 2, ty = y >> 2;
    if (tx == 0 || tx == GRID_W - 1 || ty == 0 || ty == GRID_H - 1) return 0u;
    return (map_at_px(x - 1, y) != m || map_at_px(x, y - 1) != m) ? 1u : 0u;
}

static uint32_t g_rng = 0x13579BDFu;
static uint32_t xrng(void) {
    uint32_t x = g_rng;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    g_rng = x;
    return x;
}

// -----------------------------------------------------------------------------
// Bit-Exact SW Fallbacks (matches ray_engine.sv including rd[16] = hit_axis!)
// -----------------------------------------------------------------------------
static uint32_t sw_ray_atten(uint32_t x1, uint32_t y1, uint32_t x2, uint32_t y2) {
    if (x1 >= FB_W || y1 >= FB_H || x2 >= FB_W || y2 >= FB_H) return 0;
    if ((g_map[tile_offset((int32_t)(x1 >> 2), (int32_t)(y1 >> 2))] & 2u) ||
        (g_map[tile_offset((int32_t)(x2 >> 2), (int32_t)(y2 >> 2))] & 2u)) return 0;

    uint32_t pen = 0, pen_step = (uint32_t)(g_wall_penalty >> 2);
    if (x1 != x2 || y1 != y2) {
        int32_t dx = (int32_t)x2 - (int32_t)x1; if (dx < 0) dx = -dx;
        int32_t dy = (int32_t)y2 - (int32_t)y1; if (dy < 0) dy = -dy;
        int32_t sx = (x2 >= x1) ? 1 : -1, sy = (y2 >= y1) ? 1 : -1;
        int32_t err = dx - dy, cx = (int32_t)x1, cy = (int32_t)y1;
        while (cx != (int32_t)x2 || cy != (int32_t)y2) {
            int32_t e2 = err << 1, stx = (e2 > -dy), sty = (e2 < dx);
            int32_t nx = stx ? (cx + sx) : cx, ny = sty ? (cy + sy) : cy;
            if (stx) err -= dy;
            if (sty) err += dx;
            if (nx < 0 || nx >= FB_W || ny < 0 || ny >= FB_H) return 0;
            uint8_t ma = g_map[tile_offset(nx >> 2, cy >> 2)];
            uint8_t mb = g_map[tile_offset(cx >> 2, ny >> 2)];
            uint8_t mn = g_map[tile_offset(nx >> 2, ny >> 2)];
            if (stx && sty && ((ma & 2u) || (mb & 2u))) return 0;
            if (mn & 2u) return 0;
            if (mn == MAT_DRYWALL) pen += pen_step;
            cx = nx; cy = ny;
        }
    }
    int32_t pdx = (int32_t)x2 - (int32_t)x1, pdy = (int32_t)y2 - (int32_t)y1;
    uint32_t idx = (uint32_t)(imul(pdx, pdx) + imul(pdy, pdy)) >> 4;
    if (idx > 1023u) idx = 1023u;
    uint32_t base = INV_D2_LUT[idx];
    return (base > pen) ? (base - pen) : 0u;
}

static uint32_t sw_ray_dist(uint32_t x1, uint32_t y1, int32_t dx, int32_t dy) {
    if (x1 >= FB_W || y1 >= FB_H) return 0;
    uint8_t sm = g_map[tile_offset((int32_t)(x1 >> 2), (int32_t)(y1 >> 2))];
    if (sm != MAT_AIR) return ((uint32_t)sm << 14);
    if (dx == 0 && dy == 0) return 0;

    int32_t adx = (dx < 0) ? -dx : dx, ady = (dy < 0) ? -dy : dy;
    int32_t sx = (dx < 0) ? -1 : 1, sy = (dy < 0) ? -1 : 1;
    int32_t err = adx - ady, cx = (int32_t)x1, cy = (int32_t)y1;
    uint32_t steps = 0;

    while (steps < g_max_steps) {
        int32_t e2 = err << 1, stx = (e2 > -ady), sty = (e2 < adx);
        int32_t nx = stx ? (cx + sx) : cx, ny = sty ? (cy + sy) : cy;
        if (stx) err -= ady;
        if (sty) err += adx;
        steps++;
        if (nx < 0 || nx >= FB_W || ny < 0 || ny >= FB_H) return steps;
        if (stx && sty) {
            uint8_t ma = g_map[tile_offset(nx >> 2, cy >> 2)];
            if (ma != MAT_AIR) return ((uint32_t)ma << 14) | steps;
            uint8_t mb = g_map[tile_offset(cx >> 2, ny >> 2)];
            if (mb != MAT_AIR) return (1u << 16) | ((uint32_t)mb << 14) | steps;
        }
        uint8_t mn = g_map[tile_offset(nx >> 2, ny >> 2)];
        if (mn != MAT_AIR) {
            uint32_t ax = (sty && !stx) ? (1u << 16) : 0u;
            return ax | ((uint32_t)mn << 14) | steps;
        }
        cx = nx; cy = ny;
    }
    return steps;
}

static inline uint8_t sw_rgb_add(uint8_t a, uint8_t b) {
    uint32_t r = ((a >> 5) & 7u) + ((b >> 5) & 7u);
    uint32_t g = ((a >> 2) & 7u) + ((b >> 2) & 7u);
    uint32_t bl = (a & 3u) + (b & 3u);
    if (r > 7u) r = 7u;
    if (g > 7u) g = 7u;
    if (bl > 3u) bl = 3u;
    return (uint8_t)((r << 5) | (g << 2) | bl);
}

static inline uint32_t ray_atten(int hw, uint32_t x1, uint32_t y1, uint32_t x2, uint32_t y2) {
    return hw ? hw_ray_atten(x1, y1, x2, y2) : sw_ray_atten(x1, y1, x2, y2);
}
static inline uint32_t ray_dist(int hw, uint32_t x1, uint32_t y1, int32_t dx, int32_t dy) {
    return hw ? hw_ray_dist(x1, y1, dx, dy) : sw_ray_dist(x1, y1, dx, dy);
}
static inline uint8_t rgb_add(int hw, uint8_t a, uint8_t b) {
    return hw ? hw_rgb_add(a, b) : sw_rgb_add(a, b);
}

// Compute ray endpoint along (dx, dy) for integer step count dist
static void ray_hit_xy(int32_t x0, int32_t y0, int32_t dx, int32_t dy, uint32_t dist, int32_t *ox, int32_t *oy) {
    int32_t ax = (dx < 0) ? -dx : dx, ay = (dy < 0) ? -dy : dy;
    int32_t am = (ax > ay) ? ax : ay;
    if (am == 0) am = 1;
    *ox = x0 + (int32_t)udiv((uint32_t)imul(ax, (int32_t)dist), (uint32_t)am) * (dx < 0 ? -1 : 1);
    *oy = y0 + (int32_t)udiv((uint32_t)imul(ay, (int32_t)dist), (uint32_t)am) * (dy < 0 ? -1 : 1);
}

// -----------------------------------------------------------------------------
// HUD Helpers
// -----------------------------------------------------------------------------
static void hud_puts(int row, int col, const char *s) {
    int idx = (row << 6) + (row << 4) + col;
    while (*s && col < 80) { VGA_HUD[idx++] = (uint8_t)*s++; col++; }
}
static void hud_puts_pad(int row, int col, const char *s, int width) {
    int idx = (row << 6) + (row << 4) + col, n = 0;
    while (*s && n < width && (col + n) < 80) { VGA_HUD[idx++] = (uint8_t)*s++; n++; }
    while (n < width && (col + n) < 80) { VGA_HUD[idx++] = ' '; n++; }
}
static void hud_put_u32(int row, int col, uint32_t v, int digits) {
    char buf[12];
    for (int i = digits - 1; i >= 0; i--) {
        uint32_t q = udiv(v, 10u);
        buf[i] = (char)('0' + (v - (uint32_t)imul((int32_t)q, 10)));
        v = q;
    }
    buf[digits] = '\0';
    hud_puts(row, col, buf);
}

// -----------------------------------------------------------------------------
// Palettes
// -----------------------------------------------------------------------------
static void set_palette_rgb332(void) {
    for (uint32_t i = 0; i < 256; i++) {
        uint32_t r = ((i >> 5) & 7u) << 1; if (i & 0x80u) r |= 1u;
        uint32_t g = ((i >> 2) & 7u) << 1; if (i & 0x10u) g |= 1u;
        uint32_t b = (i & 3u) * 5u;
        VGA_CLUT[i] = (r << 8) | (g << 4) | b;
    }
}

static void set_palette_heatmap(void) {
    for (uint32_t i = 0; i < 248; i++) {
        uint32_t r = 0, g = 0, b = 0;
        if (i == 0) { r = 0; g = 0; b = 1; }
        else if (i < 55)  { r = udiv((uint32_t)imul((int32_t)i, 12), 55u); b = 6u + udiv((uint32_t)imul((int32_t)i, 6), 55u); }
        else if (i < 110) { uint32_t t = i - 55u; r = 15u; g = udiv((uint32_t)imul((int32_t)t, 9), 55u); b = 1u; }
        else if (i < 168) { uint32_t t = i - 110u; r = 15u; g = 9u + udiv((uint32_t)imul((int32_t)t, 6), 58u); b = 1u; }
        else { uint32_t t = i - 168u; r = 15u - udiv((uint32_t)imul((int32_t)t, 14), 80u); g = 15u; b = 2u + udiv((uint32_t)imul((int32_t)t, 3), 80u); }
        VGA_CLUT[i] = (r << 8) | (g << 4) | b;
    }
    VGA_CLUT[248] = 0x531u; VGA_CLUT[249] = 0xBBBu; VGA_CLUT[250] = 0xB84u;
    VGA_CLUT[251] = 0x778u; VGA_CLUT[252] = 0x2CDu; VGA_CLUT[253] = 0xFFFu;
    VGA_CLUT[254] = 0x0FFu; VGA_CLUT[255] = 0xF4Fu;
}

static void set_palette_cctv(void) {
    VGA_CLUT[0] = 0x311u; VGA_CLUT[1] = 0x19Fu; VGA_CLUT[2] = 0xFB2u; VGA_CLUT[3] = 0x1D5u;
    VGA_CLUT[4] = 0xB84u; VGA_CLUT[5] = 0x778u; VGA_CLUT[6] = 0x2CDu; VGA_CLUT[7] = 0x19Fu;
    VGA_CLUT[8] = 0xFB2u; VGA_CLUT[9] = 0x531u; VGA_CLUT[10] = 0xFFFu; VGA_CLUT[11] = 0xBBBu;
}

static void set_palette_lidar(void) {
    VGA_CLUT[0] = 0x000u; // Undiscovered fog of war (pitch black)
    VGA_CLUT[1] = 0x023u; // Discovered free floor (deep slate-navy)
    VGA_CLUT[4] = 0x094u; // Laser beam
    VGA_CLUT[5] = 0xFA2u; // Hit: drywall (amber)
    VGA_CLUT[6] = 0xF90u; // Particle (searching)
    VGA_CLUT[7] = 0xF32u; // Particle (locked)
    VGA_CLUT[8] = 0xFFFu; // True robot
    VGA_CLUT[9] = 0xF0Fu; // Mean AI estimate
    VGA_CLUT[11] = 0x0F4u; // Robot ring
    VGA_CLUT[12] = 0xFFFu; // Hit: concrete (white)
    VGA_CLUT[13] = 0x0FFu; // Hit: mirror (cyan)
    VGA_CLUT[14] = 0xB84u; // Discovered drywall
    VGA_CLUT[15] = 0x778u; // Discovered concrete
    VGA_CLUT[16] = 0x2CDu; // Discovered mirror
    VGA_CLUT[17] = 0x531u; // Drywall rim
    VGA_CLUT[18] = 0xBBBu; // Concrete bevel
}

static void set_palette_3d(void) {
    // 0..15: Ceiling night-sky gradient
    for (uint32_t i = 0; i < 16; i++) {
        uint32_t v = i >> 2;
        VGA_CLUT[i] = (v << 8) | ((v + 1u) << 4) | (v + 3u);
    }
    // 16..31: Warm floor gradient
    for (uint32_t i = 0; i < 16; i++) {
        uint32_t v = 1u + (i >> 1);
        VGA_CLUT[16 + i] = ((v + 1u) << 8) | (v << 4) | (v > 0 ? v - 1u : 0u);
    }
    // 32..47: Brick Drywall (lit terracotta -> dark fog)
    for (uint32_t i = 0; i < 16; i++) {
        uint32_t r = 1u + udiv((uint32_t)imul((int32_t)i, 14), 15u);
        uint32_t g = udiv((uint32_t)imul((int32_t)i, 7), 15u);
        uint32_t b = udiv((uint32_t)imul((int32_t)i, 3), 15u);
        VGA_CLUT[32 + i] = (r << 8) | (g << 4) | b;
    }
    // 48..63: Stone Concrete (lit cool grey -> dark fog)
    for (uint32_t i = 0; i < 16; i++) {
        uint32_t v = 1u + udiv((uint32_t)imul((int32_t)i, 13), 15u);
        VGA_CLUT[48 + i] = (v << 8) | (v << 4) | ((v < 15u) ? v + 1u : 15u);
    }
    // 64..79: Mirror-tinted Reflection Ramp (cool cyan-tinted reflected brick/stone!)
    for (uint32_t i = 0; i < 16; i++) {
        uint32_t r = udiv((uint32_t)imul((int32_t)i, 5), 15u);
        uint32_t g = 2u + udiv((uint32_t)imul((int32_t)i, 13), 15u);
        uint32_t b = 3u + udiv((uint32_t)imul((int32_t)i, 12), 15u);
        VGA_CLUT[64 + i] = (r << 8) | (g << 4) | b;
    }
    // 80..89: Special shading / mortar / console UI colors
    VGA_CLUT[80] = 0x111u; // mortar
    VGA_CLUT[81] = 0xFFFu; // mirror glint / crisp white divider / text dot
    VGA_CLUT[82] = 0xFF2u; // orbiting golden beacon light!
    VGA_CLUT[83] = 0x012u; // sleek dark midnight-navy engineering console bg
    VGA_CLUT[84] = 0x234u; // console panel border / frame
    VGA_CLUT[85] = 0x0F6u; // oscilloscope GOOD bar (green)
    VGA_CLUT[86] = 0xFD0u; // oscilloscope WARN bar (yellow)
    VGA_CLUT[87] = 0xF22u; // oscilloscope OVER bar (red)
    VGA_CLUT[88] = 0x0CFu; // 30Hz target reference line (cyan)
    VGA_CLUT[89] = 0x0E9u; // Reflected ray line on 2D map (bright cyan-green)
    // 90..99: Minimap colors
    VGA_CLUT[90] = 0x112u; // air
    VGA_CLUT[91] = 0xB64u; // drywall
    VGA_CLUT[92] = 0x778u; // concrete
    VGA_CLUT[93] = 0x2DFu; // mirror
    VGA_CLUT[94] = 0xFF0u; // player dot
    VGA_CLUT[95] = 0xF32u; // facing vector
    VGA_CLUT[96] = 0x0A4u; // primary FOV ray (green)
    VGA_CLUT[97] = 0x1EFu; // bounced mirror ray (bright cyan!)
    VGA_CLUT[98] = 0xF82u; // warm reflected brick tint
    VGA_CLUT[99] = 0x678u; // reflected stone tint
}

// -----------------------------------------------------------------------------
// Drawing Helpers
// -----------------------------------------------------------------------------
static void draw_marker(int cx, int cy, uint8_t core, uint8_t ring) {
    for (int dy = -2; dy <= 2; dy++)
        for (int dx = -2; dx <= 2; dx++) {
            int x = cx + dx, y = cy + dy;
            if (x < 0 || x >= FB_W || y < 0 || y >= FB_H) continue;
            int ad = (dx < 0 ? -dx : dx) + (dy < 0 ? -dy : dy);
            if (ad <= 1) VGA_FB[fb_offset(x, y)] = core;
            else if (ad == 2) VGA_FB[fb_offset(x, y)] = ring;
        }
}

static void draw_ring(int cx, int cy, int r, uint8_t col) {
    for (int d = -r; d <= r; d++) {
        if (cx + d >= 0 && cx + d < FB_W) {
            if (cy - r >= 0 && cy - r < FB_H) VGA_FB[fb_offset(cx + d, cy - r)] = col;
            if (cy + r >= 0 && cy + r < FB_H) VGA_FB[fb_offset(cx + d, cy + r)] = col;
        }
        if (cy + d >= 0 && cy + d < FB_H) {
            if (cx - r >= 0 && cx - r < FB_W) VGA_FB[fb_offset(cx - r, cy + d)] = col;
            if (cx + r >= 0 && cx + r < FB_W) VGA_FB[fb_offset(cx + r, cy + d)] = col;
        }
    }
}

static void draw_line(int x0, int y0, int x1, int y1, uint8_t col) {
    int dx = x1 - x0; if (dx < 0) dx = -dx;
    int dy = y1 - y0; if (dy < 0) dy = -dy;
    int sx = (x1 >= x0) ? 1 : -1, sy = (y1 >= y0) ? 1 : -1;
    int err = dx - dy;
    for (int k = 0; k < 200; k++) {
        if (x0 >= 0 && x0 < FB_W && y0 >= 0 && y0 < FB_H) VGA_FB[fb_offset(x0, y0)] = col;
        if (x0 == x1 && y0 == y1) break;
        int e2 = err << 1;
        if (e2 > -dy) { err -= dy; x0 += sx; }
        if (e2 <  dx) { err += dx; y0 += sy; }
    }
}

static void draw_line_clipped(int x0, int y0, int x1, int y1, uint8_t col, int xmin, int ymin, int xmax, int ymax) {
    int dx = x1 - x0; if (dx < 0) dx = -dx;
    int dy = y1 - y0; if (dy < 0) dy = -dy;
    int sx = (x1 >= x0) ? 1 : -1, sy = (y1 >= y0) ? 1 : -1;
    int err = dx - dy;
    for (int k = 0; k < 80; k++) {
        if (x0 >= xmin && x0 <= xmax && y0 >= ymin && y0 <= ymax) VGA_FB[fb_offset(x0, y0)] = col;
        if (x0 == x1 && y0 == y1) break;
        int e2 = err << 1;
        if (e2 > -dy) { err -= dy; x0 += sx; }
        if (e2 <  dx) { err += dx; y0 += sy; }
    }
}

// -----------------------------------------------------------------------------
// State
// -----------------------------------------------------------------------------
typedef struct { uint8_t x, y; } pos_t;
static pos_t g_lights[3]  = { {32, 24}, {118, 54}, {82, 92} };
static pos_t g_routers[2] = { {36, 30}, {132, 82} };
static pos_t g_cams[2]    = { {32, 22}, {128, 76} };
static int   g_active_src = 0;

// Split-screen HW vs SW race state (Mode 000 when SW0=0)
static int      g_sw_sweep_y = 0;
static uint32_t g_hw_half_cyc = 0, g_sw_row_cyc = 0;

// Autonomous SLAM + AMCL state (Mode 011)
#define NUM_PARTICLES 64
#define SLAM_BEAMS    24
typedef struct { uint8_t x, y; uint16_t w; } particle_t;
static pos_t      g_robot = { 80, 68 };
static int8_t     g_rob_vx = 2, g_rob_vy = -1;
static particle_t g_parts[NUM_PARTICLES];
static uint8_t    g_robot_scan[8];

// Split-view 3D mirror raycaster state (Mode 100) — Q8 fixed-point smooth pose!
static int32_t  g_fp_x_q8   = 88 * 256;
static int32_t  g_fp_y_q8   = 58 * 256;
static uint32_t g_fp_yaw_q8 = 0; // 0..65535 (yaw_ang = (g_fp_yaw_q8 >> 8) & 255)
static uint32_t g_anim_t = 0;
static uint8_t  g_scope[40];
static uint8_t  g_scope_idx = 0;
static uint16_t g_last_bounces = 0, g_last_rays = 0;

static void init_map_and_tables(void) {
    for (int y = 0; y < GRID_H; y++) {
        for (int x = 0; x < GRID_W; x++) {
            uint32_t idx = tile_offset(x, y);
            uint8_t m = (FLOORPLAN_PACKED[idx >> 2] >> ((idx & 3u) << 1)) & 3u;
            g_map[idx] = m;
            RAY_GRID[idx] = m;
            g_slam_vis[idx] = 0u;
        }
    }
    for (int i = 0; i < 40; i++) g_scope[i] = 10;
}

static void scatter_particles(void) {
    for (int i = 0; i < NUM_PARTICLES; i++) {
        uint8_t px, py;
        do {
            px = (uint8_t)(8u + umod(xrng(), 144u));
            py = (uint8_t)(8u + umod(xrng(), 104u));
        } while (map_at_px(px, py) != MAT_AIR);
        g_parts[i].x = px; g_parts[i].y = py; g_parts[i].w = 1;
    }
}

static void try_move(pos_t *p, int dx, int dy) {
    int nx = (int)p->x + dx, ny = (int)p->y + dy;
    if (nx >= 6 && nx < FB_W - 6 && map_at_px(nx, p->y) == MAT_AIR) p->x = (uint8_t)nx;
    if (ny >= 6 && ny < FB_H - 6 && map_at_px(p->x, ny) == MAT_AIR) p->y = (uint8_t)ny;
}

static void set_ray_cfg(uint8_t pen, uint8_t maxs) {
    g_wall_penalty = pen; g_max_steps = maxs;
    RAY_CFG = ((uint32_t)maxs << 8) | (uint32_t)pen;
}

// -----------------------------------------------------------------------------
// Mode 000: Dynamic 2D RGB Lighting + Live Split-Screen HW vs SW Race (SW0=0)!
// -----------------------------------------------------------------------------
static void render_light_pixel(int hw, int x, int y, uint32_t row) {
    uint8_t m = g_map[tile_offset(x >> 2, y >> 2)];
    if      (m == MAT_CONCRETE) VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 0xDBu : 0x92u;
    else if (m == MAT_MIRROR)   VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 0xFFu : 0x1Fu;
    else if (m == MAT_DRYWALL)  VGA_FB[row + x] = is_wall_border(x, y, m) ? 0x6Cu : 0xDAu;
    else {
        uint32_t i0 = ray_atten(hw, g_lights[0].x, g_lights[0].y, (uint32_t)x, (uint32_t)y);
        uint32_t i1 = ray_atten(hw, g_lights[1].x, g_lights[1].y, (uint32_t)x, (uint32_t)y);
        uint32_t i2 = ray_atten(hw, g_lights[2].x, g_lights[2].y, (uint32_t)x, (uint32_t)y);
        uint8_t c0 = (uint8_t)((i0 >> 5) << 5);
        uint8_t c1 = (uint8_t)((i1 >> 5) << 2);
        uint8_t c2 = (uint8_t)(i2 >> 6);
        VGA_FB[row + x] = rgb_add(hw, rgb_add(hw, c0, c1), c2);
    }
}

static void render_lighting(int hw) {
    set_ray_cfg(85, 160);
    // Gentle auto-orbit of green light so the screen is NEVER frozen!
    int ox = 104 + ((cos64(g_anim_t) * 14) >> 7);
    int oy = 56  + ((sin64(g_anim_t) * 12) >> 7);
    if (map_at_px(ox, oy) == MAT_AIR) { g_lights[1].x = (uint8_t)ox; g_lights[1].y = (uint8_t)oy; }

    if (hw) {
        for (int y = 0; y < FB_H; y++) {
            uint32_t row = fb_offset(0, y);
            for (int x = 0; x < FB_W; x++) render_light_pixel(1, x, y, row);
        }
    } else {
        // SPLIT-SCREEN HW vs SW RACE: Left half = fluid HW, Right half = SW sweeping row-by-row!
        uint32_t t0 = IO_CYCLES;
        for (int y = 0; y < FB_H; y++) {
            uint32_t row = fb_offset(0, y);
            for (int x = 0; x < 79; x++) render_light_pixel(1, x, y, row);
            VGA_FB[row + 79] = 0xFFu;
            VGA_FB[row + 80] = 0xFFu;
        }
        g_hw_half_cyc = IO_CYCLES - t0;

        // Sweep 6 SW rows per frame with a bright white scanline bar!
        uint32_t s0 = IO_CYCLES;
        for (int s = 0; s < 6; s++) {
            int y = g_sw_sweep_y;
            uint32_t row = fb_offset(0, y);
            for (int x = 81; x < FB_W; x++) render_light_pixel(0, x, y, row);
            g_sw_sweep_y++;
            if (g_sw_sweep_y >= FB_H) g_sw_sweep_y = 0;
        }
        g_sw_row_cyc = IO_CYCLES - s0;
        // Bright scanline cursor showing where SW CPU currently is
        uint32_t scan_row = fb_offset(0, g_sw_sweep_y);
        for (int x = 81; x < FB_W; x++) VGA_FB[scan_row + x] = 0xFFu;
    }

    draw_marker(g_lights[0].x, g_lights[0].y, 0xFFu, 0xE0u);
    draw_marker(g_lights[1].x, g_lights[1].y, 0xFFu, 0x1Cu);
    draw_marker(g_lights[2].x, g_lights[2].y, 0xFFu, 0x03u);
    draw_ring(g_lights[g_active_src].x, g_lights[g_active_src].y, 4, 0xFFu);
}

// -----------------------------------------------------------------------------
// Mode 001: Indoor Wi-Fi / 5G RF Signal Heatmap
// -----------------------------------------------------------------------------
static void render_wifi(int hw) {
    set_ray_cfg(40, 160);
    for (int y = 0; y < FB_H; y++) {
        uint32_t row = fb_offset(0, y);
        for (int x = 0; x < FB_W; x++) {
            uint8_t m = g_map[tile_offset(x >> 2, y >> 2)];
            if      (m == MAT_CONCRETE) VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 249u : 251u;
            else if (m == MAT_MIRROR)   VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 253u : 252u;
            else if (m == MAT_DRYWALL)  VGA_FB[row + x] = is_wall_border(x, y, m) ? 248u : 250u;
            else {
                uint32_t s0 = ray_atten(hw, g_routers[0].x, g_routers[0].y, (uint32_t)x, (uint32_t)y);
                uint32_t s1 = ray_atten(hw, g_routers[1].x, g_routers[1].y, (uint32_t)x, (uint32_t)y);
                uint32_t best = (s0 > s1) ? s0 : s1;
                VGA_FB[row + x] = (uint8_t)((best > 247u) ? 247u : best);
            }
        }
    }
    draw_ring(g_routers[0].x, g_routers[0].y, 5, 253);
    draw_ring(g_routers[1].x, g_routers[1].y, 5, 253);
    draw_marker(g_routers[0].x, g_routers[0].y, 253, 254);
    draw_marker(g_routers[1].x, g_routers[1].y, 253, 255);
}

// -----------------------------------------------------------------------------
// Mode 010: CCTV Blind-Spot Viewshed
// -----------------------------------------------------------------------------
static void render_cctv(int hw) {
    set_ray_cfg(255, 160);
    for (int y = 0; y < FB_H; y++) {
        uint32_t row = fb_offset(0, y);
        for (int x = 0; x < FB_W; x++) {
            uint8_t m = g_map[tile_offset(x >> 2, y >> 2)];
            if      (m == MAT_CONCRETE) VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 11u : 5u;
            else if (m == MAT_MIRROR)   VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 10u : 6u;
            else if (m == MAT_DRYWALL)  VGA_FB[row + x] = is_wall_border(x, y, m) ? 9u : 4u;
            else {
                uint32_t a = ray_atten(hw, g_cams[0].x, g_cams[0].y, (uint32_t)x, (uint32_t)y);
                uint32_t b = ray_atten(hw, g_cams[1].x, g_cams[1].y, (uint32_t)x, (uint32_t)y);
                VGA_FB[row + x] = (uint8_t)(((a > 8u) ? 1u : 0u) | ((b > 8u) ? 2u : 0u));
            }
        }
    }
    draw_ring(g_cams[0].x, g_cams[0].y, 4, 10);
    draw_ring(g_cams[1].x, g_cams[1].y, 4, 10);
    draw_marker(g_cams[0].x, g_cams[0].y, 10, 7);
    draw_marker(g_cams[1].x, g_cams[1].y, 10, 8);
}

// -----------------------------------------------------------------------------
// Mode 011: Autonomous Fog-of-War SLAM + 24-beam LiDAR + Kidnap AMCL
// -----------------------------------------------------------------------------
static void render_slam(int hw, int do_scatter, int manual_move) {
    set_ray_cfg(40, 160);
    if (do_scatter) scatter_particles();

    // Auto-patrol gently when user isn't steering with buttons
    if (!manual_move && (g_anim_t & 1u) == 0u) {
        int nx = (int)g_robot.x + g_rob_vx;
        int ny = (int)g_robot.y + g_rob_vy;
        if (nx < 10 || nx >= FB_W - 10 || map_at_px(nx, g_robot.y) != MAT_AIR) g_rob_vx = (int8_t)(-g_rob_vx);
        else g_robot.x = (uint8_t)nx;
        if (ny < 10 || ny >= FB_H - 10 || map_at_px(g_robot.x, ny) != MAT_AIR) g_rob_vy = (int8_t)(-g_rob_vy);
        else g_robot.y = (uint8_t)ny;
    }

    // 1. Fire 24 LiDAR beams, uncover discovered fog-of-war tiles live!
    int32_t hx[SLAM_BEAMS], hy[SLAM_BEAMS];
    uint8_t hmat[SLAM_BEAMS];
    for (int k = 0; k < SLAM_BEAMS; k++) {
        uint32_t ang = udiv((uint32_t)imul(k, 64), SLAM_BEAMS);
        int32_t dx = cos64(ang), dy = sin64(ang);
        uint32_t res = ray_dist(hw, g_robot.x, g_robot.y, dx, dy);
        uint32_t dist = res & 0x3FFFu;
        hmat[k] = (uint8_t)((res >> 14) & 3u);
        if ((k % 3) == 0) g_robot_scan[k / 3] = (uint8_t)((dist > 255u) ? 255u : dist);

        ray_hit_xy(g_robot.x, g_robot.y, dx, dy, dist, &hx[k], &hy[k]);
        // Uncover tiles along the beam + the wall tile it hit
        for (int s = 0; s <= (int)dist; s += 4) {
            int32_t px, py;
            ray_hit_xy(g_robot.x, g_robot.y, dx, dy, (uint32_t)s, &px, &py);
            if (px >= 0 && px < FB_W && py >= 0 && py < FB_H)
                g_slam_vis[tile_offset(px >> 2, py >> 2)] = 1u;
        }
        if (hx[k] >= 0 && hx[k] < FB_W && hy[k] >= 0 && hy[k] < FB_H)
            g_slam_vis[tile_offset(hx[k] >> 2, hy[k] >> 2)] = 1u;
    }

    // 2. Score 64 AMCL particles
    uint32_t best_w = 0, w_sum = 0, mx_sum = 0, my_sum = 0;
    int best_i = 0;
    for (int i = 0; i < NUM_PARTICLES; i++) {
        uint32_t err = 0;
        for (int b = 0; b < 8; b++) {
            uint32_t ang = (uint32_t)(b << 3);
            int32_t d = (int32_t)(ray_dist(hw, g_parts[i].x, g_parts[i].y, cos64(ang), sin64(ang)) & 0x3FFFu);
            int32_t diff = d - (int32_t)g_robot_scan[b];
            if (diff < 0) diff = -diff;
            err += (uint32_t)diff;
        }
        uint32_t w = (err >= 512u) ? 1u : (512u - err);
        g_parts[i].w = (uint16_t)w;
        w_sum += w;
        mx_sum += (uint32_t)imul((int32_t)g_parts[i].x, (int32_t)w);
        my_sum += (uint32_t)imul((int32_t)g_parts[i].y, (int32_t)w);
        if (w > best_w) { best_w = w; best_i = i; }
    }
    int32_t bx = g_parts[best_i].x, by = g_parts[best_i].y;
    int32_t est_x = w_sum ? (int32_t)udiv(mx_sum, w_sum) : bx;
    int32_t est_y = w_sum ? (int32_t)udiv(my_sum, w_sum) : by;

    // 3. Draw fog-of-war + discovered tiles cleanly
    for (int y = 0; y < FB_H; y++) {
        uint32_t row = fb_offset(0, y);
        int ty = y >> 2;
        for (int x = 0; x < FB_W; x++) {
            uint32_t tidx = tile_offset(x >> 2, ty);
            if (!g_slam_vis[tidx]) { VGA_FB[row + x] = 0u; continue; }
            uint8_t m = g_map[tidx];
            if      (m == MAT_CONCRETE) VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 18u : 15u;
            else if (m == MAT_MIRROR)   VGA_FB[row + x] = is_tl_bevel(x, y, m) ? 8u  : 16u;
            else if (m == MAT_DRYWALL)  VGA_FB[row + x] = is_wall_border(x, y, m) ? 17u : 14u;
            else                        VGA_FB[row + x] = 1u;
        }
    }

    for (int k = 0; k < SLAM_BEAMS; k++) {
        draw_line(g_robot.x, g_robot.y, hx[k], hy[k], 4);
        uint8_t hcol = (hmat[k] == MAT_DRYWALL) ? 5u : ((hmat[k] == MAT_MIRROR) ? 13u : 12u);
        draw_marker(hx[k], hy[k], hcol, 4);
    }

    for (int i = 0; i < NUM_PARTICLES; i++) {
        uint8_t col = (g_parts[i].w > 400u) ? 7 : 6;
        int px = g_parts[i].x, py = g_parts[i].y;
        VGA_FB[fb_offset(px, py)] = col;
        if (px + 1 < FB_W) VGA_FB[fb_offset(px + 1, py)] = col;
    }

    draw_ring(est_x, est_y, 5, 9);
    draw_marker(est_x, est_y, 9, 7);
    draw_ring(g_robot.x, g_robot.y, 4, 11);
    draw_marker(g_robot.x, g_robot.y, 8, 11);

    // 4. Resample particles toward best pose
    for (int i = 0; i < NUM_PARTICLES; i++) {
        if (i == best_i) continue;
        int nx, ny;
        if (g_parts[i].w < (best_w >> 1) + 40u || (xrng() & 3u) == 0u) {
            nx = bx + (int)umod(xrng(), 17u) - 8;
            ny = by + (int)umod(xrng(), 17u) - 8;
        } else {
            nx = (int)g_parts[i].x + (int)umod(xrng(), 5u) - 2;
            ny = (int)g_parts[i].y + (int)umod(xrng(), 5u) - 2;
        }
        if (nx >= 6 && nx < FB_W - 6 && ny >= 6 && ny < FB_H - 6 && map_at_px(nx, ny) == MAT_AIR) {
            g_parts[i].x = (uint8_t)nx; g_parts[i].y = (uint8_t)ny;
        }
    }
}

// -----------------------------------------------------------------------------
// Mode 100: SHOWSTOPPER — Split-View 3D Mirror + Orbiting Light + 2D Ray-Fan + Oscilloscope!
//   Left  112x120: 3D raycaster with 1-bounce mirror reflections, RAY.ATTEN lighting, face shading & fog
//   Right  48x120: Live 40x30 ray-fan minimap (showing bent mirror bounces!) + rolling frame-time oscilloscope
// -----------------------------------------------------------------------------
static void render_3d_mirror(int hw, uint32_t last_frame_cyc) {
    set_ray_cfg(40, 160);

    int32_t  cam_x   = g_fp_x_q8 >> 8;
    int32_t  cam_y   = g_fp_y_q8 >> 8;
    uint32_t yaw_ang = (g_fp_yaw_q8 >> 8) & 255u;

    // Orbiting golden beacon light in central gallery (moves continuously!)
    int32_t lit_x = 108 + ((cos64(g_anim_t) * 18) >> 7);
    int32_t lit_y = 56  + ((sin64(g_anim_t) * 14) >> 7);
    if (map_at_px(lit_x, lit_y) != MAT_AIR) { lit_x = 108; lit_y = 56; }

    // Draw static divider line (never wipe whole right console -> zero flicker/tear!)
    for (int y = 0; y < FB_H; y++) {
        uint32_t row = fb_offset(0, y);
        VGA_FB[row + 112] = 81;
        VGA_FB[row + 113] = 84;
        for (int x = 114; x < 117; x++) VGA_FB[row + x] = 83;
        for (int x = 157; x < FB_W; x++) VGA_FB[row + x] = 83;
    }
    for (int y = 0; y < 8; y++)
        for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, y)] = 83;
    for (int y = 38; y < 42; y++)
        for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, y)] = 83;
    for (int y = 55; y < 58; y++)
        for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, y)] = 83;
    for (int y = 111; y < FB_H; y++)
        for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, y)] = 83;

    // Draw top box: 40x30 1:1 floorplan @ (x=117..156, y=8..37)
    for (int my = 0; my < GRID_H; my++) {
        uint32_t row = fb_offset(117, 8 + my);
        for (int mx = 0; mx < GRID_W; mx++) {
            VGA_FB[row + mx] = (uint8_t)(90 + g_map[tile_offset(mx, my)]);
        }
    }

    uint16_t rays = 0, bounces = 0;
    int px_m = 117 + (cam_x >> 2), py_m = 8 + (cam_y >> 2);

    // Cast 112 perspective-correct pinhole rays across Left 112x120 3D viewport!
    for (int x = 0; x < 112; x++) {
        uint32_t wang = (yaw_ang + (uint32_t)(int32_t)COL_ANG_OFF[x]) & 255u;
        int32_t  dx   = RAY_DX_I8[wang];
        int32_t  dy   = RAY_DY_I8[wang];

        uint32_t res      = ray_dist(hw, (uint32_t)cam_x, (uint32_t)cam_y, dx, dy);
        rays++;
        uint32_t dist_raw = res & 0x3FFFu;
        uint32_t mat      = (res >> 14) & 3u;
        uint32_t hit_axis = (res >> 16) & 1u; // 0=vertical X-face, 1=horizontal Y-face

        // Exact Q8 world hit reconstruction (zero division, zero texture swimming!)
        int32_t hit_x_q8 = g_fp_x_q8 + imul((int32_t)dist_raw, (int32_t)STEP_DX_Q8[wang]);
        int32_t hit_y_q8 = g_fp_y_q8 + imul((int32_t)dist_raw, (int32_t)STEP_DY_Q8[wang]);
        int32_t hx = hit_x_q8 >> 8;
        int32_t hy = hit_y_q8 >> 8;

        // 1 step back in air for RAY.ATTEN lighting & 1-bounce mirror launch
        int32_t bx_q8 = (dist_raw > 1u) ? (hit_x_q8 - STEP_DX_Q8[wang]) : g_fp_x_q8;
        int32_t by_q8 = (dist_raw > 1u) ? (hit_y_q8 - STEP_DY_Q8[wang]) : g_fp_y_q8;
        int32_t bx = bx_q8 >> 8;
        int32_t by = by_q8 >> 8;

        // World-space sub-tile texture U (16 texels per 4-pixel tile)
        int32_t u_q8  = hit_axis ? hit_x_q8 : hit_y_q8;
        int     tex_u = (u_q8 >> 6) & 15;
        int     m_tex_u = (u_q8 >> 8) & 15; // wide mirror U (1 glint per 4 tiles = smooth!)

        uint32_t draw_mat  = mat;
        uint32_t draw_axis = hit_axis;
        int      is_refl   = 0;
        int32_t  r_hx = hx, r_hy = hy;

        // Real 1-bounce mirror reflection when hitting MAT_MIRROR (11)!
        if (mat == MAT_MIRROR) {
            uint32_t r_wang = hit_axis ? ((256u - wang) & 255u) : ((128u - wang) & 255u);
            int32_t  rdx    = RAY_DX_I8[r_wang];
            int32_t  rdy    = RAY_DY_I8[r_wang];
            uint32_t rres   = ray_dist(hw, (uint32_t)bx, (uint32_t)by, rdx, rdy);
            rays++; bounces++;
            uint32_t rdist  = rres & 0x3FFFu;
            uint32_t rmat   = (rres >> 14) & 3u;
            uint32_t raxis  = (rres >> 16) & 1u;
            int32_t rhx_q8  = bx_q8 + imul((int32_t)rdist, (int32_t)STEP_DX_Q8[r_wang]);
            int32_t rhy_q8  = by_q8 + imul((int32_t)rdist, (int32_t)STEP_DY_Q8[r_wang]);
            r_hx = rhx_q8 >> 8;
            r_hy = rhy_q8 >> 8;
            draw_mat  = rmat;
            draw_axis = raxis;
            is_refl   = 1;
            u_q8  = raxis ? rhx_q8 : rhy_q8;
            tex_u = (u_q8 >> 6) & 15;

            if ((x & 7) == 0) {
                draw_line_clipped(117 + (bx >> 2), 8 + (by >> 2),
                                  117 + (r_hx >> 2), 8 + (r_hy >> 2),
                                  97, 117, 8, 156, 37);
            }
        }

        if ((x & 7) == 0) {
            draw_line_clipped(px_m, py_m, 117 + (hx >> 2), 8 + (hy >> 2),
                              96, 117, 8, 156, 37);
        }

        // Exact Chebyshev -> Euclidean -> Perpendicular distance in Q8!
        uint32_t euclid_q8 = (uint32_t)imul((int32_t)dist_raw, (int32_t)CHEB_TO_EUCLID[wang]);
        uint32_t perp_q8   = ((uint32_t)imul((int32_t)euclid_q8, (int32_t)COS_REL_Q8[x])) >> 8;
        if (perp_q8 < 256u) perp_q8 = 256u;

        int wh = (int)udiv(1440u << 8, perp_q8);
        if (wh < 1)   wh = 1;
        if (wh > 512) wh = 512;

        int y_top   = 60 - (wh >> 1);
        int y_bot   = y_top + wh - 1;
        int y_start = (y_top < 0) ? 0 : y_top;
        int y_end   = (y_bot >= FB_H) ? (FB_H - 1) : y_bot;

        // Wall-local vertical texture step (Q8) + clean offscreen top pre-advance
        int32_t v_step_q8 = (int32_t)udiv(16u << 8, (uint32_t)wh);
        int32_t v_q8      = (y_top < 0) ? imul(-y_top, v_step_q8) : 0;

        // Dynamic 3D lighting via RAY.ATTEN toward the orbiting beacon!
        uint32_t att = ray_atten(hw, (uint32_t)lit_x, (uint32_t)lit_y, (uint32_t)bx, (uint32_t)by);
        rays++;
        int shade = 4 + (int)(att >> 4);
        shade -= (int)(perp_q8 >> 12);
        if (draw_axis) shade = (shade * 2) / 3;
        if (shade < 1) shade = 1;
        if (shade > 15) shade = 15;

        uint8_t base_col = (uint8_t)(is_refl ? (64 + shade) :
                                    ((draw_mat == MAT_DRYWALL ? 32 : 48) + shade));

        // Sky / Wall / Floor spans (strictly wall-local tex_v!)
        for (int y = 0; y < y_start; y++) {
            uint8_t sky = (uint8_t)((60 - y) >> 2);
            VGA_FB[fb_offset(x, y)] = (sky > 15u) ? 15u : sky;
        }
        if (mat != MAT_AIR) {
            for (int y = y_start; y <= y_end; y++) {
                int tex_v = (v_q8 >> 8) & 15;
                v_q8 += v_step_q8;
                uint8_t pix;
                if (is_refl) {
                    if (tex_v == 0 || tex_v == 15) pix = 81;
                    else if (((m_tex_u + tex_v) & 15) == 0) pix = 81;
                    else if (draw_mat == MAT_DRYWALL) {
                        int u_off = ((tex_v >> 2) & 1) ? 4 : 0;
                        pix = ((tex_v & 3) == 0 || ((tex_u + u_off) & 7) == 0) ? 80 : base_col;
                    } else {
                        pix = (tex_v == 8 || tex_u == 0) ? 80 : base_col;
                    }
                } else if (draw_mat == MAT_DRYWALL) {
                    int u_off = ((tex_v >> 2) & 1) ? 4 : 0;
                    pix = ((tex_v & 3) == 0 || ((tex_u + u_off) & 7) == 0) ? 80 : base_col;
                } else {
                    pix = (tex_v == 0 || tex_v == 8 || tex_u == 0) ? 80 : base_col;
                }
                VGA_FB[fb_offset(x, y)] = pix;
            }
        } else {
            y_end = y_start - 1;
        }
        for (int y = y_end + 1; y < FB_H; y++) {
            uint8_t flr = (uint8_t)(16u + (uint32_t)((y - 60) >> 2));
            VGA_FB[fb_offset(x, y)] = (flr > 31u) ? 31u : flr;
        }
    }

    // Center crosshair on 3D viewport
    VGA_FB[fb_offset(56, 60)] = 81;
    VGA_FB[fb_offset(55, 60)] = 81; VGA_FB[fb_offset(57, 60)] = 81;
    VGA_FB[fb_offset(56, 59)] = 81; VGA_FB[fb_offset(56, 61)] = 81;

    // Draw orbiting golden beacon dot + player arrow on 2D ray-fan minimap
    int lx_m = 117 + (lit_x >> 2), ly_m = 8 + (lit_y >> 2);
    if (lx_m >= 117 && lx_m <= 156 && ly_m >= 8 && ly_m <= 37) {
        VGA_FB[fb_offset(lx_m, ly_m)] = 82;
        if (lx_m + 1 <= 156) VGA_FB[fb_offset(lx_m + 1, ly_m)] = 82;
    }
    VGA_FB[fb_offset(px_m, py_m)] = 94;

    // Mid console status chips (y=42..54): Mirror bounce activity bar!
    for (int y = 42; y <= 54; y++)
        for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, y)] = 83;
    for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, 42)] = 84;
    int bw = (bounces > 40) ? 40 : (int)bounces;
    for (int y = 46; y < 50; y++) {
        for (int x = 0; x < 40; x++) {
            VGA_FB[fb_offset(117 + x, y)] = (x < bw) ? 97u : 84u;
        }
    }
    for (int x = 117; x < 157; x++) VGA_FB[fb_offset(x, 54)] = 84;

    // Bottom box: Rolling 40-sample Frame-Time Oscilloscope (x=117..156, y=58..110, height=52)
    uint32_t bar_h = udiv(last_frame_cyc, 32000u); // 833K cyc (30Hz) ~ line 26!
    if (bar_h > 50u) bar_h = 50u;
    g_scope[g_scope_idx] = (uint8_t)bar_h;
    g_scope_idx = (uint8_t)((g_scope_idx + 1u) % 40u);

    for (int i = 0; i < 40; i++) {
        uint8_t h = g_scope[(g_scope_idx + i) % 40u];
        uint8_t col = (h <= 26) ? 85u : ((h <= 38) ? 86u : 87u);
        for (int y = 0; y < 52; y++) {
            int sy = 110 - y;
            if (y == 26)      VGA_FB[fb_offset(117 + i, sy)] = 88u; // cyan 30Hz target line!
            else if (y < h)   VGA_FB[fb_offset(117 + i, sy)] = col;
            else              VGA_FB[fb_offset(117 + i, sy)] = 83u; // clear pixel in-place (zero tear!)
        }
    }

    g_last_rays = rays;
    g_last_bounces = bounces;
}

// -----------------------------------------------------------------------------
// Main Loop
// -----------------------------------------------------------------------------
int main(void) {
    init_map_and_tables();
    scatter_particles();

    uint32_t last_mode = 99u, prev_btn = 0u, frame_num = 0u, heartbeat = 0u;
    uint32_t last_frame_cyc = 420000u;

    for (;;) {
        uint32_t sw = IO_SW, btn = IO_BTN;
        uint32_t edge = btn & ~prev_btn;
        prev_btn = btn;

        int hw = (int)(sw & 1u);
        uint32_t mode = (sw >> 1) & 7u;
        if (mode > 4u) mode = 4u;

        if (mode != last_mode) {
            last_mode = mode;
            g_active_src = 0;
            g_sw_sweep_y = 0;
            IO_FB_CTRL = (mode == 3u || mode == 4u) ? 1u : 0u; // Tear-free double-buffer in SLAM & 3D!
            if      (mode == 0) set_palette_rgb332();
            else if (mode == 1) set_palette_heatmap();
            else if (mode == 2) set_palette_cctv();
            else if (mode == 3) { set_palette_lidar(); for (int i = 0; i < GRID_SZ; i++) g_slam_vis[i] = 0; }
            else                set_palette_3d();
        }

        int do_scatter = 0, manual = (btn & (BTN_U | BTN_D | BTN_L | BTN_R)) != 0;
        if (mode == 0) {
            if (edge & BTN_C) { g_active_src++; if (g_active_src >= 3) g_active_src = 0; }
            if (btn & BTN_U) try_move(&g_lights[g_active_src],  0, -4);
            if (btn & BTN_D) try_move(&g_lights[g_active_src],  0,  4);
            if (btn & BTN_L) try_move(&g_lights[g_active_src], -4,  0);
            if (btn & BTN_R) try_move(&g_lights[g_active_src],  4,  0);
        } else if (mode == 1) {
            if (edge & BTN_C) g_active_src ^= 1;
            if (btn & BTN_U) try_move(&g_routers[g_active_src],  0, -4);
            if (btn & BTN_D) try_move(&g_routers[g_active_src],  0,  4);
            if (btn & BTN_L) try_move(&g_routers[g_active_src], -4,  0);
            if (btn & BTN_R) try_move(&g_routers[g_active_src],  4,  0);
        } else if (mode == 2) {
            if (edge & BTN_C) g_active_src ^= 1;
            if (btn & BTN_U) try_move(&g_cams[g_active_src],  0, -4);
            if (btn & BTN_D) try_move(&g_cams[g_active_src],  0,  4);
            if (btn & BTN_L) try_move(&g_cams[g_active_src], -4,  0);
            if (btn & BTN_R) try_move(&g_cams[g_active_src],  4,  0);
        } else if (mode == 3) {
            if (edge & BTN_C) do_scatter = 1;
            if (btn & BTN_U) try_move(&g_robot,  0, -3);
            if (btn & BTN_D) try_move(&g_robot,  0,  3);
            if (btn & BTN_L) try_move(&g_robot, -3,  0);
            if (btn & BTN_R) try_move(&g_robot,  3,  0);
        } else {
            // Smooth Q8 fixed-point turning & walking!
            if (btn & BTN_L) g_fp_yaw_q8 = (g_fp_yaw_q8 - 768u) & 65535u; // ~4.2 deg/frame
            if (btn & BTN_R) g_fp_yaw_q8 = (g_fp_yaw_q8 + 768u) & 65535u;
            uint32_t yang = (g_fp_yaw_q8 >> 8) & 255u;
            int32_t step_x = imul((int32_t)cos256(yang), 3); // ~1.5 px/frame smooth Q8 motion
            int32_t step_y = imul((int32_t)sin256(yang), 3);
            if (btn & BTN_U) {
                int32_t nx_q8 = g_fp_x_q8 + step_x, ny_q8 = g_fp_y_q8 + step_y;
                if (map_at_px(nx_q8 >> 8, g_fp_y_q8 >> 8) == MAT_AIR) g_fp_x_q8 = nx_q8;
                if (map_at_px(g_fp_x_q8 >> 8, ny_q8 >> 8) == MAT_AIR) g_fp_y_q8 = ny_q8;
            }
            if (btn & BTN_D) {
                int32_t nx_q8 = g_fp_x_q8 - step_x, ny_q8 = g_fp_y_q8 - step_y;
                if (map_at_px(nx_q8 >> 8, g_fp_y_q8 >> 8) == MAT_AIR) g_fp_x_q8 = nx_q8;
                if (map_at_px(g_fp_x_q8 >> 8, ny_q8 >> 8) == MAT_AIR) g_fp_y_q8 = ny_q8;
            }
        }

        if (mode == 3u || mode == 4u) { while (IO_FB_CTRL & 2u) {} } // Ensure back bank is free!
        uint32_t c0 = IO_CYCLES;
        if      (mode == 0) render_lighting(hw);
        else if (mode == 1) render_wifi(hw);
        else if (mode == 2) render_cctv(hw);
        else if (mode == 3) render_slam(hw, do_scatter, manual);
        else                render_3d_mirror(hw, last_frame_cyc);
        last_frame_cyc = IO_CYCLES - c0;
        if (mode == 3u || mode == 4u) IO_FB_CTRL = 3u; // Queue tear-free vsync-latched buffer swap!

        uint32_t fps = (last_frame_cyc > 0) ? udiv(25000000u, last_frame_cyc) : 0u;
        if (fps > 99u) fps = 99u;
        uint32_t fps_t = udiv(fps, 10u);
        IO_SEG7 = (((fps_t << 4) | (fps - (uint32_t)imul((int32_t)fps_t, 10))) << 8) | (frame_num & 0xFFu);

        heartbeat ^= 1u;
        IO_LED = (heartbeat << 15) | ((uint32_t)hw << 8) | (mode << 1) | (uint32_t)(g_active_src & 3);

        if (mode == 4) {
            hud_puts_pad(0, 1, "MODE:3D+MIRROR |", 17);
            hud_puts_pad(0, 18, hw ? "HW:ON |" : "HW:OFF|", 8);
            hud_puts(0, 26, "RAYS:"); hud_put_u32(0, 31, g_last_rays, 3);
            hud_puts(0, 35, "| BNCS:"); hud_put_u32(0, 42, g_last_bounces, 2);
            hud_puts(0, 45, "| FPS:"); hud_put_u32(0, 51, fps, 2);
            hud_puts(0, 54, "| CYC:"); hud_put_u32(0, 60, udiv(last_frame_cyc, 1000u), 4);
            hud_puts_pad(0, 64, "K", 14);
            hud_puts_pad(3, 1, "ARROWS:WALK+TURN  MIRROR=1-BOUNCE  BEACON:AUTO  RIGHT:RAYFAN+SCOPE", 77);
        } else if (mode == 0 && !hw) {
            hud_puts_pad(0, 1, "LUXCORE-RV32  HW vs SW RACE  LEFT:FPGA RAY | RIGHT:CPU SW SWEEP", 77);
            hud_puts(3, 1, "HW:"); hud_put_u32(3, 4, udiv(g_hw_half_cyc, 1000u), 4); hud_puts(3, 8, "K  SW6R:");
            hud_put_u32(3, 16, udiv(g_sw_row_cyc, 1000u), 4); hud_puts_pad(3, 20, "K  (20X SW SLOWER)  FLIP SW0=FULL HW", 57);
        } else {
            hud_puts_pad(0, 1, "LUXCORE-RV32", 14);
            if      (mode == 0) hud_puts_pad(0, 15, "2D RGB LIGHTING DEMO", 24);
            else if (mode == 1) hud_puts_pad(0, 15, "WI-FI SIGNAL HEATMAP", 24);
            else if (mode == 2) hud_puts_pad(0, 15, "CCTV VIEWSHED DEMO  ", 24);
            else                hud_puts_pad(0, 15, "FOG-OF-WAR SLAM+AMCL", 24);
            hud_puts_pad(0, 39, hw ? "[HW RAY ACCEL]" : "[SW CPU ONLY ]", 39);

            hud_puts(3, 1, "FPS:"); hud_put_u32(3, 5, fps, 2);
            hud_puts(3, 7, "  ");
            if      (mode == 0) hud_puts_pad(3, 9, "AUTO-ORBIT LIGHT  R/G/B=MIX  SW0=HW/SW RACE", 68);
            else if (mode == 1) hud_puts_pad(3, 9, "GREEN=STRONG  YEL=MED  RED=WEAK  BLK=DEAD  ", 68);
            else if (mode == 2) hud_puts_pad(3, 9, "CYAN=CAM A  AMBER=CAM B  GREEN=BOTH DARK=NO", 68);
            else                hud_puts_pad(3, 9, "AUTOPATROL SLAM  24-BEAM  SPACE=KIDNAP AMCL", 68);
        }

        g_anim_t = (g_anim_t + 1u) & 63u;
        frame_num++;
    }
    return 0;
}
