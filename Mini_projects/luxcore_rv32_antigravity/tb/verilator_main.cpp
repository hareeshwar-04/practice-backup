// Verilator C++ harness for LuxCore-RV32 Showstopper Edition
#include "vga_monitor.hpp"
#include "Vluxcore_top.h"
#include "verilated.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

static inline void step_sys_cycle(Vluxcore_top* top, VirtualBasys3VGA& mon) {
    for (int k = 0; k < 4; ++k) {
        top->clk = 0; top->eval();
        top->clk = 1; top->eval();
    }
    mon.set_board_outputs(top->led, top->an, top->seg, top->dp != 0);
    mon.tick_pixel(top->Hsync != 0, top->Vsync != 0,
                   top->vgaRed, top->vgaGreen, top->vgaBlue);
}

static void capture_after_flips(Vluxcore_top* top, VirtualBasys3VGA& mon,
                                uint16_t sw, int flips_needed, uint64_t max_cyc,
                                const std::string& path, const char* label) {
    top->sw = sw;
    uint64_t start_led = top->led, last_flip = 0, frame_cyc = 0;
    int flips = 0;
    for (uint64_t c = 0; c < max_cyc; ++c) {
        step_sys_cycle(top, mon);
        if ((top->led ^ start_led) & 0x8000u) {
            flips++;
            if (flips >= 2) frame_cyc = c - last_flip;
            last_flip = c;
            start_led = top->led;
            if (flips >= flips_needed) {
                uint64_t f0 = mon.frame_count();
                while (mon.frame_count() < f0 + 2) step_sys_cycle(top, mon);
                break;
            }
        }
    }
    mon.save_ppm(path.c_str());
    double fps = frame_cyc ? (25e6 / double(frame_cyc)) : 0.0;
    std::printf("[CAPTURE] %-22s | frame_cyc=%8llu | est_fps@25MHz=%4.1f | flips=%d\n",
                label, (unsigned long long)frame_cyc, fps, flips);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    bool capture_mode = false;
    bool sweep360 = false;
    std::string out_dir = ".";
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--capture-modes") == 0 && i + 1 < argc) {
            capture_mode = true;
            out_dir = argv[++i];
            setenv("BASYS3_VGA_HEADLESS", "1", 1);
        } else if (std::strcmp(argv[i], "--sweep360") == 0 && i + 1 < argc) {
            sweep360 = true;
            out_dir = argv[++i];
            setenv("BASYS3_VGA_HEADLESS", "1", 1);
        }
    }

    VirtualBasys3VGA mon(640, 480, 2, "LuxCore-RV32 | Basys 3 Virtual VGA");
    if (!mon.init()) return 1;

    auto* top = new Vluxcore_top;
    top->clk = 0; top->sw = 0x0009; // Default: Mode 100 (3D+Mirror!), HW ON
    top->btnU = 0; top->btnD = 0; top->btnL = 0; top->btnR = 0; top->btnC = 0;
    top->RsRx = 1;

    if (sweep360) {
        // Hold BTNR continuously to rotate full 360 degrees across all 45° diagonals!
        // Firmware turns by 768/65536 = 4.21875° per frame -> ~86 frames for full 360°!
        for (int i = 0; i < 40; ++i) step_sys_cycle(top, mon);
        top->sw = 0x0009;
        top->btnR = 1;
        uint64_t start_led = top->led, last_flip = 0;
        int flips = 0;
        for (uint64_t c = 0; c < 80000000ULL && flips <= 86; ++c) {
            step_sys_cycle(top, mon);
            if ((top->led ^ start_led) & 0x8000u) {
                uint64_t fcyc = (flips > 0) ? (c - last_flip) : 0;
                last_flip = c;
                start_led = top->led;
                // Wait for vsync-latched double-buffer swap before saving crisp tear-free frame
                if (flips >= 1 && ((flips - 1) % 4 == 0)) {
                    uint64_t f0 = mon.frame_count();
                    while (mon.frame_count() < f0 + 2) step_sys_cycle(top, mon);
                    start_led = top->led;
                    last_flip = c;
                    char fn[256];
                    int deg = int(std::min(360.0, (flips - 1) * 4.21875 + 0.5));
                    std::snprintf(fn, sizeof(fn), "%s/turn_%03ddeg.ppm", out_dir.c_str(), deg);
                    mon.save_ppm(fn);
                    std::printf("[SWEEP360] frame=%2d | ~%3d deg | frame_cyc=%llu (%.1f FPS)\n",
                                flips - 1, deg, (unsigned long long)fcyc, fcyc ? 25e6/fcyc : 0.0);
                }
                flips++;
            }
        }
        delete top;
        return 0;
    }

    if (capture_mode) {
        for (int i = 0; i < 40; ++i) step_sys_cycle(top, mon);

        // #1 SHOWSTOPPER: Mode 100 Split-View 3D Mirror + Orbiting Light + Ray-Fan + Oscilloscope
        capture_after_flips(top, mon, 0x0009, 12, 20000000ULL, out_dir + "/mode4_3d_mirror.ppm", "mode4_3d_mirror");
        mon.save_ppm((out_dir + "/mode4_3d.ppm").c_str());

        // Mode 011: Autonomous Fog-of-War SLAM + Particle Swarm (early fog vs explored!)
        capture_after_flips(top, mon, 0x0007, 2,  8000000ULL,  out_dir + "/mode3_slam_start.ppm", "mode3_slam_start");
        capture_after_flips(top, mon, 0x0007, 16, 20000000ULL, out_dir + "/mode3_slam.ppm", "mode3_slam");

        // Mode 000: Full HW RGB Lighting
        capture_after_flips(top, mon, 0x0001, 2, 14000000ULL, out_dir + "/mode0_lighting.ppm", "mode0_lighting");
        // Mode 000 (SW0=0): LIVE SPLIT-SCREEN HW vs SW RACE (sweep halfway down!)
        capture_after_flips(top, mon, 0x0000, 10, 45000000ULL, out_dir + "/mode0_hw_sw_race.ppm", "mode0_hw_sw_race");

        // Mode 001 & 010
        capture_after_flips(top, mon, 0x0003, 2, 12000000ULL, out_dir + "/mode1_wifi.ppm", "mode1_wifi");
        capture_after_flips(top, mon, 0x0005, 2, 12000000ULL, out_dir + "/mode2_cctv.ppm", "mode2_cctv");

        delete top;
        return 0;
    }

    // Live interactive mode: starts in Showstopper Mode 100 (3D+Mirror!), HW ON!
    std::printf("LuxCore-RV32 Live Virtual Basys 3 VGA:\n");
    std::printf("  Starts in Mode 100 (Split-View 3D Mirror + Ray-Fan + Oscilloscope)!\n");
    std::printf("  Key '0': Toggle SW0 (HW Ray Engine ON/OFF — watch scope spike & HW/SW race!)\n");
    std::printf("  Keys '1','2','3': Select Mode 000..100 | Arrows: Walk/Turn | Space: BTNC | S: Save | Esc: Quit\n");

    while (!Verilated::gotFinish() && !mon.is_quit()) {
        Basys3Inputs in = mon.poll_inputs();
        if (in.quit) break;
        if (in.paused) { mon.present(); continue; }
        top->sw = uint16_t(in.sw ^ 0x0009u); // default SW[3:0]=1001 (Mode 100, HW ON)
        top->btnC = (in.btn >> 0) & 1;
        top->btnU = (in.btn >> 1) & 1;
        top->btnL = (in.btn >> 2) & 1;
        top->btnR = (in.btn >> 3) & 1;
        top->btnD = (in.btn >> 4) & 1;
        for (int i = 0; i < 4000; ++i) step_sys_cycle(top, mon);
    }

    delete top;
    return 0;
}
