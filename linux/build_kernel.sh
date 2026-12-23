#!/bin/bash
# Build the trimmed LA32 Linux kernel with the lazybox initramfs.
# Environment:
#   KERNEL_DIR      path to Linux source tree (default: ../linux-7.2.3)
#   CROSS_COMPILE   loongarch32s toolchain prefix
#   LAZYBOX         path to stripped lazybox binary (used by build_rootfs.sh)
set -e
cd "$(dirname "$0")"

KERNEL_DIR="${KERNEL_DIR:-$(cd ../.. && pwd)/linux-7.2.3}"
OUT="${OUT:-../fpga/fw/kernel.bin}"

if [ -z "${CROSS_COMPILE:-}" ]; then
    for p in loongarch32s-unknown-linux-gnusf- \
             /home/whc/la32/loongarch32s-unknown-linux-gnusf-gcc-16.2.0-ubuntu22.04/bin/loongarch32s-unknown-linux-gnusf-; do
        if command -v "${p}gcc" >/dev/null 2>&1; then
            CROSS_COMPILE="$p"
            break
        fi
    done
fi
[ -n "${CROSS_COMPILE:-}" ] || { echo "set CROSS_COMPILE to a loongarch32 toolchain prefix" >&2; exit 1; }
export CROSS_COMPILE

# 1. Minimal initramfs (lazybox as /init and /bin/sh)
ROOTFS="$(pwd)/rootfs.cpio.gz"
OUT="$ROOTFS" KERNEL_DIR="$KERNEL_DIR" ./build_rootfs.sh

# 2. Apply kernel config, DTS and initramfs into the kernel tree
cp config "$KERNEL_DIR/.config"
cp labcore.dts "$KERNEL_DIR/arch/loongarch/boot/dts/labcore.dts"
cp dts-Makefile "$KERNEL_DIR/arch/loongarch/boot/dts/Makefile"
cp "$ROOTFS" "$KERNEL_DIR/rootfs.cpio.gz"

# 3. Build and convert vmlinux to a raw image
LINUX_DIR="$(pwd)"
cd "$KERNEL_DIR"
make ARCH=loongarch CROSS_COMPILE="$CROSS_COMPILE" olddefconfig
make ARCH=loongarch CROSS_COMPILE="$CROSS_COMPILE" -j"$(nproc)" \
    arch/loongarch/boot/dts/labcore.dtb vmlinux
"${CROSS_COMPILE}objcopy" -O binary vmlinux "$LINUX_DIR/$OUT"
echo "wrote $LINUX_DIR/$OUT"
