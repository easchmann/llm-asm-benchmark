/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * System V AMD64 calling convention
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * A is stored row-major (n rows, m columns).
 *
 *   for i in [0,m): s[i] = 0
 *   for i in [0,n):
 *       q[i] = 0
 *       for j in [0,m):
 *           s[j]  = s[j] + r[i]*A[i*m+j]
 *           q[i]  = q[i] + A[i*m+j]*p[j]
 *
 * Implementation notes
 *   - inner loop is vectorised over j with AVX (256-bit) packed doubles,
 *     8 elements per iteration, unrolled twice;
 *   - q[i] is accumulated in two 4-lane vectors (plus a scalar remainder
 *     accumulator for m mod 8) and reduced horizontally once per row;
 *   - s[] is updated in order of increasing i, so the summation order for
 *     s is identical to the scalar reference;
 *   - only AVX1 instructions are used (all of them are legal under AVX2);
 *   - no calls, no AVX-512, no assumption on the runtime sizes.
 *
 * Register usage (volatile + one callee-saved):
 *   rdi = m (constant)          rsi = row counter (n)
 *   rdx = running A pointer     rcx = s base
 *   r8  = running q pointer     r9  = p base
 *   rax = running r pointer     rbx = running p pointer (saved/restored)
 *   r10 = element counter       r11 = running s pointer
 *   ymm14 = r[i] broadcast
 *   ymm0/ymm1 = q accumulators, ymm2/lane0 = scalar q remainder
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        movq    16(%rsp), %rax              /* r */

        /* ----------------------------------------------------------
         * s[0 .. m) = 0.0
         * ---------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %r11                  /* running s pointer */
        movq    %rdi, %r10                  /* element count */
        cmpq    $4, %r10
        jl      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Lzero_vec
.Lzero_tail:
        testq   %r10, %r10
        jz      .Lrow_loop
.Lzero_scalar:
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        decq    %r10
        jnz     .Lzero_scalar

        /* ----------------------------------------------------------
         * Row loop
         * ---------------------------------------------------------- */
        .p2align 4
.Lrow_loop:
        vbroadcastsd (%rax), %ymm14         /* ymm14 = r[i] broadcast */

        vxorpd  %ymm0, %ymm0, %ymm0         /* q accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %xmm2, %xmm2         /* scalar q remainder */

        movq    %rdi, %r10                  /* j counter = m */
        movq    %r9, %rbx                   /* p running pointer */
        movq    %rcx, %r11                  /* s running pointer */

        cmpq    $8, %r10
        jl      .Ltail

        .p2align 4
.Lvec8:                                     /* 8 columns per iteration */
        vmovupd (%rdx), %ymm3               /* Ai[j .. j+3]   */
        vmovupd 32(%rdx), %ymm4             /* Ai[j+4 .. j+7] */
        vmovupd (%rbx), %ymm5               /* p[j .. j+3]    */
        vmovupd 32(%rbx), %ymm6             /* p[j+4 .. j+7]  */

        /* q[i] += A[i][j] * p[j]  (two 4-lane accumulators) */
        vmulpd  %ymm3, %ymm5, %ymm7
        vmulpd  %ymm4, %ymm6, %ymm8
        vaddpd  %ymm7, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm1, %ymm1

        /* s[j] += r[i] * A[i][j] */
        vmulpd  %ymm3, %ymm14, %ymm7
        vmulpd  %ymm4, %ymm14, %ymm8
        vaddpd  (%r11), %ymm7, %ymm7
        vaddpd  32(%r11), %ymm8, %ymm8
        vmovupd %ymm7, (%r11)
        vmovupd %ymm8, 32(%r11)

        addq    $64, %rdx
        addq    $64, %rbx
        addq    $64, %r11
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Lvec8

        /* ----------------------------------------------------------
         * scalar remainder: 0 <= r10 < 8
         * ---------------------------------------------------------- */
.Ltail:
        testq   %r10, %r10
        jz      .Lreduce
.Ltail_loop:
        vmovsd  (%rdx), %xmm3               /* A[i][j] */
        vmovsd  (%rbx), %xmm4               /* p[j]    */
        vmulsd  %xmm3, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2         /* q remainder */
        vmulsd  %xmm3, %xmm14, %xmm5
        vaddsd  (%r11), %xmm5, %xmm6
        vmovsd  %xmm6, (%r11)              /* s[j] */

        addq    $8, %rdx
        addq    $8, %rbx
        addq    $8, %r11
        decq    %r10
        jnz     .Ltail_loop

        /* ----------------------------------------------------------
         * horizontal reduction, store q[i] = 0 + 0|
         * ---------------------------------------------------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0         /* 4 lanes  */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         /* [a0+a2, a1+a3] */
        vpermilpd $1, %xmm0, %xmm1          /* swap halves    */
        vaddsd  %xmm1, %xmm0, %xmm0         /* full sum   */
        vaddsd  %xmm2, %xmm0, %xmm0         /* + remainder */
        vmovsd  %xmm0, (%r8)               /* q[i] */

        addq    $8, %r8
        addq    $8, %rax
        decq    %rsi
        jnz     .Lrow_loop

        vzeroupper
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
