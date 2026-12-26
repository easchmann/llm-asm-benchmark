/*
 * atax(long m, long n, const double *A, const double *x,
 *      double *y, double *tmp)
 *
 *   y = A^T * (A * x)
 *
 *   A   : m x n matrix, row-major (element (i,j) is A[i*n + j])
 *   x   : length n
 *   y   : length n, written only (incoming contents are undefined)
 *   tmp : length m, scratch (holds the intermediate vector A*x)
 *
 * System V AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Two passes, each sweeping A row-by-row (contiguous, unit stride):
 *
 *   Pass 1:  tmp[i] = sum_j A[i,j] * x[j]          i = 0..m-1
 *   Pass 2:  y = 0;  for i = 0..m-1: y[j] += A[i,j] * tmp[i]
 *
 * Inner loops use 4-wide (AVX, 256-bit), then 2-wide (packed double), then
 * scalar phases, so exactly n elements are touched and nothing past the end
 * of an array is ever read or written.  All data accesses are unaligned.
 *
 * Uses only SSE2 / AVX / AVX2.  No AVX-512, no FMA, no calls.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        cld
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* callee-saved copies of the persistent values */
        movq    %rdx, %r12              /* A   base */
        movq    %rcx, %r13              /* x   base */
        movq    %r8,  %r14              /* y   base */
        movq    %r9,  %r15              /* tmp base */
        movq    %rsi, %rbx              /* n        */
        movq    %rdi, %r8               /* m        */

        /* ============================================================
         * Pass 1:  tmp[i] = dot(row i of A, x)
         * ============================================================ */
        movq    %r12, %r11              /* moving A   pointer */
        movq    %r15, %rdx              /* moving tmp pointer */
        movq    %r8,  %rcx              /* row countdown = m  */

.Lp1_row:
        movq    %r13, %r10              /* moving x pointer   */
        movq    %rbx, %rsi              /* element countdown  */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator */

        cmpq    $4, %rsi
        jb      .Lp1_reduce

.Lp1_vec4:                              /* 4 doubles per iteration */
        vmovupd (%r11), %ymm1
        vmovupd (%r10), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1     /* ymm1 = A4 * x4 */
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lp1_vec4

.Lp1_reduce:                            /* horizontal sum of the accumulator */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = {p2, p3}          */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = {p0+p2, p1+p3}    */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 lane0 = p1+p3       */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 lane0 = total       */

        cmpq    $2, %rsi                /* 2-element remainder      */
        jb      .Lp1_tail1
        vmovupd (%r11), %xmm1
        vmovupd (%r10), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* += product of element 0  */
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     /* += product of element 1  */
        addq    $16, %r11
        addq    $16, %r10
        subq    $2, %rsi

.Lp1_tail1:                             /* 1-element remainder      */
        testq   %rsi, %rsi
        jz      .Lp1_store
        vmovsd  (%r11), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %r10

.Lp1_store:
        vmovsd  %xmm0, (%rdx)           /* tmp[i] = total           */
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lp1_row

        /* ============================================================
         * Zero the output vector y[0..n-1]
         * ============================================================ */
        xorl    %eax, %eax
        movq    %r14, %rdi
        movq    %rbx, %rcx
        rep     stosq                   /* n qwords = n doubles      */

        /* ============================================================
         * Pass 2:  y += A[i] * tmp[i]   for i = 0..m-1
         * ============================================================ */
        movq    %r12, %r11              /* moving A   pointer */
        movq    %r15, %rdx              /* moving tmp pointer */
        movq    %r8,  %rcx              /* row countdown = m  */

.Lp2_row:
        vbroadcastsd (%rdx), %ymm3      /* splat tmp[i] into 4 lanes */
        movq    %r14, %r10              /* moving y pointer          */
        movq    %rbx, %rsi              /* element countdown         */

        cmpq    $4, %rsi
        jb      .Lp2_rest

.Lp2_vec4:                              /* 4 doubles per iteration */
        vmovupd (%r11), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1     /* A4 * tmp[i]       */
        vmovupd (%r10), %ymm0           /* current y4        */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lp2_vec4

.Lp2_rest:                              /* 2-element remainder       */
        cmpq    $2, %rsi
        jb      .Lp2_tail1
        vmovddup %xmm3, %xmm4           /* 2-lane splat of tmp[i]    */
        vmovupd (%r11), %xmm1
        vmulpd  %xmm4, %xmm1, %xmm1
        vmovupd (%r10), %xmm0
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r10)
        addq    $16, %r11
        addq    $16, %r10
        subq    $2, %rsi

.Lp2_tail1:                             /* 1-element remainder       */
        testq   %rsi, %rsi
        jz      .Lp2_next
        vmovsd  (%rdx), %xmm2           /* tmp[i]            */
        vmovsd  (%r11), %xmm1           /* A[i,j]            */
        vmulsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r10), %xmm0           /* y[j]              */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r11
        addq    $8, %r10

.Lp2_next:
        addq    $8, %rdx                /* next tmp element          */
        decq    %rcx
        jnz     .Lp2_row

        /* ============================================================ */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax
