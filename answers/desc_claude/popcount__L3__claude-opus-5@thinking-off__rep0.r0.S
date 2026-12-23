/* call-id: 045287 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n, rsi = a, rdx = counts
 *   counts[i] = number of set bits in a[i], for i in [0, n)
 *
 * Main loop : AVX2 nibble-lookup popcount (vpshufb + vpsadbw),
 *             4 elements (32 bytes) per iteration.
 * Tail      : scalar SWAR popcount for the remaining 0..3 elements.
 * No external calls. SSE2/AVX/AVX2 only (no AVX-512).
 */

        .section .rodata
        .p2align 5
.Lnib:                                  /* popcount of nibble 0..15, x2 lanes */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lmask0f:
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0: nothing to do */

        xorl    %eax, %eax              /* i = 0 */

        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = n & ~3 : vector trip count */
        jz      .Ltail

        vmovdqa .Lnib(%rip),    %ymm6
        vmovdqa .Lmask0f(%rip), %ymm7
        vpxor   %xmm5, %xmm5, %xmm5

        .p2align 4
.Lvec:
        vmovdqu (%rsi,%rax,8), %ymm0    /* load 4 x u64 */

        vpsrlw  $4, %ymm0, %ymm1
        vpand   %ymm7, %ymm0, %ymm0     /* low  nibbles */
        vpand   %ymm7, %ymm1, %ymm1     /* high nibbles */

        vpshufb %ymm0, %ymm6, %ymm2
        vpshufb %ymm1, %ymm6, %ymm3
        vpaddb  %ymm3, %ymm2, %ymm2     /* per-byte popcount, 0..8 */

        vpsadbw %ymm5, %ymm2, %ymm2     /* sum 8 bytes -> each qword lane */

        vmovdqu %ymm2, (%rdx,%rax,8)    /* store 4 x long */

        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec

        vzeroupper

        .p2align 4
.Ltail:
        cmpq    %rdi, %rax
        jae     .Lret

        movq    (%rsi,%rax,8), %rcx     /* x */

        /* SWAR popcount of %rcx, result in %rcx */
        movq    %rcx, %r8
        shrq    $1, %r8
        movabsq $0x5555555555555555, %r9
        andq    %r9, %r8
        subq    %r8, %rcx               /* x -= (x>>1) & 0x5555... */

        movabsq $0x3333333333333333, %r9
        movq    %rcx, %r8
        shrq    $2, %r8
        andq    %r9, %r8
        andq    %r9, %rcx
        addq    %r8, %rcx               /* x = (x & 0x3333) + ((x>>2) & 0x3333) */

        movq    %rcx, %r8
        shrq    $4, %r8
        addq    %r8, %rcx
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        andq    %r9, %rcx               /* x = (x + (x>>4)) & 0x0f0f... */

        movabsq $0x0101010101010101, %r9
        imulq   %r9, %rcx
        shrq    $56, %rcx               /* sum of bytes */

        movq    %rcx, (%rdx,%rax,8)

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail

.Lret:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
