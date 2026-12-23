/* Minimal LA32 BootROM for ACG720 SoC.
 * Loads a raw kernel image over UART into DDR3 at 0x00200000,
 * writes bootargs to 0x00100000, then jumps to 0x0044e000.
 */
typedef unsigned int  u32;
typedef unsigned char u8;

#define UART_BASE 0x1fe00000u
#define UART_REG(n) (*(volatile u32 *)(UART_BASE + ((n) << 2)))

#define KERNEL_LOAD_ADDR 0x00200000u
#define BOOTARGS_ADDR    0x00100000u
#define KERNEL_ENTRY     0x0044e000u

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

static const char bootargs[] =
    "console=ttyS0,115200 init=/init loglevel=8 earlycon swiotlb=64 "
    "dhash_entries=16384 ihash_entries=16384 norandmaps";

void main(void)
{
    u32 i, nbytes, nwords, sum, csum, w, b0, b1, b2, b3;
    volatile u32 *mem = (volatile u32 *)KERNEL_LOAD_ADDR;

    /* Copy bootargs to the physical buffer expected by the kernel. */
    {
        volatile u8 *dst = (volatile u8 *)BOOTARGS_ADDR;
        const char *src = bootargs;
        do {
            *dst++ = (u8)*src;
        } while (*src++);
    }

    /* Start at 115200 (divisor 13 @ 24MHz), ask host to switch to fast mode. */
    uart_set_div(13);
    uart_puts("\r\nLA32-ACG720 BOOTROM\r\n");
    uart_puts("SEND 'F' TO START\r\n");
    while (uart_getc() != 'F')
        ;

    /* 24MHz / (16 * 1) = 1.5 Mbps (exact match for CH340 @ 48MHz) */
    uart_set_div(1);
    uart_puts("FAST\r\n");

    for (;;) {
        /* Read 4-byte little-endian image size. */
        nbytes = 0;
        for (i = 0; i < 4; i++)
            nbytes |= ((u32)uart_getc()) << (8 * i);

        if (nbytes == 0 || nbytes > 0x08000000u) {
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
    for (i = 0; i < 4; i++)
        csum |= ((u32)uart_getc()) << (8 * i);

    if (csum != sum) {
        uart_puts("BADSUM\r\n");
        for (;;)
            ;
    }
    uart_puts("OK\r\n");
    /* Wait for TX FIFO to drain, then restore 115200 (divisor 13 @ 24MHz)
     * so the kernel earlycon output is legible before ttyS0 takes over. */
    while (!(UART_REG(5) & 0x40u))
        ;
    uart_set_div(13);

    /* Data & instruction barrier before jumping. */
    __asm__ __volatile__("dbar 0\n\t" ::: "memory");

    {
        register u32 a0 __asm__("$a0") = 0;
        register u32 a1 __asm__("$a1") = BOOTARGS_ADDR;
        register u32 a2 __asm__("$a2") = 0;
        register u32 a3 __asm__("$a3") = 0;
        __asm__ __volatile__("jirl $zero, %4, 0"
                             : : "r"(a0), "r"(a1), "r"(a2), "r"(a3),
                                 "r"(KERNEL_ENTRY)
                             : "memory");
    }
    for (;;)
        ;
}
