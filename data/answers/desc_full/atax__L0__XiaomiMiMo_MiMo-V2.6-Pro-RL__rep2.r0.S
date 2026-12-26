/*
 * atax :  y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 ABI:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
 *
 * A is m x n row-major, i.e. A[i][j] == A[i*n + j].
 *
 * Each row of A is walked twice: once to compute the dot product
 * tmp[i] = sum_j A[i][j]*x[j], and once to add the outer-product
 * contribution y[j] += A[i][j]*tmp[i].
 *
 * Vector work uses 256-bit AVX/AVX2 registers (4 doubles each),
 * unrolled x2 (8 doubles / iteration) with two independent
 * accumulators; remainders are handled with 4-wide and scalar loops.
 * Aliasing is not an issue (the arrays never overlap).
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function

atax:
        /* ============ y[j] = 0.0, j = 0 .. n-1 ============ */
        vpxor   %ymm0, %ymm0, %ymm0           /* zero vector          */
        movq    %r8,  %rax                    /* p   = y             */
        movq    %rsi, %r10                    /* cnt = n             */
        cmpq    $4, %r10
        jb      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lzero_vec
.Lzero_tail:
        testq   %r10, %r10
        jz      .Lzero_done
.Lzero_scalar:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %r10
        jnz     .Lzero_scalar
.Lzero_done:

        /* ============ loop over the rows of A ============ */
.Lrow_loop:
        testq   %rdi, %rdi
        jz      .Ldone

        /* -------- tmp[i] = sum_j A[i][j] * x[j] -------- */
        vpxor   %ymm3, %ymm3, %ymm3           /* vector acc 0        */
        vpxor   %ymm4, %ymm4, %ymm4           /* vector acc 1        */
        vpxor   %xmm7, %xmm7, %xmm7           /* scalar tail acc     */

        movq    %rdx, %rax                    /* aptr = A + i*n      */
        movq    %rcx, %r10                    /* xptr = x            */
        movq    %rsi, %r11                    /* cnt  = n            */

        cmpq    $8, %r11
        jb      .Ldot_lt8
.Ldot8:
        vmovupd (%rax),     %ymm0
        vmovupd 32(%rax),   %ymm1
        vmulpd  (%r10),     %ymm0, %ymm0
        vmulpd  32(%r10),   %ymm1, %ymm1
        vaddpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $64, %rax
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Ldot8

.Ldot_lt8:
        cmpq    $4, %r11
        jb      .Ldot_scalar
.Ldot4:
        vmovupd (%rax), %ymm0
        vmulpd  (%r10), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Ldot4

.Ldot_scalar:
        testq   %r11, %r11
        jz      .Ldot_done
.Ldot_s_loop:
        vmovsd  (%rax), %xmm0
        vmulsd  (%r10), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .Ldot_s_loop

.Ldot_done:
        /* horizontal reduction of both vector accumulators, then + tail */
        vaddpd          %ymm4, %ymm3, %ymm3   /* 4 lane-pairs         */
        vextractf128    $1, %ymm3, %xmm4
        vaddpd          %xmm4, %xmm3, %xmm3   /* 2 doubles            */
        vpermilpd       $1, %xmm3, %xmm4
        vaddsd          %xmm4, %xmm3, %xmm3   /* 1 double             */
        vaddsd          %xmm7, %xmm3, %xmm3   /* + scalar remainder   */

        vmovsd          %xmm3, (%r9)          /* tmp[i] = sum         */
        vbroadcastsd    (%r9), %ymm2          /* s = tmp[i] in 4 lanes*/

        /* -------- y[j] += A[i][j] * s  -------- */
        movq    %rdx, %rax                    /* aptr = A + i*n       */
        movq    %r8,  %r10                    /* yptr = y             */
        movq    %rsi, %r11                    /* cnt  = n             */

        cmpq    $8, %r11
        jb      .Laxpy_lt8
.Laxpy8:
        vmovupd (%rax),     %ymm0
        vmovupd 32(%rax),   %ymm1
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r10),     %ymm0, %ymm0
        vaddpd  32(%r10),   %ymm1, %ymm1
        vmovupd %ymm0,  (%r10)
        vmovupd %ymm1,  32(%r10)
        addq    $64, %rax
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Laxpy8

.Laxpy_lt8:
        cmpq    $4, %r11
        jb      .Laxpy_scalar
.Laxpy4:
        vmovupd (%rax), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  (%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Laxpy4

.Laxpy_scalar:
        testq   %r11, %r11
        jz      .Laxpy_done
.Laxpy_s_loop:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vaddsd  (%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .Laxpy_s_loop

.Laxpy_done:
        /* advance to the next row: A += n, tmp++ */
        leaq    (%rdx, %rsi, 8), %rdx
        addq    $8, %r9
        decq    %rdi
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
