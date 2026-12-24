# ACG720 GW5AT-138k LA32 Linux SoC — OpenLA132 + DDR3 + UART + HDMI Terminal



## Overview / 概述

| English | 中文 |
|---------|------|
| A minimal 32-bit LoongArch (LA32) Linux system on the **CoreCourse ACG720** (Gowin **GW5AT-LV138PG484AC1/I0**, GW5AT-138B) FPGA board. | 在 **CoreCourse ACG720**（高云 **GW5AT-LV138PG484AC1/I0**，GW5AT-138B）FPGA 开发板上实现的最小 32 位 LoongArch（LA32）Linux 系统。 |
| **CPU**: OpenLA132 (`loongarch,la132`) with MMU and 16KB I/D caches, 24 MHz core clock. | **CPU**：OpenLA132（`loongarch,la132`），带 MMU 和 16KB I/D Cache，核心时钟 24 MHz。 |
| **Memory**: On-board DDR3 via Gowin DDR3 IP (200 MHz `memory_clk`) + AXI CDC bridge; ~128 MB available to Linux. | **内存**：板载 DDR3，通过高云 DDR3 IP（200 MHz `memory_clk`）+ AXI CDC 桥接，内核可用约 128 MB。 |
| **Serial**: 16550A-compatible UART at `0x1fe00000`, 115200 8N1 console. | **串口**：16550A 兼容 UART（`0x1fe00000`），115200 8N1 控制台。 |
| **microSD**: On-board microSD socket driven in SPI mode (`sd_spi_master.v`, 0x1fe01000); supports SDHC/SDXC cards (tested with 32GB); raw sector access (no filesystem needed). | **microSD**：板载 microSD 卡槽，以 SPI 模式驱动（`sd_spi_master.v`，0x1fe01000）；支持 SDHC/SDXC（已用 32GB 卡验证）；直接读写原始扇区（无需文件系统）。 |
| **BootROM**: 8KB on-chip BootROM; initialises the SD card, loads and checksum-verifies the kernel image from SD (LBA 2048 header + data) into DDR3 and jumps to the entry; UART flash mode writes a new kernel image to SD at 1.5 Mbps, then boots it from SD. | **BootROM**：片内 8KB BootROM，初始化 SD 卡，从 SD 卡（LBA 2048 头部 + 数据块）加载内核镜像到 DDR3、校验后跳转；UART 烧录模式以 1.5 Mbps 接收新内核镜像写入 SD 卡，再从 SD 卡启动。 |
| **Linux**: Trimmed Linux 7.2.3 (LA32) with embedded lazybox initramfs; boots straight into an interactive shell. | **Linux**：裁剪过的 Linux 7.2.3（LA32），内嵌 lazybox initramfs，启动后直接进入交互 Shell。 |
| **HDMI**: 640×480@60 DVI/TMDS text terminal snooping UART TX bytes onto an 80×25 screen; both HDMI ports (HDMI1/HDMI2) show the same picture; 5V/HPD and TMDS use a monitor wake-up power-on sequence. | **HDMI**：640×480@60 DVI/TMDS 文本终端，监听 UART 发送字节并实时显示到 80×25 字符屏幕；两路 HDMI 接口（HDMI1 / HDMI2）同时输出同一画面；上电时按显示器唤醒时序控制 5V/HPD 与 TMDS。 |
| **Out of the box**: BootROM boots the kernel from the microSD card automatically; to flash/update the kernel, send `'F'` during the boot window (done automatically by `uart_boot.py`), which writes the image to SD over UART and boots it from SD. Once booted, the serial shell and HDMI screen stay in sync. | **上电即用**：BootROM 默认从 microSD 卡自动启动内核；需要烧录/更新内核时，在启动窗口发送 `'F'`（`uart_boot.py` 会自动发送），通过串口把镜像写入 SD 卡并从 SD 卡启动。启动完成后串口 Shell 与 HDMI 屏幕内容同步。 |

## Repository Layout / 仓库结构

```
acg720-linux/
├── fpga/
│   ├── build.tcl / pnr.tcl       # Gowin EDA synthesis / place-and-route scripts | 高云 EDA 综合/布局布线脚本
│   ├── src/                      # SoC RTL (soc_top, PLL, UART, SD SPI, HDMI terminal, ...) | SoC RTL
│   │   └── openla132/            # OpenLA132 core sources (copied from OpenLACores) | OpenLA132 核源码
│   ├── ip/
│   │   ├── gen_ddr3_ip.tcl       # Gowin DDR3 IP generation script (IP not committed) | IP 生成脚本（IP 本体不提交）
│   │   └── README.md             # DDR3 IP generation instructions | DDR3 IP 生成说明
│   ├── fw/                       # BootROM source, linker script, font ROM | BootROM 源码、链接脚本、字体 ROM
│   └── tools/
│       ├── build_bootrom.sh      # Build BootROM -> bootrom.hex | 编译 BootROM
│       ├── build_fpga.sh         # Run gw_sh to generate project.fs | 调用 gw_sh 生成 bitstream
│       ├── flash.sh              # Flash the bitstream with programmer_cli | 烧录比特流
│       └── uart_boot.py          # Flash kernel.bin to SD over UART, then attach console | 串口烧录内核到 SD 卡并进入控制台
├── linux/
│   ├── config                    # Trimmed kernel .config | 裁剪后的内核配置
│   ├── labcore.dts               # Board DTS (LA132, 24MHz clock, UART, 128MB RAM) | 板级设备树
│   ├── dts-Makefile              # dts Makefile adding labcore.dtb | 添加 labcore.dtb 的 Makefile
│   ├── rootfs/                   # lazybox initramfs /etc (inittab, profile) | initramfs 配置
│   ├── build_rootfs.sh           # Generate rootfs.cpio.gz | 生成 initramfs
│   └── build_kernel.sh           # Build vmlinux and convert to raw kernel.bin | 生成原始 kernel.bin
├── NOTICE                        # Component provenance / license breakdown | 组件来源与许可见 NOTICE
└── LICENSE                       # Mulan PSL v2 | 木兰宽松许可证第 2 版
```

> Vendor-generated/encrypted IP, Gowin EDA outputs, bitstreams and prebuilt
> binaries are **not committed** (see `.gitignore`). Generate them locally
> using the scripts and instructions in this repository.
> 厂商生成/加密 IP、高云 EDA 产物、比特流和预编译二进制**不提交**到仓库
> （见 `.gitignore`），请使用仓库内脚本和说明在本地生成。

## Quick Start / 快速开始

| English | 中文 |
|---------|------|
| Requirements: ACG720 board with microSD card, USB cable (UART + FPGA download), Gowin EDA (`programmer_cli` / `gw_sh`), Python 3 (stdlib only), and locally built artifacts. Prebuilt binaries are not committed: follow [Building from Source](#building-from-source--从源码构建) first. | 需要：ACG720 板子并插入 microSD 卡、USB 数据线（UART + FPGA 下载口）、高云 EDA（提供 `programmer_cli` / `gw_sh`）、Python 3（仅用标准库），以及本地构建的产物。仓库不提交预编译二进制，请先按[从源码构建](#building-from-source--从源码构建)生成产物。 |

```bash
# 1. Flash the FPGA bitstream (SRAM download, volatile) | 烧录 FPGA 比特流（SRAM 下载，断电丢失）
#    (built to fpga/impl/pnr/project.fs | 由源码构建到 fpga/impl/pnr/project.fs)
./fpga/tools/flash.sh

# 2. Flash kernel.bin to the microSD card over UART, then boot from SD
#    通过串口把内核烧录到 microSD 卡，然后从 SD 卡启动（默认 /dev/ttyUSB1）
#    BootROM prints "SD OK"; uart_boot.py sends 'F' during the boot window,
#    waits for "FAST" at 115200, uploads at 1.5 Mbps, BootROM writes SD and boots.
#    BootROM 打印 "SD OK"；脚本在启动窗口发送 'F'，等待 115200 下的 "FAST"，
#    以 1.5Mbps 上传，BootROM 写入 SD 卡校验后再从 SD 启动。
python3 fpga/tools/uart_boot.py --dev /dev/ttyUSB1 --image fpga/fw/kernel.bin

# 3. Later boots: just reset/re-download the bitstream; BootROM boots from SD
#    之后每次启动：重新烧录比特流/复位即可，BootROM 自动从 SD 卡启动内核
#    (no UART upload needed | 无需再次串口上传)

# 4. Non-interactive capture / auto-run a console command | 不交互，仅看日志/自动执行命令
python3 fpga/tools/uart_boot.py --dev /dev/ttyUSB1 --image fpga/fw/kernel.bin \
    --no-attach --capture-seconds 90 --console-cmd $'uname -a\r'
```

| English | 中文 |
|---------|------|
| To re-flash an already-booted board, re-download the bitstream (`./fpga/tools/flash.sh`) to reset the FPGA and run `uart_boot.py` immediately: BootROM prints `SD OK (SDHC/SDXC)`, `SD IMAGE FOUND`, `F=FLASH, WAIT=SD BOOT`, waits a short boot window (~1 s) for `'F'`, then attaches the console. If no valid image is on the card, it waits for `'F'` indefinitely and prints `SEND 'F' TO FLASH`. | 若板子已启动 Linux 需要重新烧录，请重新下载比特流（`./fpga/tools/flash.sh`）复位 FPGA，并立即运行 `uart_boot.py`：BootROM 会打印 `SD OK (SDHC/SDXC)`、`SD IMAGE FOUND`、`F=FLASH, WAIT=SD BOOT`，在短暂的启动窗口等待 `'F'` 后进入控制台。如果卡上没有有效镜像，则会一直等待 `'F'` 并打印 `SEND 'F' TO FLASH`。 |

| English | 中文 |
|---------|------|
| After boot, the serial port prints the Linux log and a `$` prompt; HDMI (HDMI0 / HDMI1) mirrors the same content. For a plain serial terminal: | 启动后串口打印 Linux 启动日志并出现 `$` 提示符；HDMI 屏幕（HDMI0 / HDMI1 均可）同步显示相同内容。纯串口终端可用： |

```bash
socat -,raw,echo=0 /dev/ttyUSB1,b115200,raw,echo=0
```

## Building from Source / 从源码构建

### 1. FPGA Bitstream / FPGA 比特流

| English | 中文 |
|---------|------|
| Requires Gowin EDA (`gw_sh` in PATH). The DDR3 IP is **not committed** (vendor-encrypted); generate it locally first with `ip/gen_ddr3_ip.tcl` (requires Gowin EDA license/EULA). If `bootrom.c` changed, rebuild `fw/bootrom.hex`; a generated `bootrom.hex` is included. | 依赖高云 EDA（`gw_sh` 在 PATH 中）。DDR3 IP 包含厂商加密代码，**不提交**；请先用 `ip/gen_ddr3_ip.tcl` 在本地生成（需高云 EDA 许可/EULA）。如修改了 `bootrom.c`，先重新生成 `fw/bootrom.hex`；仓库已附带生成的 `bootrom.hex`。 |

```bash
cd fpga
# 0. Generate Gowin DDR3 IP locally (not committed; see ip/README.md) | 本地生成 DDR3 IP（不提交）
gw_sh ip/gen_ddr3_ip.tcl
cp ip/DDR3_IP/DDR3_IP.v ip/DDR3_IP.v
# 1. Build BootROM if needed, then synthesize / P&R | 按需编译 BootROM，然后综合/布局布线
./tools/build_bootrom.sh    # needs loongarch32 toolchain (CROSS_COMPILE) | 需要 loongarch32 工具链
./tools/build_fpga.sh       # equivalent to: gw_sh build.tcl
# output: impl/pnr/project.fs | 产物：impl/pnr/project.fs
./tools/flash.sh
```

| PLL | Input / 输入 | VCO | Output / 输出 |
|-----|------|-----|------|
| HDMI | 50 MHz | 1000 MHz | CLKOUT0=25 MHz (pixel / 像素), CLKOUT1=125 MHz (5x serial / 串行) |
| DDR3 | 50 MHz | 800 MHz | CLKOUT0=200 MHz `memory_clk` |
| CPU | 50 MHz | 1200 MHz | CLKOUT0=24 MHz `core_clk` |

| English | 中文 |
|---------|------|
| Note: `CLK0_OUT_SEL/CLK1_OUT_SEL` must be `1'b0`, and `ENCLK0/ENCLK1` must be tied to VCC. | 注意：`CLK0_OUT_SEL/CLK1_OUT_SEL` 必须为 `1'b0`，且 `ENCLK0/ENCLK1` 接 VCC。 |

### 2. Kernel and initramfs / 内核与 initramfs

| English | 中文 |
|---------|------|
| Requirements: Linux 7.2.3 source tree with LA32/OpenLA132 support (default `../linux-7.2.3`, override with `KERNEL_DIR`); a `loongarch32s-unknown-linux-gnusf-` toolchain (`CROSS_COMPILE`); a static lazybox binary built with `PROFILE=full STATIC=1` supplied via `LAZYBOX` (upstream: [WHC2006/lazybox](https://github.com/WHC2006/lazybox), MIT, see `linux/lazybox-LICENSE`). Lazybox binaries are not committed; build from upstream: | 依赖：Linux 7.2.3 源码树（支持 LA32/OpenLA132，默认放在仓库同级 `../linux-7.2.3`，可用 `KERNEL_DIR` 覆盖）；`loongarch32s-unknown-linux-gnusf-` 工具链（可用 `CROSS_COMPILE` 指定）；以 `PROFILE=full STATIC=1` 构建并通过 `LAZYBOX` 指定的静态 lazybox 二进制（上游：[WHC2006/lazybox](https://github.com/WHC2006/lazybox)，MIT 许可，见 `linux/lazybox-LICENSE`）。仓库不收录 lazybox 二进制，请从上游构建： |

```bash
# Build lazybox upstream first (MIT) | 先从上游构建 lazybox
git clone https://github.com/WHC2006/lazybox
cd lazybox
make PROFILE=full STATIC=1 CC=/path/to/loongarch32s-unknown-linux-gnusf-gcc lazybox

# Then build the kernel + initramfs | 再构建内核与 initramfs
cd /path/to/openla132-gowin-linux/linux
LAZYBOX=/path/to/lazybox/lazybox ./build_kernel.sh
# output: fpga/fw/kernel.bin (raw binary, load 0x00200000, entry 0x0044e000)
# 产物：fpga/fw/kernel.bin（原始二进制，加载地址 0x00200000，入口 0x0044e000）
```

| English | 中文 |
|---------|------|
| The script builds lazybox initramfs, installs `.config`, `labcore.dts`, `dts-Makefile`, runs `make ARCH=loongarch ... vmlinux`, then `objcopy -O binary`. To rebuild only the initramfs: | 脚本会：生成 lazybox initramfs -> 覆盖 `.config`、`labcore.dts`、`dts-Makefile` -> 执行 `make ARCH=loongarch ... vmlinux` -> `objcopy -O binary`。单独重建 initramfs： |

```bash
cd linux
LAZYBOX=/path/to/lazybox/lazybox KERNEL_DIR=../../linux-7.2.3 ./build_rootfs.sh
```

## Architecture / 架构说明

### Address Map and Boot Flow / 地址空间与启动流程

| Address / 地址 | Purpose / 用途 |
|------|------|
| `0x00100000` | bootargs string (written by BootROM, read by kernel) / bootargs 字符串（BootROM 写入，内核读取） |
| `0x00200000` | `kernel.bin` load address / 内核加载地址 |
| `0x0044e000` | Kernel entry (`vmlinux` ELF entry offset `0x24e000`) / 内核入口 |
| `0x1c000000` | BootROM (8KB, `bootrom.v` initializes 2048 words from `fw/bootrom.hex`) / BootROM |
| `0x1fe00000` | 16550A UART (`reg-shift=2`, IRQ 2) |
| `0x1fe01000` | microSD SPI master (`sd_spi_master.v`: CTRL, DIV, TXDATA, RXDATA, STATUS) |

| English | 中文 |
|---------|------|
| BootROM UART protocol (`fw/bootrom.c` + `tools/uart_boot.py`): | BootROM 串口协议（`fw/bootrom.c` + `tools/uart_boot.py`）： |

| Steps / 步骤 | English | 中文 |
|------|---------|------|
| 1 | Power-on at 115200 baud, print `LA32-ACG720 BOOTROM`, initialise microSD in SPI mode (400kHz init -> 6MHz working clock): print `SD OK (SDHC/SDXC)` or `SD FAIL`. | 上电默认 115200 baud，打印 `LA32-ACG720 BOOTROM`，以 SPI 模式初始化 microSD（400kHz 初始化 -> 6MHz 工作时钟）：打印 `SD OK (SDHC/SDXC)` 或 `SD FAIL`。 |
| 2 | If a valid image header exists (LBA 2048, magic `LA32IMG\0`), print `SD IMAGE FOUND` / `F=FLASH, WAIT=SD BOOT` and wait ~2s for host `F`; otherwise print `SD NO IMAGE` and wait indefinitely for `SEND 'F' TO FLASH`. | 如果存在有效镜像头（LBA 2048，magic `LA32IMG\0`），打印 `SD IMAGE FOUND` / `F=FLASH, WAIT=SD BOOT` 并等待约 1 秒接收主机 `F`；否则打印 `SD NO IMAGE` 并一直等待 `SEND 'F' TO FLASH`。 |
| 3 | Flash mode: `F` -> BootROM prints `FAST` at 115200, switches to 1.5 Mbps; host sends `<u32 length> <data> <u32 byte-sum>`. BootROM checks the sum, writes header (LBA 2048) + payload blocks (LBA 2049..) to SD, prints `OK`, restores 115200. | 烧录模式：收到 `F` 后 BootROM 在 115200 下打印 `FAST`，切到 1.5 Mbps；主机发送 `<u32 长度> <数据> <u32 字节和>`。BootROM 校验字节和，把镜像头（LBA 2048）+ 数据块（LBA 2049 起）写入 SD 卡，打印 `OK`，恢复 115200。 |
| 4 | Boot: BootROM reads the header + image from SD into DDR3 `0x00200000`, verifies the byte sum, sets `a0=0, a1=bootargs` and jumps to `0x0044e000`. (After flashing it reloads the image from SD to verify it.) | 启动：BootROM 从 SD 卡读取镜像头+数据到 DDR3 `0x00200000`，校验字节和，设置 `a0=0, a1=bootargs 指针` 后跳转到 `0x0044e000`。（烧录完成后同样从 SD 卡重新加载并校验，确认 SD 启动链路可用。） |

| SD layout / SD 卡布局 | Offset / 偏移 | Content / 内容 |
|------|------|------|
| Header block LBA 2048 (1 MiB) | +0 | magic `"LA32IMG\0"` (8 bytes) |
| | +8 | `u32` payload size in bytes / 镜像字节数 |
| | +12 | `u32` byte-sum checksum / 字节和校验 |
| | +16 | `u32` load address `0x00200000` / 加载地址 |
| | +20 | `u32` entry address `0x0044e000` / 入口地址 |
| Data LBA 2049.. | — | raw kernel image, 512-byte blocks, last block zero-padded / 原始内核镜像，512 字节块，最后一块补零 |

### CPU and Bus / CPU 与总线

| English | 中文 |
|---------|------|
| `soc_top.v` instantiates the OpenLA132 core (`openla132_all.v` includes all RTL under `src/openla132/` in order, overriding with `src/csr_cpucfg.v` to declare `cpucfg4` at 24 MHz), running at 24 MHz; AXI transactions go through `soc_interconnect.v` to UART / BootROM / DDR3. | `soc_top.v` 例化 OpenLA132 核（`openla132_all.v` 按顺序 include `src/openla132/` 下全部 RTL，并覆盖使用 `src/csr_cpucfg.v` 把 `cpucfg4` 主频声明改为 24 MHz），24 MHz 工作；AXI 访问经 `soc_interconnect.v` 分流到 UART / BootROM / DDR3。 |
| `axi_cdc_bridge.v` crosses the 24 MHz AXI requests into the `soc_clk` (DDR3 user clock) domain; `axi_ddr3_bridge.v` adapts them to the Gowin DDR3 IP native command/data interface. | `axi_cdc_bridge.v` 将 24 MHz 域 AXI 请求跨时钟域到 `soc_clk`（DDR3 用户时钟）域，由 `axi_ddr3_bridge.v` 接高云 DDR3 IP 的原生命令/数据接口。 |
| Reset: after POR + all PLL locks + DDR calibration complete, `core_rst` / `soc_rst` are released. | 复位：上电 POR + 各 PLL lock + DDR 校准完成后产生 `core_rst` / `soc_rst`。 |

### HDMI Text Terminal / HDMI 文本终端

| English | 中文 |
|---------|------|
| `hdmi_text_terminal.v`: the text engine in `clk_sys` (24 MHz) snoops UART `tx_start_valid/tx_start_data` pulses and writes bytes into dual-port `char_ram` (80×25 = 2000 cells), handling CR/LF/BS/TAB and skipping ANSI ESC sequences. | `hdmi_text_terminal.v` 文本引擎在 `clk_sys`（24 MHz）域，直接监听 UART 的 `tx_start_valid/tx_start_data` 脉冲，将字节写入双口 `char_ram`（80×25=2000 字符），支持 CR/LF/BS/TAB 和 ANSI ESC 序列跳过。 |
| The pixel pipeline in `clk25` (25 MHz) generates standard 640×480@60 timing (H: 96+48+640+16=800, V: 2+33+480+10=525), reads `char_ram` with row offset for scrolling, looks up 8×16 ASCII glyphs in `font_rom`, outputs 24-bit RGB with a blinking cursor. | 像素流水线在 `clk25`（25 MHz）域，产生标准 640×480@60 时序（H: 96+48+640+16=800，V: 2+33+480+10=525），按行偏移滚动读取 `char_ram`，由 `font_rom`（8×16 ASCII 字体）查表输出 24-bit RGB，带闪烁光标。 |
| **Reset polarity**: input `rst_pclk` is connected to `hdmi_rst_n` (active-low), so internal pixel/blink counters must reset with `if (!rst_pclk)` (the earlier inverted version held the whole video timing in reset, leaving the monitor with no signal). | **复位极性**：输入端 `rst_pclk` 接 `hdmi_rst_n`（低有效），因此内部像素/闪烁计数器必须用 `if (!rst_pclk)` 复位（此前写反会导致整个视频时序被按住，显示器无信号）。 |
| `dvi_encoder.v`: soft TMDS 8b/10b encoding per channel + `serdes_4b_10to1` (serialized by the project-owned `oddr_serializer.v` wrapper around Gowin ODDR primitives, 125 MHz 5x clock, DDR sampling), differential TMDS clock/data via `ELVDS_OBUF` to both HDMI ports (pins in `src/soc_acg720.cst`). | `dvi_encoder.v`：软 TMDS 8b/10b 编码（每通道 10-bit）+ `serdes_4b_10to1`（由本项目自写的 `oddr_serializer.v` 封装高云 ODDR 原语实现并串转换，125 MHz 5x 时钟，双沿采样），生成差分 TMDS 时钟和数据，`ELVDS_OBUF` 输出到两路 HDMI 引脚（引脚见 `src/soc_acg720.cst`）。 |
| HDMI power/wake-up sequence in `soc_top.v`: after PLL lock, keep `hdmi1_oe/hdmi2_oe` low for ~0.67 s (`pwr_cnt[24]`) before asserting 5V, giving the monitor a clean 5V/HPD rising edge; wait another ~10 ms (`link_cnt[19]`) before releasing `hdmi_rst_n` to send TMDS, so the monitor re-detects and locks without unplugging the cable. | `soc_top.v` 中的 HDMI 上电/唤醒时序：PLL lock 后先保持 `hdmi1_oe/hdmi2_oe` 为低约 0.67 s（`pwr_cnt[24]`），再拉高 5V 电源开关，给显示器一个干净的 5V/HPD 上升沿；之后再等约 10 ms（`link_cnt[19]`）释放 `hdmi_rst_n`，开始发送 TMDS 信号；这样无需拔插 HDMI 线即可让显示器重新检测并锁定画面。 |

### microSD Card / microSD 卡

| English | 中文 |
|---------|------|
| `sd_spi_master.v` implements a simple 8-bit SPI master in the `core_clk` (24 MHz) domain. The SD card is driven in SPI mode: `SD_CLK`=SCLK (N3), `SD_CMD`=MOSI (N4), `SD_DATA0`=MISO (R1, pull-up), `SD_DATA3`=CS (K6); `SD_DATA1/2` are tied high. Pins are constrained in `src/soc_acg720.cst`. | `sd_spi_master.v` 在 `core_clk`（24 MHz）域实现简单 8 位 SPI 主控。SD 卡采用 SPI 模式：`SD_CLK`=SCLK (N3)、`SD_CMD`=MOSI (N4)、`SD_DATA0`=MISO (R1，上拉)、`SD_DATA3`=CS (K6)；`SD_DATA1/2` 固定拉高。引脚约束见 `src/soc_acg720.cst`。 |
| BootROM implements SD SPI protocol (CMD0/CMD8/ACMD41/CMD58, CMD17 single-block read, CMD24 single-block write); supports SDHC/SDXC block addressing (32GB card tested) and requires SD v2.0+. Init clock is 400 kHz (`DIV=29`), working clock 6 MHz (`DIV=1`). | BootROM 实现 SD SPI 协议（CMD0/CMD8/ACMD41/CMD58、CMD17 单块读、CMD24 单块写）；支持 SDHC/SDXC 块寻址（已用 32GB 卡验证），要求 SD v2.0+。初始化时钟 400 kHz（`DIV=29`），工作时钟 6 MHz（`DIV=1`）。 |
| The kernel itself still runs from the embedded lazybox initramfs; the SD card currently holds the raw kernel image loaded by BootROM (no partition table / filesystem). | 内核本身仍使用内嵌的 lazybox initramfs 运行；SD 卡目前存放 BootROM 加载的原始内核镜像（无分区表/文件系统）。 |

### Kernel Trimming Notes / 内核裁剪要点

| English | 中文 |
|---------|------|
| `CONFIG_32BIT=y`, `CONFIG_MMU=y`; unused drivers trimmed; 8250 serial + early console are enough to boot. | `CONFIG_32BIT=y`、`CONFIG_MMU=y`，裁剪掉不需要的驱动，串口 8250 + 早期控制台即可启动。 |
| Device tree `labcore.dts`: `memory` 128MB (`0x00000000, 0x08000000`), CPU `loongarch,la132`, UART `ns16550a @ 0x1fe00000`, `clock-frequency = 24000000`, `reg-shift = 2`. | 设备树 `labcore.dts`：`memory` 128MB（`0x00000000, 0x08000000`），CPU `loongarch,la132`，UART `ns16550a @ 0x1fe00000`，`clock-frequency = 24000000`，`reg-shift = 2`。 |
| initramfs uses lazybox `PROFILE=full STATIC=1` (**must** include full applets; the `basic` build lacks `init`/`mount`, causing PID 1 exit code 127 panic). | initramfs 使用 lazybox `PROFILE=full STATIC=1`（**必须**包含 full applet，`basic` 版缺少 `init`/`mount` 会导致 PID 1 退出码 127 panic）。 |
| `/etc/inittab`: `::respawn:-/bin/sh`; `/etc/profile` mounts `proc/sys/devtmpfs`. | `/etc/inittab`：`::respawn:-/bin/sh`，`/etc/profile` 挂载 `proc/sys/devtmpfs`。 |

## Troubleshooting / 常见问题

| English | 中文 |
|---------|------|
| HDMI shows no signal / black screen | Make sure the latest bitstream is flashed (includes the `if (!rst_pclk)` fix in `hdmi_text_terminal.v`) and the `hdmi_oe` power-on delay works. |
| 显示器无信号 / 全黑 | 确认烧录的是最新比特流（包含 `hdmi_text_terminal.v` 的 `if (!rst_pclk)` 修复），并且 `hdmi_oe` 上电延时正常。 |
| Monitor only lights up after replugging HDMI | Old designs lack the 5V/HPD wake-up sequence; the new bitstream emulates hot-plug via `pwr_cnt/link_cnt`. |
| 显示器要拔插 HDMI 线才亮 | 旧设计没有 5V/HPD 唤醒时序，新 bitstream 已通过 `pwr_cnt/link_cnt` 模拟插线过程。 |
| Kernel panic `exitcode=0x00007f00` | lazybox lacks applets like `init`; rebuild with `PROFILE=full`. |
| 内核 panic `exitcode=0x00007f00` | lazybox 编译时缺少 `init` 等 applet，使用 `PROFILE=full` 重建。 |
| Garbled early kernel log | Old BootROM did not restore 115200 before jumping; current BootROM restores divisor 13. |
| 串口启动日志开头乱码 | 旧 BootROM 跳转前未恢复 115200 分频；当前 BootROM 已在跳转前恢复 divisor 13。 |
| `uart_boot.py` cannot run | Script needs executable permission (set in repo) or invoke with `python3`. |
| `uart_boot.py` 无法运行 | 脚本需要可执行权限（仓库已设置），或直接用 `python3` 调用。 |
| Serial shell appears stuck | Check baud/terminal occupancy with `stty -F /dev/ttyUSB1 115200 raw`; if needed reflash and re-upload the kernel. |
| 串口 Shell 看起来卡住 | 先用 `stty -F /dev/ttyUSB1 115200 raw` 检查波特率/终端占用；必要时重新烧录并按快速开始重新上传内核。 |
| `SD FAIL` in BootROM banner | Card not inserted / not making contact / not an SD v2.0+ (SDHC/SDXC) card; re-insert the card and reflash the bitstream. |
| BootROM 横幅出现 `SD FAIL` | 卡未插入/接触不良/不是 SD v2.0+（SDHC/SDXC）卡；重新插卡并重新烧录比特流。 |
| `SD NO IMAGE` or `SD LOAD FAIL` | SD card has no valid image (or checksum mismatch); run `uart_boot.py` to flash the kernel to SD first. |
| `SD NO IMAGE` 或 `SD LOAD FAIL` | SD 卡没有有效镜像（或校验失败）；先运行 `uart_boot.py` 通过串口烧录内核到 SD 卡。 |
| `uart_boot.py` times out waiting for `FAST` | BootROM already finished the boot window and booted Linux (or SD init failed); re-download the bitstream (`./fpga/tools/flash.sh`) to reset the FPGA and run the script immediately. |
| `uart_boot.py` 等待 `FAST` 超时 | BootROM 已结束启动窗口进入 Linux（或 SD 初始化失败）；重新下载比特流（`./fpga/tools/flash.sh`）复位 FPGA 后立即运行脚本。 |

## License / 许可证

| English | 中文 |
|---------|------|
| This project is licensed under **MulanPSL-2.0** (Mulan Permissive Software License, Version 2). See [`LICENSE`](LICENSE). OpenLA132 upstream copyright notices and Mulan PSL v2 license files are preserved; see [`NOTICE`](NOTICE) for the exact file/directory provenance breakdown (OpenLA132 core vs. ACG720 adaptation RTL, HDMI terminal, BootROM, build scripts, lazybox, Linux kernel, and excluded Gowin IP). | 本项目采用 **MulanPSL-2.0**（木兰宽松许可证，第 2 版）许可，详见 [`LICENSE`](LICENSE)。保留 OpenLA132 上游原始版权声明和 Mulan PSL v2 许可证文件；各目录/文件的来源与许可归属详见 [`NOTICE`](NOTICE)（OpenLA132 核心、ACG720 适配 RTL、HDMI 终端、BootROM、构建脚本、lazybox、Linux 内核以及被排除的高云 IP）。 |

## Third-Party Components / 第三方组件与许可

| Component / 组件 | License / 许可 | Notes / 说明 |
|---------|---------|------|
| [OpenLACores / OpenLA132](https://github.com/loongson/OpenLACores) | Mulan PSL v2 / 木兰宽松许可证 | Verbatim copy under `fpga/src/openla132/` (upstream LICENSE & copyright headers preserved); modified `fpga/src/csr_cpucfg.v` keeps original header / 源码副本见 `fpga/src/openla132/`（保留上游 LICENSE 与版权声明）；修改过的 `src/csr_cpucfg.v` 保留原始文件头 |
| ACG720 adaptation layer / HDMI terminal / BootROM / build scripts / 适配层、HDMI 终端、BootROM、构建脚本 | Mulan PSL v2 / 木兰宽松许可证 | New or modified by this project, see `NOTICE` / 本项目新增或修改，详见 `NOTICE` |
| [lazybox](https://github.com/WHC2006/lazybox) | MIT | License in `linux/lazybox-LICENSE`; source/binary not vendored, build from upstream / 许可见 `linux/lazybox-LICENSE`；源码与二进制不收录，请从上游构建 |
| Linux kernel | GPL-2.0 | Not included; only config, DTS & build scripts provided / 不包含内核源码，仅提供配置、设备树与构建脚本 |
| Gowin DDR3 IP (`fpga/ip/DDR3_IP.v`) | Gowin EDA license / 高云 EDA 许可 | Not committed (vendor-encrypted); generate locally with `fpga/ip/gen_ddr3_ip.tcl` / 不提交（厂商加密），用 `fpga/ip/gen_ddr3_ip.tcl` 本地生成 |
| Gowin EDA outputs / prebuilt binaries / 高云 EDA 产物与预编译二进制 | — | Excluded by `.gitignore`; bitstreams & kernel images build locally / 已由 `.gitignore` 排除，比特流与内核镜像本地构建 |
