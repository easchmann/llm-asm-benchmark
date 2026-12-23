/* popcount: counts[i] = popcount(a[i]) for i in [0, n)
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Uses the AVX2 nibble-LUT (vpshufb) technique plus vpsadbw to reduce
 * byte counts to per-qword totals.  POPCNT (SSE4.2) is deliberately
 * avoided; the scalar tail uses a SWAR popcount.
 */

        .section .rodata
        .align 32
.Llut:                                  /* popcount of each nibble, twice */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .align 32
.Lmask0f:
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f

        .text
        .globl popcount
        .type  popcount, @function
popcount:
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0 : nothing to do */

        xorl    %eax, %eax              /* i = 0 */

        cmpq    $4, %rdi
        jb      .Lscalar_head           /* fewer than 4 elements: scalar only */

        vmovdqa .Llut(%rip), %ymm3      /* nibble LUT            */
        vmovdqa .Lmask0f(%rip), %ymm5   /* 0x0f byte mask        */
        vpxor   %xmm4, %xmm4, %xmm4     /* zero for vpsadbw      */

        cmpq    $8, %rdi
        jb      .Lcheck4

        movq    %rdi, %rcx
        andq    $-8, %rcx               /* rcx = n & ~7 */

        .align 16
.Lloop8:
        vmovdqu (%rsi,%rax,8), %ymm0        /* a[i+0..3] */
        vmovdqu 32(%rsi,%rax,8), %ymm6      /* a[i+4..7] */

        vpsrlw  $4, %ymm0, %ymm1
        vpsrlw  $4, %ymm6, %ymm7
        vpand   %ymm5, %ymm0, %ymm0         /* low nibbles  */
        vpand   %ymm5, %ymm1, %ymm1         /* high nibbles */
        vpand   %ymm5, %ymm6, %ymm6
        vpand   %ymm5, %ymm7, %ymm7

        vpshufb %ymm0, %ymm3, %ymm0
        vpshufb %ymm1, %ymm3, %ymm1
        vpshufb %ymm6, %ymm3, %ymm6
        vpshufb %ymm7, %ymm3, %ymm7

        vpaddb  %ymm1, %ymm0, %ymm0         /* per-byte popcounts */
        vpaddb  %ymm7, %ymm6, %ymm6

        vpsadbw %ymm4, %ymm0, %ymm0         /* sum 8 bytes -> qword */
        vpsadbw %ymm4, %ymm6, %ymm6

        vmovdqu %ymm0, (%rdx,%rax,8)
        vmovdqu %ymm6, 32(%rdx,%rax,8)

        addq    $8, %rax
        cmpq    %rcx, %rax
        jb      .Lloop8

.Lcheck4:
        movq    %rdi, %rcx
        andq    $-4, %rcx                   /* rcx = n & ~3 */
        cmpq    %rcx, %rax
        jae     .Lvec_done

.Lloop4:
        vmovdqu (%rsi,%rax,8), %ymm0
        vpsrlw  $4, %ymm0, %ymm1
        vpand   %ymm5, %ymm0, %ymm0
        vpand   %ymm5, %ymm1, %ymm1
        vpshufb %ymm0, %ymm3, %ymm0
        vpshufb %ymm1, %ymm3, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0
        vpsadbw %ymm4, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lvec_done:
        vzeroupper

.Lscalar_head:
        cmpq    %rdi, %rax
        jae     .Lret

        /* ---- scalar SWAR tail (at most 7 iterations) ---- */
.Lscalar:
        movq    (%rsi,%rax,8), %r8

        movq    %r8, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %r8                    /* pairs */

        movabsq $0x3333333333333333, %r10
        movq    %r8, %r9
        andq    %r10, %r8
        shrq    $2, %r9
        andq    %r10, %r9
        addq    %r9, %r8                    /* nibbles */

        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %r8                   /* bytes, each <= 8 */

        /* horizontal byte sum without multiply (no carries possible) */
        movq    %r8, %r9
        shrq    $8, %r9
        addq    %r9, %r8
        movq    %r8, %r9
        shrq    $16, %r9
        addq    %r9, %r8
        movq    %r8, %r9
        shrq    $32, %r9
        addq    %r9, %r8
        movzbl  %r8b, %r8d                  /* total in low byte */

        movq    %r8, (%rdx,%rax,8)

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lscalar

.Lret:
        ret
        .size popcount, .-popcount
        .section .note.GNU-stack,"",@progbits
