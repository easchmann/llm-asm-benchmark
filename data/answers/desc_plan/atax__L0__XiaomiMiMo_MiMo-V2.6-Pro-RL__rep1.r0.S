/*
 * atax — x86-64 assembly (GNU as, AT&T syntax, System V AMD64 ABI)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 *   y[j]    = 0.0;                                   j = 0..n-1
 *   tmp[i]  = sum_j A[i*n+j] * x[j];                 i = 0..m-1
 *   y[j]   += A[i*n+j] * tmp[i];                     j = 0..n-1
 *
 * A is m x n row-major.  m, n >= 1.
 * ISA used: SSE2 scalar doubles + AVX/AVX2 256-bit packed doubles
 * (no FMA, no x87, no AVX-512).  No function calls.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* argument home: rdi = m, rsi = n, rdx = A,
           rcx = x, r8 = y, r9 = tmp                              */
        movq    %rcx, %r12              /* r12 = x  (permanent)     */
        movq    %r8,  %r13              /* r13 = y  (permanent)     */
        movq    %r9,  %r14              /* r14 = tmp cursor (tmp[i])*/

        movq    %rsi, %r11
        shlq    $3,   %r11              /* r11 = 8*n = row stride   */
        movq    %rsi, %r9
        andq    $3,   %r9               /* r9  = n & 3 = leftovers  */

        /* ---------- Phase 0: y[0 .. n-1] = 0.0 ---------- */
        vxorpd  %ymm4, %ymm4, %ymm4     /* +0.0 in every lane       */
        movq    %r13, %r8               /* y cursor                 */
        movq    %rsi, %r10
        shrq    $2,   %r10              /* q = n >> 2               */
        testq   %r10, %r10
        je      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm4, (%r8)            /* store 4 doubles of 0.0   */
        addq    $32, %r8
        decq    %r10
        jne     .Lzero_vec
.Lzero_tail:
        cmpq    $2, %r9                 /* 2-wide store needed?     */
        jb      .Lzero_one
        vmovupd %xmm4, (%r8)            /* store 2 doubles of 0.0   */
        addq    $16, %r8
.Lzero_one:
        testq   $1, %r9                 /* 1 leftover element?      */
        je      .Lrow_test
        vmovsd  %xmm4, (%r8)            /* store 1 double 0.0       */
.Lrow_test:

        /* ---------- outer loop over rows i = 0 .. m-1 ---------- */
        testq   %rdi, %rdi
        je      .Ldone
.Lrow:
        movq    %rdx, %rax              /* A cursor = row i base    */
        movq    %r12, %rcx              /* x cursor = x[0]          */
        movq    %r13, %r8               /* y cursor = y[0]          */
        vxorpd  %xmm0, %xmm0, %xmm0     /* tmp[i] seed = 0.0        */

        /* ---- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j] ----
           scalar accumulation in increasing j with a single
           accumulator, exactly like the reference C expression.  */
        movq    %rsi, %r10
        shrq    $2,   %r10              /* q = n >> 2               */
        testq   %r10, %r10
        je      .Ldot_tail
.Ldot_vec:                              /* unrolled x4, order kept  */
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  8(%rax), %xmm1
        vmovsd  8(%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  16(%rax), %xmm1
        vmovsd  16(%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  24(%rax), %xmm1
        vmovsd  24(%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r10
        jne     .Ldot_vec
.Ldot_tail:
        movq    %r9, %r10               /* r = n & 3 leftovers      */
        testq   %r10, %r10
        je      .Ldot_done
.Ldot_tail_loop:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r10
        jne     .Ldot_tail_loop
.Ldot_done:
        vmovsd  %xmm0, (%r14)           /* tmp[i] = accum           */
        addq    $8, %r14

        /* ---- Phase 2: y[j] += A[i*n+j] * tmp[i] ---- */
        vbroadcastsd %xmm0, %ymm1       /* every lane = tmp[i]      */
        movq    %rdx, %rax              /* restart A row cursor     */
        movq    %rsi, %r10
        shrq    $2,   %r10              /* q = n >> 2               */
        testq   %r10, %r10
        je      .Lupd_tail
.Lupd_vec:
        vmovupd (%rax),  %ymm2          /* A[i*n+j .. j+3]          */
        vmovupd (%r8),   %ymm3          /* y[j .. j+3]              */
        vmulpd  %ymm1, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r10
        jne     .Lupd_vec
.Lupd_tail:
        cmpq    $2, %r9                 /* 2-wide tail?             */
        jb      .Lupd_one
        vmovupd (%rax), %xmm2
        vmovupd (%r8),  %xmm3
        vmulpd  %xmm1, %xmm2, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmovupd %xmm3, (%r8)
        addq    $16, %rax
        addq    $16, %r8
.Lupd_one:
        testq   $1, %r9                 /* one scalar element left? */
        je      .Lrow_next
        vmovsd  (%rax), %xmm2
        vmovsd  (%r8),  %xmm3
        vmulsd  %xmm1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
.Lrow_next:
        addq    %r11, %rdx              /* next row of A            */
        decq    %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
