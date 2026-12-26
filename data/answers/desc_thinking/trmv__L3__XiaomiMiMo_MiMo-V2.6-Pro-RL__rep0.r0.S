        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4

/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * System V AMD64: %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]      (L row-major, lower triangle incl. diag)
 *
 * Register usage:
 *   %rdi = n                      (constant)
 *   %rsi = pointer to current row of L
 *   %rdx = x base pointer         (constant)
 *   %rcx = pointer to current element of y
 *   %r10 = row stride in bytes = 8*n
 *   %r8  = m = i+1, number of terms of the current row
 *   %r9  = column index j
 *   %r11 = loop counter
 *   %rax = row index i
 *   %ymm0/%ymm1 = 256-bit accumulators, %xmm6 = scalar tail accumulator
 */
trmv:
        movq    %rdi, %r10
        shlq    $3, %r10              /* r10 = 8*n = row stride (bytes)      */
        xorl    %eax, %eax            /* i = 0                               */

.Lrow:
        leaq    1(%rax), %r8          /* m = i + 1 terms to use of this row  */
        xorl    %r9d, %r9d            /* j = 0                               */

        vxorpd  %ymm0, %ymm0, %ymm0   /* clear accumulators                  */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm6, %ymm6, %ymm6

        movq    %r8, %r11
        shrq    $3, %r11              /* number of full 8-element chunks     */
        testq   %r11, %r11
        jz      .Lvec4

        .p2align 4
.Lvec8:
        vmovupd (%rsi,%r9,8), %ymm2           /* L[i][j..j+3]                */
        vmovupd 32(%rsi,%r9,8), %ymm3         /* L[i][j+4..j+7]              */
        vmulpd  (%rdx,%r9,8), %ymm2, %ymm2    /* * x[j..j+3]                 */
        vmulpd  32(%rdx,%r9,8), %ymm3, %ymm3  /* * x[j+4..j+7]               */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %r9
        decq    %r11
        jnz     .Lvec8

.Lvec4:
        testq   $4, %r8               /* remaining 4-wide chunk?             */
        jz      .Lscalar
        vmovupd (%rsi,%r9,8), %ymm2
        vmulpd  (%rdx,%r9,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r9

.Lscalar:                             /* 0 .. 3 leftover terms               */
        cmpq    %r8, %r9
        jge     .Lreduce
        vmovsd  (%rsi,%r9,8), %xmm2
        vmulsd  (%rdx,%r9,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        incq    %r9
        jmp     .Lscalar

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0           /* fold the two accumulators   */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0           /* include scalar tail         */
        vhaddpd %xmm0, %xmm0, %xmm0           /* full horizontal sum         */
        vmovsd  %xmm0, (%rcx)                 /* y[i] = ...                  */

        addq    %r10, %rsi            /* advance to next row of L            */
        addq    $8, %rcx              /* advance to next element of y        */
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lrow

        vzeroupper                    /* avoid AVX/SSE transition penalties  */
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
