/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Scalar SSE2 implementation. No calls are made.
 *
 * Register use (callee-saved, pushed in prologue):
 *   rbx = remaining cell count
 *   r12 = q pointer for cell i-2 (q + 56*i)
 *   r13 = flat pointer for cell i (flat + 8*i)
 *   r14 = qm pointer for cell i (qm + 56*i)
 *   r15 = qp pointer for cell i (qp + 56*i)
 *   rax = 8*v, variable index in bytes (0..48)
 */

        .section .rodata
        .p2align 4
.Lc13_12:  .double 1.0833333333333333     /* 13/12 */
.Lc025:    .double 0.25                   /* 1/4   */
.Lthird:   .double 0.3333333333333333     /* 1/3   */
.Lc1_6:    .double 0.16666666666666666    /* 1/6   */
.Lc5_6:    .double 0.8333333333333334     /* 5/6   */
.Lc7_6:    .double 1.1666666666666667     /* 7/6   */
.Lc11_6:   .double 1.8333333333333333     /* 11/6  */
.Leps:     .double 1e-36
.Lone:     .double 1.0
.Lgp1:     .double 0.1
.Lgp2:     .double 0.6
.Lgp3:     .double 0.3
.Lgm1:     .double 0.3
.Lgm2:     .double 0.6
.Lgm3:     .double 0.1

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp
        movsd   %xmm0, 0(%rsp)            /* smalldens */
        movsd   %xmm1, 8(%rsp)            /* smallpres */

        movq    %rdi, %rbx
        movq    %rsi, %r12
        movq    %rdx, %r13
        movq    %rcx, %r14
        movq    %r8,  %r15

.Lcell:
        xorl    %eax, %eax                /* v = 0 */

.Lvar:
        /* a = q_{i-2}, b = q_{i-1}, c = q_i, d = q_{i+1}, e = q_{i+2} */
        movsd   0(%r12,%rax), %xmm0       /* a */
        movsd   56(%r12,%rax), %xmm1      /* b */
        movsd   112(%r12,%rax), %xmm2     /* c */
        movsd   168(%r12,%rax), %xmm3     /* d */
        movsd   224(%r12,%rax), %xmm4     /* e */

        /* ---- beta1 -> xmm6 ---- */
        /* t1 = a - 2b + c -> xmm6 */
        movsd   %xmm1, %xmm5
        addsd   %xmm1, %xmm5              /* 2b */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6              /* a - 2b */
        addsd   %xmm2, %xmm6              /* t1 */
        /* t2 = a - 4b + 3c -> xmm5 */
        movsd   %xmm1, %xmm7
        addsd   %xmm1, %xmm7              /* 2b */
        addsd   %xmm7, %xmm7              /* 4b */
        movsd   %xmm0, %xmm5
        subsd   %xmm7, %xmm5              /* a - 4b */
        movsd   %xmm2, %xmm8
        addsd   %xmm2, %xmm8              /* 2c */
        addsd   %xmm2, %xmm8              /* 3c */
        addsd   %xmm8, %xmm5              /* t2 */
        mulsd   %xmm6, %xmm6
        mulsd   .Lc13_12(%rip), %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   .Lc025(%rip), %xmm5
        addsd   %xmm5, %xmm6              /* beta1 */

        /* ---- beta2 -> xmm7 ---- */
        movsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2c */
        movsd   %xmm1, %xmm7
        subsd   %xmm5, %xmm7              /* b - 2c */
        addsd   %xmm3, %xmm7              /* s1 = b - 2c + d */
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5              /* s2 = b - d */
        mulsd   %xmm7, %xmm7
        mulsd   .Lc13_12(%rip), %xmm7
        mulsd   %xmm5, %xmm5
        mulsd   .Lc025(%rip), %xmm5
        addsd   %xmm5, %xmm7              /* beta2 */

        /* ---- beta3 -> xmm8 ---- */
        movsd   %xmm3, %xmm5
        addsd   %xmm3, %xmm5              /* 2d */
        movsd   %xmm2, %xmm8
        subsd   %xmm5, %xmm8              /* c - 2d */
        addsd   %xmm4, %xmm8              /* r1 = c - 2d + e */
        addsd   %xmm5, %xmm5              /* 4d */
        movsd   %xmm2, %xmm9
        addsd   %xmm2, %xmm9              /* 2c */
        addsd   %xmm2, %xmm9              /* 3c */
        subsd   %xmm5, %xmm9              /* 3c - 4d */
        addsd   %xmm4, %xmm9              /* r2 = 3c - 4d + e */
        mulsd   %xmm8, %xmm8
        mulsd   .Lc13_12(%rip), %xmm8
        mulsd   %xmm9, %xmm9
        mulsd   .Lc025(%rip), %xmm9
        addsd   %xmm9, %xmm8              /* beta3 */

        /* ---- tau5 = |beta1 - beta3| -> xmm9 ---- */
        movsd   %xmm6, %xmm9
        subsd   %xmm8, %xmm9              /* b1 - b3 */
        movsd   %xmm8, %xmm10
        subsd   %xmm6, %xmm10             /* b3 - b1 */
        maxsd   %xmm10, %xmm9             /* tau5 */

        /* ---- w_k = 1 + tau5/(beta_k + eps) -> xmm11, xmm12, xmm13 ---- */
        movsd   %xmm6, %xmm10
        addsd   .Leps(%rip), %xmm10
        movsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .Lone(%rip), %xmm11       /* w1 */

        movsd   %xmm7, %xmm10
        addsd   .Leps(%rip), %xmm10
        movsd   %xmm9, %xmm12
        divsd   %xmm10, %xmm12
        addsd   .Lone(%rip), %xmm12       /* w2 */

        movsd   %xmm8, %xmm10
        addsd   .Leps(%rip), %xmm10
        movsd   %xmm9, %xmm13
        divsd   %xmm10, %xmm13
        addsd   .Lone(%rip), %xmm13       /* w3 */

        /* ---- plus side: G+_k = gp_k * w_k, S+ = sum G+_k ---- */
        movsd   %xmm11, %xmm14
        mulsd   .Lgp1(%rip), %xmm14       /* G+1 */
        movsd   %xmm12, %xmm15
        mulsd   .Lgp2(%rip), %xmm15       /* G+2 */
        movsd   %xmm13, %xmm0
        mulsd   .Lgp3(%rip), %xmm0        /* G+3 */
        movsd   %xmm14, %xmm1
        addsd   %xmm15, %xmm1
        addsd   %xmm0, %xmm1              /* S+ */
        xorpd   %xmm2, %xmm2              /* Q+ = sum G+_k P_k */

        /* P1 = a/3 - 7b/6 + 11c/6 */
        movsd   0(%r12,%rax), %xmm3
        mulsd   .Lthird(%rip), %xmm3
        movsd   56(%r12,%rax), %xmm4
        mulsd   .Lc7_6(%rip), %xmm4
        subsd   %xmm4, %xmm3
        movsd   112(%r12,%rax), %xmm4
        mulsd   .Lc11_6(%rip), %xmm4
        addsd   %xmm4, %xmm3
        mulsd   %xmm14, %xmm3
        addsd   %xmm3, %xmm2

        /* P2 = -b/6 + 5c/6 + d/3 */
        movsd   56(%r12,%rax), %xmm3
        mulsd   .Lc1_6(%rip), %xmm3
        movsd   112(%r12,%rax), %xmm4
        mulsd   .Lc5_6(%rip), %xmm4
        subsd   %xmm3, %xmm4              /* 5c/6 - b/6 */
        movsd   168(%r12,%rax), %xmm3
        mulsd   .Lthird(%rip), %xmm3
        addsd   %xmm4, %xmm3              /* P2 */
        mulsd   %xmm15, %xmm3
        addsd   %xmm3, %xmm2

        /* P3 = c/3 + 5d/6 - e/6 */
        movsd   112(%r12,%rax), %xmm3
        mulsd   .Lthird(%rip), %xmm3
        movsd   168(%r12,%rax), %xmm4
        mulsd   .Lc5_6(%rip), %xmm4
        addsd   %xmm4, %xmm3
        movsd   224(%r12,%rax), %xmm4
        mulsd   .Lc1_6(%rip), %xmm4
        subsd   %xmm4, %xmm3              /* P3 */
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2

        divsd   %xmm1, %xmm2              /* sum omega+_k P_k */

        /* f, (1-f), c */
        movsd   (%r13), %xmm3             /* f */
        movsd   .Lone(%rip), %xmm4
        subsd   %xmm3, %xmm4              /* 1 - f */
        movsd   112(%r12,%rax), %xmm5     /* c = q_i */
        mulsd   %xmm5, %xmm4              /* (1-f) c */
        mulsd   %xmm3, %xmm2              /* f * sum */
        addsd   %xmm4, %xmm2              /* u+ */

        /* ---- minus side: G-_k = gm_k * w_k, S- = sum G-_k ---- */
        movsd   %xmm11, %xmm14
        mulsd   .Lgm1(%rip), %xmm14       /* G-1 */
        movsd   %xmm12, %xmm15
        mulsd   .Lgm2(%rip), %xmm15       /* G-2 */
        movsd   %xmm13, %xmm0
        mulsd   .Lgm3(%rip), %xmm0        /* G-3 */
        movsd   %xmm14, %xmm1
        addsd   %xmm15, %xmm1
        addsd   %xmm0, %xmm1              /* S- */
        xorpd   %xmm6, %xmm6              /* Q- = sum G-_k M_k */

        /* M1 = -a/6 + 5b/6 + c/3 */
        movsd   0(%r12,%rax), %xmm7
        mulsd   .Lc1_6(%rip), %xmm7       /* a/6 */
        movsd   56(%r12,%rax), %xmm8
        mulsd   .Lc5_6(%rip), %xmm8       /* 5b/6 */
        subsd   %xmm7, %xmm8              /* 5b/6 - a/6 */
        movsd   112(%r12,%rax), %xmm7
        mulsd   .Lthird(%rip), %xmm7      /* c/3 */
        addsd   %xmm8, %xmm7              /* M1 */
        mulsd   %xmm14, %xmm7
        addsd   %xmm7, %xmm6

        /* M2 = b/3 + 5c/6 - d/6 */
        movsd   56(%r12,%rax), %xmm7
        mulsd   .Lthird(%rip), %xmm7      /* b/3 */
        movsd   112(%r12,%rax), %xmm8
        mulsd   .Lc5_6(%rip), %xmm8       /* 5c/6 */
        addsd   %xmm8, %xmm7
        movsd   168(%r12,%rax), %xmm8
        mulsd   .Lc1_6(%rip), %xmm8       /* d/6 */
        subsd   %xmm8, %xmm7              /* M2 */
        mulsd   %xmm15, %xmm7
        addsd   %xmm7, %xmm6

        /* M3 = 11c/6 - 7d/6 + e/3 */
        movsd   112(%r12,%rax), %xmm7
        mulsd   .Lc11_6(%rip), %xmm7
        movsd   168(%r12,%rax), %xmm8
        mulsd   .Lc7_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movsd   224(%r12,%rax), %xmm8
        mulsd   .Lthird(%rip), %xmm8      /* e/3 */
        addsd   %xmm8, %xmm7              /* M3 */
        mulsd   %xmm0, %xmm7
        addsd   %xmm7, %xmm6

        divsd   %xmm1, %xmm6              /* sum omega-_k M_k */
        mulsd   %xmm3, %xmm6              /* f * sum */
        addsd   %xmm4, %xmm6              /* u- */

        /* ---- monotonicity check: if (u+ - c)(c - u-) <= 0, use c ---- */
        movsd   %xmm2, %xmm7
        subsd   %xmm5, %xmm7              /* u+ - c */
        movsd   %xmm5, %xmm8
        subsd   %xmm6, %xmm8              /* c - u- */
        mulsd   %xmm8, %xmm7
        xorpd   %xmm9, %xmm9
        comisd  %xmm9, %xmm7
        ja      .Lnochk
        movapd  %xmm5, %xmm2
        movapd  %xmm5, %xmm6
.Lnochk:

        /* ---- floors: rho (v=0) and p (v=4) ---- */
        testq   %rax, %rax
        jne     .Lnotrho
        maxsd   0(%rsp), %xmm2
        maxsd   0(%rsp), %xmm6
.Lnotrho:
        cmpq    $32, %rax
        jne     .Lnotp
        maxsd   8(%rsp), %xmm2
        maxsd   8(%rsp), %xmm6
.Lnotp:

        /* qm = u-, qp = u+ */
        movsd   %xmm6, (%r14,%rax)
        movsd   %xmm2, (%r15,%rax)

        addq    $8, %rax
        cmpq    $56, %rax
        jne     .Lvar

        /* advance to next cell */
        addq    $56, %r12
        addq    $8, %r13
        addq    $56, %r14
        addq    $56, %r15
        decq    %rbx
        jnz     .Lcell

        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Lret:
        ret
        .size spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
