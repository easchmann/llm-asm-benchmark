/*
 * bicg - BiCG kernel (PolyBench style)
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m matrix, row-major, element (i,j) = A[i*m + j]
 *   s, p : arrays of m doubles          (s is written only)
 *   q, r : arrays of n doubles          (q is written only)
 *
 * Computes:
 *   s[i] = 0                        (i = 0..m-1)
 *   q[i] = 0
 *   q[i] = sum_j A[i][j] * p[j]
 *   s[j] = sum_i r[i] * A[i][j]
 *
 * System V AMD64 ABI, AT&T syntax, GNU assembler.
 * Uses SSE2 / AVX / AVX2 only (no FMA, no AVX-512). Calls nothing.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /* ---- save callee-saved registers ---- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- gather arguments ----
         * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
         * 7th arg (r) is on the stack at entry 8(%rsp); after 5 pushes
         * it lives at 48(%rsp).
         */
        movq    %rdi, %r12              /* r12 = m                     */
        movq    %rsi, %r13              /* r13 = n                     */
        movq    %rdx, %r14              /* r14 = running A row pointer */
        movq    %rcx, %r15              /* r15 = s (base)              */
        movq    %r8,  %rbx              /* rbx = q (running)           */
        movq    %r9,  %r10              /* r10 = p (base)              */
        movq    48(%rsp), %r11          /* r11 = r (running)           */

        /* =========================================================
         *  s[i] = 0.0  for i = 0 .. m-1
         * ========================================================= */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0 (4 doubles)      */
        movq    %r15, %rdx              /* write pointer               */
        movq    %r12, %rax
        shrq    $2, %rax                /* m / 4                       */
        testq   %rax, %rax
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        decq    %rax
        jnz     .Lzero_vec
.Lzero_tail:
        movq    %r12, %rax
        andq    $3, %rax                /* m % 4                       */
        jz      .Lrows
.Lzero_scalar:
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lzero_scalar

        /* =========================================================
         *  row loop:  for i = 0 .. n-1
         *    q[i] = sum_j A[i][j]*p[j]
         *    s[j] += r[i]*A[i][j]
         * ========================================================= */
.Lrows:
        .p2align 4
.Lrow:
        vbroadcastsd (%r11), %ymm6      /* ymm6 = r[i] broadcast       */

        movq    %r14, %rdx              /* ptr to A[i][0]              */
        movq    %r10, %rdi              /* ptr to p[0]                 */
        movq    %r15, %r8               /* ptr to s[0]                 */

        vpxor   %ymm0, %ymm0, %ymm0     /* q accumulators              */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2

        movq    %r12, %rax
        shrq    $3, %rax                /* (m / 8) chunks of 8 doubles */
        testq   %rax, %rax
        jz      .Lrow_vec4

        .p2align 4
.Lrow_vec8:                             /* 8 elements per iteration    */
        /* first 4 */
        vmovupd (%rdx), %ymm3           /* A[i][j..j+3]                */
        vmulpd  %ymm3, %ymm6, %ymm5     /* r[i] * A                    */
        vaddpd  (%r8), %ymm5, %ymm5     /* + s[j]                      */
        vmovupd %ymm5, (%r8)            /* s[j] = ...                  */
        vmulpd  (%rdi), %ymm3, %ymm3    /* A * p                       */
        vaddpd  %ymm3, %ymm0, %ymm0     /* q acc 0                     */

        /* next 4 */
        vmovupd 32(%rdx), %ymm4
        vmulpd  %ymm4, %ymm6, %ymm5
        vaddpd  32(%r8), %ymm5, %ymm5
        vmovupd %ymm5, 32(%r8)
        vmulpd  32(%rdi), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1     /* q acc 1                     */

        addq    $64, %rdx
        addq    $64, %rdi
        addq    $64, %r8
        decq    %rax
        jnz     .Lrow_vec8

.Lrow_vec4:
        testq   $4, %r12                /* 4 elements left? (m & 4)    */
        jz      .Lrow_scalar
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm6, %ymm5
        vaddpd  (%r8), %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        vmulpd  (%rdi), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2     /* q acc 2                     */
        addq    $32, %rdx
        addq    $32, %rdi
        addq    $32, %r8

.Lrow_scalar:                           /* up to 3 elements left       */
        movq    %r12, %rax
        andq    $3, %rax
        jz      .Lrow_end
.Lrow_scalar_loop:
        vmovsd  (%rdx), %xmm3           /* A[i][j]                     */
        vmulsd  %xmm3, %xmm6, %xmm5     /* r[i] * A                    */
        vaddsd  (%r8), %xmm5, %xmm5     /* + s[j]                      */
        vmovsd  %xmm5, (%r8)
        vmulsd  (%rdi), %xmm3, %xmm4    /* A * p                       */
        vaddsd  %xmm4, %xmm2, %xmm2     /* q acc (lane 0)              */
        addq    $8, %rdx
        addq    $8, %rdi
        addq    $8, %r8
        decq    %rax
        jnz     .Lrow_scalar_loop

.Lrow_end:
        /* ---- horizontal reduction of the q accumulator into q[i] ---- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0     /* 4 partial sums in ymm0      */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 partial sums              */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1[0] = xmm0[1]           */
        vaddsd  %xmm1, %xmm0, %xmm0     /* full sum                    */
        vmovsd  %xmm0, (%rbx)           /* q[i] = sum                  */

        /* ---- next row ---- */
        leaq    (%r14, %r12, 8), %r14   /* A row pointer += m*8        */
        addq    $8, %r11                /* r[i] -> r[i+1]              */
        addq    $8, %rbx                /* q[i] -> q[i+1]              */
        decq    %r13
        jnz     .Lrow

        /* ---- restore and return ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
