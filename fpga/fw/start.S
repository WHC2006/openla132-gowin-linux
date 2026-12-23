    .section .text.start, "ax"
    .globl _start
_start:
    li.w    $sp, 0x001f0000
    li.w    $t0, 0x00100000
    li.w    $t1, 0x0044e000
    li.w    $a0, 0
    li.w    $a1, 0x00100000
    li.w    $a2, 0
    li.w    $a3, 0
    bl      main
    jirl    $zero, $t1, 0
1:  b       1b
