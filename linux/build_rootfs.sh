#!/bin/bash
# Build the minimal initramfs containing lazybox as /init and /bin/sh.
# Usage: LAZYBOX=/path/to/lazybox/stripped ./build_rootfs.sh
# Lazybox upstream: https://github.com/WHC2006/lazybox
set -e
cd "$(dirname "$0")"

LAZYBOX="${LAZYBOX:-}"
KERNEL_DIR="${KERNEL_DIR:-$(cd ../.. && pwd)/linux-7.2.3}"
OUT="${OUT:-rootfs.cpio.gz}"

if [ -z "$LAZYBOX" ] || [ ! -x "$LAZYBOX" ]; then
    echo "lazybox binary not found: ${LAZYBOX:-<LAZYBOX not set>}" >&2
    echo "Build it from https://github.com/WHC2006/lazybox with PROFILE=full STATIC=1," >&2
    echo "then set LAZYBOX=/path/to/lazybox/lazybox (see README)." >&2
    exit 1
fi

GEN_INIT_CPIO="$KERNEL_DIR/usr/gen_init_cpio"
if [ ! -x "$GEN_INIT_CPIO" ]; then
    GEN_INIT_CPIO="./gen_init_cpio"
    cc -O2 -o "$GEN_INIT_CPIO" "$KERNEL_DIR/usr/gen_init_cpio.c"
fi

LIST="$(mktemp)"
trap 'rm -f "$LIST"' EXIT
cat > "$LIST" <<EOF
dir /bin 0755 0 0
file /bin/lazybox $LAZYBOX 0755 0 0
slink /bin/sh lazybox 0777 0 0
slink /bin/mount lazybox 0777 0 0
slink /bin/umount lazybox 0777 0 0
slink /bin/cat lazybox 0777 0 0
slink /bin/ls lazybox 0777 0 0
slink /bin/echo lazybox 0777 0 0
slink /bin/printf lazybox 0777 0 0
slink /bin/mkdir lazybox 0777 0 0
slink /bin/rm lazybox 0777 0 0
slink /bin/cp lazybox 0777 0 0
slink /bin/mv lazybox 0777 0 0
slink /bin/grep lazybox 0777 0 0
slink /bin/sed lazybox 0777 0 0
slink /bin/awk lazybox 0777 0 0
slink /bin/sleep lazybox 0777 0 0
slink /bin/init lazybox 0777 0 0
slink /bin/mknod lazybox 0777 0 0
slink /bin/ps lazybox 0777 0 0
slink /bin/kill lazybox 0777 0 0
slink /bin/dmesg lazybox 0777 0 0
slink /bin/uname lazybox 0777 0 0
slink /bin/free lazybox 0777 0 0
slink /bin/uptime lazybox 0777 0 0
slink /bin/clear lazybox 0777 0 0
slink /bin/reboot lazybox 0777 0 0
slink /bin/poweroff lazybox 0777 0 0
slink /bin/halt lazybox 0777 0 0
slink /init bin/lazybox 0777 0 0
dir /dev 0755 0 0
nod /dev/console 0600 0 0 c 5 1
nod /dev/null 0666 0 0 c 1 3
nod /dev/tty 0666 0 0 c 5 0
dir /proc 0555 0 0
dir /sys 0555 0 0
dir /tmp 1777 0 0
dir /root 0700 0 0
dir /etc 0755 0 0
dir /etc/init.d 0755 0 0
file /etc/profile $PWD/rootfs/etc/profile 0644 0 0
file /etc/inittab $PWD/rootfs/etc/inittab 0644 0 0
file /etc/init.d/rcS $PWD/rootfs/etc/init.d/rcS 0755 0 0
EOF

"$GEN_INIT_CPIO" "$LIST" | gzip -9 > "$OUT"
echo "wrote $OUT ($(stat -c %s "$OUT") bytes)"
