/* Minimal LA32 BootROM for ACG720 SoC.
 *
 * Boot flow:
 *   1. Initialise microSD card in SPI mode (SD_* pins).
 *   2. If a valid kernel image header is found on the card, wait a short
 *      window for 'F' (UART flash mode); otherwise load the kernel image
 *      from SD into DDR3 at 0x00200000, verify its checksum and jump to
 *      0x0044e000.
 *   3. If no valid SD image exists, or 'F' is received, enter UART flash
 *      mode: receive <u32 size> <data> <u32 byte-sum> at 1.5 Mbps, write
 *      the image (header + data blocks) to the SD card, verify by reading
 *      it back from SD, then boot from SD.
 *
 * SD card layout:
 *   LBA 2048        : header block
 *                     offset 0 : magic "LA32IMG\0"
 *                     offset 8 : u32 payload size (bytes)
 *                     offset 12: u32 byte checksum of payload
 *                     offset 16: u32 load address (0x00200000)
 *                     offset 20: u32 entry address (0x0044e000)
 *   LBA 2049..      : payload data, 512-byte blocks, last block zero-padded
 *
 * Registers:
 *   UART     0x1fe00000 (16550A, 24 MHz clock)
 *   SD SPI   0x1fe01000 (sd_spi_master)
 */
typedef unsigned int  u32;
typedef unsigned char u8;

#define UART_BASE 0x1fe00000u
#define UART_REG(n) (*(volatile u32 *)(UART_BASE + ((n) << 2)))

#define SD_BASE 0x1fe01000u
#define SD_REG(n) (*(volatile u32 *)(SD_BASE + ((n) << 2)))

#define KERNEL_LOAD_ADDR 0x00200000u
#define BOOTARGS_ADDR    0x00100000u
#define KERNEL_ENTRY     0x0044e000u
#define MAX_IMAGE_SIZE   0x07e00000u

#define SD_HEADER_LBA 2048u
#define SD_DATA_LBA   (SD_HEADER_LBA + 1u)

static const u8 img_magic[8] = {'L', 'A', '3', '2', 'I', 'M', 'G', 0};
static u32 sd_sdhc;

/* ---------------- UART helpers ---------------- */

static void uart_putc(u8 c)
{
    while (!(UART_REG(5) & 0x20u))
        ;
    UART_REG(0) = c;
}

static void uart_puts(const char *s)
{
    while (*s)
        uart_putc((u8)*s++);
}

static u8 uart_getc(void)
{
    while (!(UART_REG(5) & 0x01u))
        ;
    return (u8)UART_REG(0);
}

static void uart_set_div(u32 div)
{
    UART_REG(3) = 0x83;   /* DLAB = 1, 8N1 */
    UART_REG(0) = div & 0xff;
    UART_REG(1) = (div >> 8) & 0xff;
    UART_REG(3) = 0x03;   /* 8N1 */
    UART_REG(2) = 0x07;   /* enable + clear FIFOs */
}

static int uart_wait_f(u32 ms_loops)
{
    u32 i, j;
    for (i = 0; i < ms_loops; i++) {
        while (UART_REG(5) & 0x01u) {
            u32 c = UART_REG(0) & 0xffu;
            if (c == 'F')
                return 1;
        }
        /* roughly 1 ms at 24 MHz; calibrate is not critical */
        for (j = 0; j < 2500u; j++)
            __asm__ __volatile__("" ::: "memory");
    }
    return 0;
}

/* ---------------- SD SPI helpers ---------------- */

static u8 sd_xfer(u8 b)
{
    while (SD_REG(4) & 1u)
        ;
    SD_REG(2) = (u32)b;
    while (SD_REG(4) & 1u)
        ;
    return (u8)SD_REG(3);
}

static void sd_select(void)
{
    SD_REG(0) = 0u;       /* CS_N low */
}

static void sd_deselect(void)
{
    SD_REG(0) = 1u;       /* CS_N high */
    sd_xfer(0xFF);
}

static u8 sd_cmd(u8 cmd, u32 arg, u8 crc)
{
    u32 i;
    u8 r;
    sd_xfer(0xFF);
    sd_xfer((u8)(0x40u | cmd));
    sd_xfer((u8)(arg >> 24));
    sd_xfer((u8)(arg >> 16));
    sd_xfer((u8)(arg >> 8));
    sd_xfer((u8)arg);
    sd_xfer(crc);
    for (i = 0; i < 32u; i++) {
        r = sd_xfer(0xFF);
        if ((r & 0x80u) == 0u)
            return r;
    }
    return 0xFF;
}

static int sd_init(void)
{
    u32 i, r, r7, ocr;

    sd_sdhc = 0;
    SD_REG(1) = 29u;      /* 400 kHz init clock */
    SD_REG(0) = 1u;       /* CS high */
    for (i = 0; i < 12u; i++)
        sd_xfer(0xFF);    /* >74 clocks with CS high */

    sd_select();
    r = sd_cmd(0, 0, 0x95);
    sd_deselect();
    if (r != 0x01u)
        return -1;

    /* CMD8: check SD v2.0+ (needed for SDHC/SDXC 32GB cards). */
    sd_select();
    r = sd_cmd(8, 0x1AAu, 0x87);
    r7 = 0;
    if (r == 0x01u) {
        for (i = 0; i < 4u; i++)
            r7 = (r7 << 8) | sd_xfer(0xFF);
    }
    sd_deselect();
    if (r != 0x01u || (r7 & 0xFFFu) != 0x1AAu)
        return -2;

    /* ACMD41 with HCS=1 until card leaves idle state. */
    r = 0x01u;
    for (i = 0; i < 8000u; i++) {
        sd_select();
        r = sd_cmd(55, 0, 0xFF);
        sd_deselect();
        if (r != 0x00u && r != 0x01u)
            return -3;
        sd_select();
        r = sd_cmd(41, 0x40000000u, 0xFF);
        sd_deselect();
        if (r == 0x00u)
            break;
        if (r != 0x01u && r != 0xFFu)
            return -4;
    }
    if (r != 0x00u)
        return -5;

    /* CMD58: read OCR, check CCS (block addressing) bit. */
    sd_select();
    r = sd_cmd(58, 0, 0xFF);
    ocr = 0;
    if (r == 0x00u) {
        for (i = 0; i < 4u; i++)
            ocr = (ocr << 8) | sd_xfer(0xFF);
    }
    sd_deselect();
    if (r != 0x00u)
        return -6;
    if (ocr & 0x40000000u)
        sd_sdhc = 1;
    else
        return -7;        /* only block-addressed SDHC/SDXC supported */

    SD_REG(1) = 1u;       /* 6 MHz working clock */
    return 0;
}

static u32 sd_read_block(u32 lba, u8 *buf)
{
    u32 addr = sd_sdhc ? lba : (lba << 9);
    u32 i, t;
    u8 r, tok;

    sd_select();
    r = sd_cmd(17, addr, 0xFF);
    if (r != 0x00u) {
        sd_deselect();
        return 1;
    }
    tok = 0xFF;
    for (t = 0; t < 200000u; t++) {
        tok = sd_xfer(0xFF);
        if (tok == 0xFEu)
            break;
        if (tok != 0xFFu) {
            sd_deselect();
            return 2;
        }
    }
    if (tok != 0xFEu) {
        sd_deselect();
        return 3;
    }
    for (i = 0; i < 512u; i++)
        buf[i] = sd_xfer(0xFF);
    sd_xfer(0xFF);
    sd_xfer(0xFF);
    sd_deselect();
    return 0;
}

static u32 sd_write_block(u32 lba, const u8 *buf)
{
    u32 addr = sd_sdhc ? lba : (lba << 9);
    u32 i, t;
    u8 r, resp;

    sd_select();
    r = sd_cmd(24, addr, 0xFF);
    if (r != 0x00u) {
        sd_deselect();
        return 1;
    }
    for (t = 0; t < 200000u; t++) {
        if (sd_xfer(0xFF) == 0xFFu)
            break;
    }
    sd_xfer(0xFEu);
    for (i = 0; i < 512u; i++)
        sd_xfer(buf[i]);
    sd_xfer(0xFF);
    sd_xfer(0xFF);
    resp = sd_xfer(0xFF);
    if ((resp & 0x1Fu) != 0x05u) {
        sd_deselect();
        return 2;
    }
    for (t = 0; t < 2000000u; t++) {
        if (sd_xfer(0xFF) == 0xFFu)
            break;
    }
    if (t == 2000000u) {
        sd_deselect();
        return 3;
    }
    sd_deselect();
    return 0;
}

/* ---------------- SD image helpers ---------------- */

static u32 rd32le(const u8 *p)
{
    return (u32)p[0] | ((u32)p[1] << 8) |
           ((u32)p[2] << 16) | ((u32)p[3] << 24);
}

static void wr32le(u8 *p, u32 v)
{
    p[0] = (u8)v;
    p[1] = (u8)(v >> 8);
    p[2] = (u8)(v >> 16);
    p[3] = (u8)(v >> 24);
}

static int header_valid(const u8 *h)
{
    u32 i, size;
    for (i = 0; i < 8u; i++)
        if (h[i] != img_magic[i])
            return 0;
    size = rd32le(h + 8);
    if (size == 0u || size > MAX_IMAGE_SIZE)
        return 0;
    if (rd32le(h + 16) != KERNEL_LOAD_ADDR)
        return 0;
    if (rd32le(h + 20) != KERNEL_ENTRY)
        return 0;
    return 1;
}

static int sd_has_image(void)
{
    u32 hdr[128];
    if (sd_read_block(SD_HEADER_LBA, (u8 *)hdr) != 0u)
        return 0;
    return header_valid((const u8 *)hdr);
}

/* Read header + image from SD into DDR3 and verify byte checksum. */
static int sd_load(void)
{
    u32 hdr[128];
    u32 size, sum, nblocks, i, words, w, acc;
    u8 *dst = (u8 *)KERNEL_LOAD_ADDR;
    const u8 *h = (const u8 *)hdr;

    if (sd_read_block(SD_HEADER_LBA, (u8 *)hdr) != 0u)
        return -1;
    if (!header_valid(h))
        return -2;
    size = rd32le(h + 8);
    sum  = rd32le(h + 12);
    nblocks = (size + 511u) >> 9;
    for (i = 0; i < nblocks; i++) {
        if (sd_read_block(SD_DATA_LBA + i, dst + (i << 9)) != 0u)
            return -3;
    }

    acc = 0;
    words = size >> 2;
    for (i = 0; i < words; i++) {
        w = ((volatile u32 *)dst)[i];
        acc += (w & 0xffu) + ((w >> 8) & 0xffu) +
               ((w >> 16) & 0xffu) + (w >> 24);
    }
    {
        volatile u8 *tail = (volatile u8 *)(KERNEL_LOAD_ADDR + (words << 2));
        for (i = words << 2; i < size; i++)
            acc += *tail++;
    }
    if (acc != sum)
        return -4;
    return (int)size;
}

/* Write header + image from DDR3 to SD. */
static int sd_write_image(u32 size, u32 sum)
{
    u32 hdr[128];
    u32 i, j, nblocks, off, rem;
    u8 *h = (u8 *)hdr;
    const u8 *src = (const u8 *)KERNEL_LOAD_ADDR;
    u8 tail[512];

    for (i = 0; i < 128u; i++)
        hdr[i] = 0u;
    for (i = 0; i < 8u; i++)
        h[i] = img_magic[i];
    wr32le(h + 8, size);
    wr32le(h + 12, sum);
    wr32le(h + 16, KERNEL_LOAD_ADDR);
    wr32le(h + 20, KERNEL_ENTRY);
    if (sd_write_block(SD_HEADER_LBA, h) != 0u)
        return -1;

    nblocks = (size + 511u) >> 9;
    for (i = 0; i < nblocks; i++) {
        off = i << 9;
        if (off + 512u <= size) {
            if (sd_write_block(SD_DATA_LBA + i, src + off) != 0u)
                return -2;
        } else {
            rem = size - off;
            for (j = 0; j < rem; j++)
                tail[j] = src[off + j];
            for (; j < 512u; j++)
                tail[j] = 0u;
            if (sd_write_block(SD_DATA_LBA + i, tail) != 0u)
                return -3;
        }
    }
    return 0;
}

static void jump_kernel(void)
{
    __asm__ __volatile__("dbar 0\n\t" ::: "memory");
    register u32 a0 __asm__("$a0") = 0;
    register u32 a1 __asm__("$a1") = BOOTARGS_ADDR;
    register u32 a2 __asm__("$a2") = 0;
    register u32 a3 __asm__("$a3") = 0;
    __asm__ __volatile__("jirl $zero, %4, 0"
                         : : "r"(a0), "r"(a1), "r"(a2), "r"(a3),
                             "r"(KERNEL_ENTRY)
                         : "memory");
    for (;;)
        ;
}

/* ---------------- main ---------------- */

static const char bootargs[] =
    "console=ttyS0,115200 init=/init loglevel=8 earlycon swiotlb=64 "
    "dhash_entries=16384 ihash_entries=16384 norandmaps";

void main(void)
{
    u32 i, nbytes, nwords, sum, csum, w, b0, b1, b2, b3;
    volatile u32 *mem = (volatile u32 *)KERNEL_LOAD_ADDR;
    int sd_ok;

    /* Copy bootargs to the physical buffer expected by the kernel. */
    {
        volatile u8 *dst = (volatile u8 *)BOOTARGS_ADDR;
        const char *src = bootargs;
        do {
            *dst++ = (u8)*src;
        } while (*src++);
    }

    uart_set_div(13);
    uart_puts("\r\nLA32-ACG720 BOOTROM\r\n");

    sd_ok = sd_init();
    if (sd_ok == 0) {
        uart_puts("SD OK (SDHC/SDXC)\r\n");
        if (sd_has_image()) {
            uart_puts("SD IMAGE FOUND\r\n");
            uart_puts("F=FLASH, WAIT=SD BOOT\r\n");
            if (uart_wait_f(2000u))
                goto flash;
            if (sd_load() > 0) {
                uart_puts("SD BOOT\r\n");
                jump_kernel();
            }
            uart_puts("SD LOAD FAIL\r\n");
        } else {
            uart_puts("SD NO IMAGE\r\n");
        }
    } else {
        uart_puts("SD FAIL\r\n");
    }

    uart_puts("SEND 'F' TO FLASH\r\n");
    while (uart_getc() != 'F')
        ;

flash:
    /* Reply at 115200 first so the host can switch baud reliably. */
    uart_puts("FAST\r\n");
    while (!(UART_REG(5) & 0x40u))
        ;
    /* 24MHz / (16 * 1) = 1.5 Mbps (exact match for CH340 @ 48MHz) */
    uart_set_div(1);

    for (;;) {
        /* Read 4-byte little-endian image size. */
        nbytes = 0;
        for (i = 0; i < 4u; i++)
            nbytes |= ((u32)uart_getc()) << (8 * i);
        if (nbytes == 0u || nbytes > MAX_IMAGE_SIZE) {
            uart_puts("BAD SIZE\r\n");
            continue;
        }
        break;
    }

    sum = 0;
    nwords = nbytes >> 2;
    for (i = 0; i < nwords; i++) {
        b0 = uart_getc();
        b1 = uart_getc();
        b2 = uart_getc();
        b3 = uart_getc();
        sum += b0 + b1 + b2 + b3;
        w = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
        mem[i] = w;
    }
    {
        volatile u8 *tail = (volatile u8 *)(KERNEL_LOAD_ADDR + (nwords << 2));
        for (i = (nwords << 2); i < nbytes; i++) {
            u32 b = uart_getc();
            sum += b;
            *tail++ = (u8)b;
        }
    }

    csum = 0;
    for (i = 0; i < 4u; i++)
        csum |= ((u32)uart_getc()) << (8 * i);

    if (csum != sum) {
        uart_puts("BADSUM\r\n");
        for (;;)
            ;
    }

    if (sd_ok != 0) {
        uart_puts("SDERR\r\n");
        for (;;)
            ;
    }

    uart_puts("WRITING SD\r\n");
    if (sd_write_image(nbytes, sum) != 0) {
        uart_puts("SDERR\r\n");
        for (;;)
            ;
    }
    uart_puts("OK\r\n");
    while (!(UART_REG(5) & 0x40u))
        ;
    uart_set_div(13);

    /* Boot from SD (read back and verify what was just flashed). */
    if (sd_load() > 0) {
        uart_puts("SD BOOT\r\n");
        jump_kernel();
    }
    uart_puts("SD BOOT FAIL\r\n");
    for (;;)
        ;
}
