/* gemver: x86-64 / AVX2, System V ABI
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Register/argument mapping on entry:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   stack: w, x, y, z
 *
 * The floating point operation order of the reference code is preserved
 * exactly (no FMA, no reassociation of the reductions):
 *   - loop 1 and loop 3 are element-wise, vectorized directly
 *   - loop 2 has its loops interchanged; for a fixed i the accumulation
 *     over j still runs in increasing j order
 *   - loop 4 keeps each row's reduction sequential in j; four rows are
 *     processed simultaneously in the four lanes of a ymm accumulator
 *     (4x4 register transpose of the loaded A tiles)
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack args: ret at 48(%rsp) */
        movq    56(%rsp), %r10          /* w */
        movq    64(%rsp), %r11          /* x */
        movq    72(%rsp), %rbx          /* y */
        movq    80(%rsp), %rbp          /* z */

        vbroadcastsd %xmm0, %ymm14      /* alpha broadcast */
        vbroadcastsd %xmm1, %ymm15      /* beta  broadcast */

        movq    %rdi, %r15
        shlq    $3, %r15                /* r15 = n*8 (row stride in bytes) */

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 */

/* ------------------------------------------------------------------ *
 * loop 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
        xorq    %r12, %r12              /* i = 0 */
        movq    %rsi, %r13              /* row = A */
.L1_outer:
        vbroadcastsd (%rdx,%r12,8), %ymm2       /* u1[i] */
        vbroadcastsd (%r8,%r12,8), %ymm3        /* u2[i] */
        xorq    %r14, %r14                      /* j = 0 */
.L1_j4:
        cmpq    %rax, %r14
        jge     .L1_jtail
        vmovupd (%r13,%r14,8), %ymm4            /* A[i][j..j+3] */
        vmovupd (%rcx,%r14,8), %ymm5            /* v1[j..] */
        vmovupd (%r9,%r14,8), %ymm6             /* v2[j..] */
        vmulpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .L1_j4
.L1_jtail:
        cmpq    %rdi, %r14
        jge     .L1_jdone
        vmovsd  (%r13,%r14,8), %xmm4
        vmovsd  (%rcx,%r14,8), %xmm5
        vmovsd  (%r9,%r14,8), %xmm6
        vmulsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%r14,8)
        incq    %r14
        jmp     .L1_jtail
.L1_jdone:
        addq    %r15, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L1_outer

/* ------------------------------------------------------------------ *
 * loop 2:  x[i] += beta * A[j][i] * y[j]     (loops interchanged)
 * ------------------------------------------------------------------ */
        xorq    %r12, %r12              /* j = 0 */
        movq    %rsi, %r13              /* row = A */
.L2_outer:
        vbroadcastsd (%rbx,%r12,8), %ymm3       /* y[j] */
        xorq    %r14, %r14                      /* i = 0 */
.L2_i4:
        cmpq    %rax, %r14
        jge     .L2_itail
        vmovupd (%r13,%r14,8), %ymm4            /* A[j][i..i+3] */
        vmulpd  %ymm15, %ymm4, %ymm4            /* beta*A */
        vmulpd  %ymm3, %ymm4, %ymm4             /* *y[j] */
        vmovupd (%r11,%r14,8), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r11,%r14,8)
        addq    $4, %r14
        jmp     .L2_i4
.L2_itail:
        cmpq    %rdi, %r14
        jge     .L2_idone
        vmovsd  (%r13,%r14,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  (%r11,%r14,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11,%r14,8)
        incq    %r14
        jmp     .L2_itail
.L2_idone:
        addq    %r15, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L2_outer

/* ------------------------------------------------------------------ *
 * loop 3:  x[i] += z[i]
 * ------------------------------------------------------------------ */
        xorq    %r14, %r14
.L3_4:
        cmpq    %rax, %r14
        jge     .L3_tail
        vmovupd (%r11,%r14,8), %ymm4
        vmovupd (%rbp,%r14,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%r14,8)
        addq    $4, %r14
        jmp     .L3_4
.L3_tail:
        cmpq    %rdi, %r14
        jge     .L4_start
        vmovsd  (%r11,%r14,8), %xmm4
        vmovsd  (%rbp,%r14,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%r14,8)
        incq    %r14
        jmp     .L3_tail

/* ------------------------------------------------------------------ *
 * loop 4:  w[i] += alpha * A[i][j] * x[j]
 *          four rows at a time, lane k of the accumulator holds row i+k
 * ------------------------------------------------------------------ */
.L4_start:
        xorq    %r12, %r12              /* i = 0 */
        movq    %rsi, %r13              /* p0 = A */
.L4_outer4:
        cmpq    %rax, %r12
        jge     .L4_rowtail
        leaq    (%r13,%r15,1), %rdx     /* p1 */
        leaq    (%r13,%r15,2), %rcx     /* p2 */
        leaq    (%rdx,%r15,2), %r8      /* p3 */
        vmovupd (%r10,%r12,8), %ymm12   /* acc = w[i..i+3] */
        xorq    %r14, %r14              /* j = 0 */
.L4_j4:
        cmpq    %rax, %r14
        jge     .L4_jtail
        vmovupd (%r13,%r14,8), %ymm2            /* row i+0, j..j+3 */
        vmovupd (%rdx,%r14,8), %ymm3            /* row i+1 */
        vmovupd (%rcx,%r14,8), %ymm4            /* row i+2 */
        vmovupd (%r8,%r14,8), %ymm5             /* row i+3 */
        /* 4x4 transpose -> ymm2..ymm5 become columns j..j+3 */
        vunpcklpd %ymm3, %ymm2, %ymm6
        vunpckhpd %ymm3, %ymm2, %ymm7
        vunpcklpd %ymm5, %ymm4, %ymm8
        vunpckhpd %ymm5, %ymm4, %ymm9
        vperm2f128 $0x20, %ymm8, %ymm6, %ymm2   /* col j+0 */
        vperm2f128 $0x20, %ymm9, %ymm7, %ymm3   /* col j+1 */
        vperm2f128 $0x31, %ymm8, %ymm6, %ymm4   /* col j+2 */
        vperm2f128 $0x31, %ymm9, %ymm7, %ymm5   /* col j+3 */

        vmulpd  %ymm14, %ymm2, %ymm10
        vbroadcastsd (%r11,%r14,8), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm12, %ymm12

        vmulpd  %ymm14, %ymm3, %ymm10
        vbroadcastsd 8(%r11,%r14,8), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm12, %ymm12

        vmulpd  %ymm14, %ymm4, %ymm10
        vbroadcastsd 16(%r11,%r14,8), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm12, %ymm12

        vmulpd  %ymm14, %ymm5, %ymm10
        vbroadcastsd 24(%r11,%r14,8), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm12, %ymm12

        addq    $4, %r14
        jmp     .L4_j4
.L4_jtail:
        cmpq    %rdi, %r14
        jge     .L4_jdone
        vmovsd  (%r13,%r14,8), %xmm10
        vmovhpd (%rdx,%r14,8), %xmm10, %xmm10
        vmovsd  (%rcx,%r14,8), %xmm11
        vmovhpd (%r8,%r14,8), %xmm11, %xmm11
        vinsertf128 $1, %xmm11, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vbroadcastsd (%r11,%r14,8), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm12, %ymm12
        incq    %r14
        jmp     .L4_jtail
.L4_jdone:
        vmovupd %ymm12, (%r10,%r12,8)
        addq    $4, %r12
        leaq    (%r13,%r15,4), %r13
        jmp     .L4_outer4

/* remaining (n mod 4) rows, scalar */
.L4_rowtail:
        cmpq    %rdi, %r12
        jge     .L4_done
        vmovsd  (%r10,%r12,8), %xmm12           /* w[i] */
        xorq    %r14, %r14
.L4_rt_j:
        cmpq    %rdi, %r14
        jge     .L4_rt_done
        vmovsd  (%r13,%r14,8), %xmm10
        vmulsd  %xmm0, %xmm10, %xmm10           /* alpha*A[i][j] */
        vmovsd  (%r11,%r14,8), %xmm11
        vmulsd  %xmm11, %xmm10, %xmm10          /* *x[j] */
        vaddsd  %xmm10, %xmm12, %xmm12
        incq    %r14
        jmp     .L4_rt_j
.L4_rt_done:
        vmovsd  %xmm12, (%r10,%r12,8)
        incq    %r12
        addq    %r15, %r13
        jmp     .L4_rowtail

.L4_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
