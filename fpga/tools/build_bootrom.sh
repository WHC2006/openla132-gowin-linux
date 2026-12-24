#!/bin/bash
# Build the LA32 BootROM image and convert it to bootrom.hex.
# Requires a loongarch32 toolchain; set CROSS_COMPILE or TC_PREFIX if needed.
set -e
cd "$(dirname "$0")/.."

TC="${TC_PREFIX:-${CROSS_COMPILE:-loongarch32s-unknown-linux-gnusf-}}"

"${TC}gcc" -march=la32v1.0 -mabi=ilp32s -O2 -G0 -fno-pic -fno-pie \
    -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
    -fno-unwind-tables -nostdlib -T fw/bootrom.ld \
    fw/start.S fw/bootrom.c -o fw/bootrom.elf
"${TC}objcopy" -O binary fw/bootrom.elf fw/bootrom.bin

python3 - <<'EOF'
data = open('fw/bootrom.bin', 'rb').read()
print("bootrom size:", len(data))
assert len(data) <= 8192
data += b'\x00' * ((-len(data)) % 4)
words = [int.from_bytes(data[i:i + 4], 'little') for i in range(0, len(data), 4)]
words += [0] * (2048 - len(words))
with open('fw/bootrom.hex', 'w') as f:
    for w in words:
        f.write('%08x\n' % w)
EOF
