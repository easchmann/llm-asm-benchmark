/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 vector kernel (4 elements / iteration) + Kernighan scalar tail
 * (0..3 elements). No stack usage, no calls, leaf function.
 */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        movq    %rdi, %r8              /* r = n & 3, tail elements */
        andq    $3, %r8
        movq    %rdi, %rcx             /* q = n >> 2, vector chunks */
        shrq    $2, %rcx
        testq   %rcx, %rcx
        je      .Ltail                 /* n < 4: only the tail runs */

        /* constants: only needed by the vector kernel */
        vmovdqa .LCmask(%rip), %ymm1   /* 0x0f x 32 */
        vmovdqa .LClut(%rip),  %ymm2   /* popcount of nibbles, per 128-bit lane */
        vpxor   %ymm3, %ymm3, %ymm3    /* zero (for vpsadbw) */

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0          /* 4 x unsigned long */

        vpand   %ymm1, %ymm0, %ymm4    /* low nibble of each byte  (0..15) */
        vpsrlw  $4, %ymm0, %ymm5
        vpand   %ymm1, %ymm5, %ymm5    /* high nibble of each byte (0..15) */

        vpshufb %ymm4, %ymm2, %ymm4    /* popcount(low nibbles)  per byte */
        vpshufb %ymm5, %ymm2, %ymm5    /* popcount(high nibbles) per byte */
        vpaddb  %ymm5, %ymm4, %ymm0    /* popcount of each source byte (0..8) */

        vpsadbw %ymm3, %ymm0, %ymm0    /* per 8-byte group: count (0..64) */
        vmovdqu %ymm0, (%rdx)          /* counts[4j .. 4j+3] */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvloop

        .p2align 4
.Ltail:
        testq   %r8, %r8
        je      .Ldone
.Ltailloop:
        movq    (%rsi), %r9            /* v = a[...] */
        xorl    %r10d, %r10d           /* c = 0 */
        testq   %r9, %r9
        je      .Lstore
.Linner:
        incq    %r10                   /* c++ */
        leaq    -1(%r9), %rax          /* v - 1 */
        andq    %rax, %r9              /* v &= v - 1  (sets ZF) */
        jne     .Linner
.Lstore:
        movq    %r10, (%rdx)           /* counts[...] = c */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jne     .Ltailloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        /* ---------------- constants ---------------- */
        .section .rodata
        .p2align 5
.LClut:                                 /* popcount(0..15), once per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.LCmask:                                /* nibble mask, 32 bytes */
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
