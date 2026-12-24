#!/usr/bin/env python3
"""Flash kernel.bin to the ACG720 microSD card over UART, then boot from SD,
and attach an interactive terminal (stdin/stdout) to the Linux console.

Protocol (fw/bootrom.c):
  115200 8N1 (core clock 24MHz, divisor 13):
      BootROM initialises the SD card; if an image is present it waits briefly
      ("F=FLASH, WAIT=SD BOOT"); if no image is present it prints
      "SEND 'F' TO FLASH".
  host sends 'F' -> BootROM prints "FAST\r\n" at 115200, then switches to
      1.5 Mbps (divisor 1)
  1500000 8N1: <u32 size> <data> <u32 byte-sum>; BootROM writes the image to
      SD (LBA 2048 header + data), replies "OK\r\n", restores 115200 and
      boots the image back from SD.
"""
import argparse
import fcntl
import os
import select
import struct
import sys
import termios
import time

TCGETS2 = 0x802C542A
TCSETS2 = 0x402C542B
BOTHER = 0x1000
CBAUD = 0x100F
CRTSCTS = 0x80000000

DEFAULT_IMAGE = os.path.join(
    os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
    'fpga', 'fw', 'kernel.bin')


def set_baud(fd, baud):
    """Set arbitrary baud rate on Linux using termios2 (BOTHER), raw 8N1."""
    buf = bytearray(44)
    fcntl.ioctl(fd, TCGETS2, buf, True)
    iflag, oflag, cflag, lflag = struct.unpack_from('<IIII', buf, 0)
    iflag = 0
    oflag = 0
    lflag = 0
    cflag = (cflag & ~(CBAUD | CRTSCTS | termios.CSIZE |
                       termios.CSTOPB | termios.PARENB)) \
            | BOTHER | termios.CS8 | termios.CREAD | termios.CLOCAL
    struct.pack_into('<IIII', buf, 0, iflag, oflag, cflag, lflag)
    buf[16] = 0  # c_line
    buf[17:36] = bytes([0] * 19)
    buf[17 + termios.VMIN] = 0
    buf[17 + termios.VTIME] = 0
    struct.pack_into('<II', buf, 36, baud, baud)
    fcntl.ioctl(fd, TCSETS2, buf)


def read_until(fd, marker, timeout=20.0, echo=False):
    data = b''
    end = time.time() + timeout
    while marker not in data:
        remain = end - time.time()
        if remain <= 0:
            raise TimeoutError(f"timeout waiting for {marker!r}, got {data!r}")
        r, _, _ = select.select([fd], [], [], min(remain, 0.2))
        if r:
            try:
                chunk = os.read(fd, 4096)
            except BlockingIOError:
                chunk = b''
            if not chunk:
                continue
            data += chunk
            if echo:
                sys.stdout.buffer.write(chunk)
                sys.stdout.buffer.flush()
    return data


def upload(dev, image_path, no_attach=False, capture_seconds=60.0,
           console_cmd=None):
    data = open(image_path, 'rb').read()
    print(f"[uart_boot] image {image_path}: {len(data)} bytes", flush=True)
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    try:
        # Start at 115200 8N1
        set_baud(fd, 115200)
        termios.tcflush(fd, termios.TCIOFLUSH)

        # If the BootROM is already sitting at its prompt, it may have
        # printed the banner before we opened the port. Send 'F' regardless.
        # If it is still initialising the SD card, the UART RX FIFO holds it.
        print("[uart_boot] sending 'F' to enter flash mode", flush=True)
        os.write(fd, b'F')
        # BootROM replies "FAST\r\n" at 115200 before switching to 1.5 Mbps.
        read_until(fd, b"FAST\r\n", timeout=30.0, echo=True)
        set_baud(fd, 1500000)
        time.sleep(0.02)
        termios.tcflush(fd, termios.TCIFLUSH)
        time.sleep(0.02)

        hdr = struct.pack('<I', len(data))
        csum = struct.pack('<I', sum(data) & 0xffffffff)
        payload = hdr + data + csum

        print(f"[uart_boot] uploading {len(payload)} bytes at 1500000 baud...",
              flush=True)
        t0 = time.time()
        flags = fcntl.fcntl(fd, fcntl.F_GETFL)
        fcntl.fcntl(fd, fcntl.F_SETFL, flags & ~os.O_NONBLOCK)
        view = memoryview(payload)
        sent = 0
        chunk_size = 4096
        next_report = 0
        while sent < len(payload):
            n = os.write(fd, view[sent:sent + chunk_size])
            sent += n
            if sent >= next_report:
                print(f"[uart_boot] {sent}/{len(payload)} ({time.time()-t0:.1f}s)",
                      flush=True)
                next_report += 512 * 1024
        print(f"[uart_boot] upload sent in {time.time()-t0:.2f}s, "
              f"waiting for SD write + OK...", flush=True)

        flags = fcntl.fcntl(fd, fcntl.F_GETFL)
        fcntl.fcntl(fd, fcntl.F_SETFL, flags | os.O_NONBLOCK)
        # Writing the image to SD and verifying can take a while.
        read_until(fd, b"OK\r\n", timeout=240.0, echo=True)
        print("\n[uart_boot] image written to SD, switching console to 115200",
              flush=True)
        # BootROM restores 115200 and reloads the image from SD (several s).
        time.sleep(0.005)
        set_baud(fd, 115200)
        time.sleep(0.005)
        termios.tcflush(fd, termios.TCIFLUSH)

        if no_attach:
            print(f"[uart_boot] capturing console for {capture_seconds}s...",
                  flush=True)
            out = b''
            end = time.time() + capture_seconds
            cmd_sent = False
            while time.time() < end:
                r, _, _ = select.select([fd], [], [], 0.2)
                if r:
                    try:
                        chunk = os.read(fd, 4096)
                    except BlockingIOError:
                        chunk = b''
                    if chunk:
                        out += chunk
                        sys.stdout.buffer.write(chunk)
                        sys.stdout.buffer.flush()
                if (console_cmd and not cmd_sent and
                        (b'# ' in out[-4096:] or b'/ #' in out[-4096:] or
                         b'sh-' in out.lower())):
                    os.write(fd, console_cmd.encode())
                    cmd_sent = True
            return
        print(f"[uart_boot] attached to {dev} (Ctrl-] to exit)", flush=True)
        stdin_fd = sys.stdin.fileno()
        old_stdin = termios.tcgetattr(stdin_fd)
        try:
            raw = termios.tcgetattr(stdin_fd)
            raw[0] &= ~(termios.IXON | termios.ICRNL | termios.INLCR)
            raw[1] &= ~termios.OPOST
            raw[3] &= ~(termios.ECHO | termios.ICANON | termios.ISIG | termios.IEXTEN)
            raw[6][termios.VMIN] = 1
            raw[6][termios.VTIME] = 0
            termios.tcsetattr(stdin_fd, termios.TCSANOW, raw)
            while True:
                r, _, _ = select.select([fd, stdin_fd], [], [], 1.0)
                if fd in r:
                    try:
                        out = os.read(fd, 4096)
                    except BlockingIOError:
                        out = b''
                    if out:
                        sys.stdout.buffer.write(out)
                        sys.stdout.buffer.flush()
                if stdin_fd in r:
                    inp = os.read(stdin_fd, 1024)
                    if not inp:
                        break
                    if b'\x1d' in inp:  # Ctrl-]
                        break
                    os.write(fd, inp)
        finally:
            termios.tcsetattr(stdin_fd, termios.TCSANOW, old_stdin)
    finally:
        os.close(fd)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--dev', default='/dev/ttyUSB1')
    ap.add_argument('--image', default=DEFAULT_IMAGE)
    ap.add_argument('--no-attach', action='store_true')
    ap.add_argument('--capture-seconds', type=float, default=90.0)
    ap.add_argument('--console-cmd', default=None)
    args = ap.parse_args()
    upload(args.dev, args.image, args.no_attach, args.capture_seconds,
           args.console_cmd)
